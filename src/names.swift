// Reads the front window through the macOS accessibility tree for listen.mjs.
// JSON lines on stdin and stdout. It never clicks or types: DeskDive does that. The
// one thing it moves is a scroll area, to bring a named control into view.
//
//   {"id":1,"cmd":"list"}               named buttons, fields, links, rows and tabs
//   {"id":6,"cmd":"reveal","name":"..."}  scroll a named control that is out of view into view
//   {"id":2,"cmd":"focus"}              what has the keyboard
//   {"id":5,"cmd":"terminal"}           the text showing in the VS Code terminal with the keyboard
//   {"id":3,"cmd":"copy","text":"..."}  put text on the clipboard, keeping the old contents
//   {"id":4,"cmd":"restore"}            put the old clipboard back

import AppKit
import ApplicationServices

setbuf(stdout, nil)

let kinds: [String: String] = [
    "AXButton": "button", "AXMenuButton": "menu", "AXPopUpButton": "menu", "AXMenuItem": "menu item",
    "AXTextField": "field", "AXTextArea": "field", "AXSearchField": "field", "AXComboBox": "field",
    "AXLink": "link", "AXCheckBox": "checkbox", "AXRadioButton": "option", "AXSlider": "slider",
    "AXDisclosureTriangle": "toggle", "AXRow": "row", "AXCell": "cell",
]
let batch = ["AXRole", "AXTitle", "AXDescription", "AXPosition", "AXSize", "AXEnabled", "AXSubrole", "AXSelected", "AXChildren"]

func value(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var result: AnyObject?
    return AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success ? result : nil
}

struct Node {
    let element: AXUIElement
    var role = "", title = "", about = "", subrole = ""
    var frame: CGRect?
    var enabled = true, selected = false
    var children: [AXUIElement] = []

    init(_ element: AXUIElement, everything: Bool = false) {
        self.element = element
        var raw: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(element, batch as CFArray, [], &raw) == .success,
            let v = raw as? [AnyObject], v.count == batch.count
        else { return }
        role = v[0] as? String ?? ""
        title = v[1] as? String ?? ""
        about = v[2] as? String ?? ""
        var point = CGPoint.zero, size = CGSize.zero
        if CFGetTypeID(v[3]) == AXValueGetTypeID(), CFGetTypeID(v[4]) == AXValueGetTypeID(),
            AXValueGetValue(v[3] as! AXValue, .cgPoint, &point), AXValueGetValue(v[4] as! AXValue, .cgSize, &size),
            size.width > 0, size.height > 0
        { frame = CGRect(origin: point, size: size) }
        enabled = v[5] as? Bool ?? true
        subrole = v[6] as? String ?? ""
        selected = v[7] as? Bool ?? false
        // Long lists hold thousands of rows. Only the ones on screen matter.
        if !everything, ["AXTable", "AXOutline", "AXList"].contains(role),
            let visible = (value(element, "AXVisibleRows") ?? value(element, "AXVisibleChildren")) as? [AXUIElement], !visible.isEmpty
        { children = visible } else { children = v[8] as? [AXUIElement] ?? [] }
    }
}

func clean(_ text: String, _ limit: Int = 70) -> String {
    String(text.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(limit))
}

/// The first words found inside a row or an unnamed button.
func innerText(_ node: Node) -> String {
    var words: [String] = [], queue = node.children, read = 0
    while !queue.isEmpty, read < 25, words.joined().count < 50 {
        let child = Node(queue.removeFirst())
        read += 1
        // Finder keeps file names in text fields. A password field never shows its value.
        let holdsText = child.role == "AXStaticText" || (child.role == "AXTextField" && child.subrole != "AXSecureTextField")
        let text = holdsText ? (value(child.element, "AXValue") as? String ?? child.title) : child.title.isEmpty ? child.about : child.title
        if !text.isEmpty { words.append(text) } else { queue.insert(contentsOf: child.children, at: 0) }
    }
    return words.joined(separator: " ")
}

func name(_ node: Node) -> String {
    for text in [node.title, node.about] where !text.isEmpty { return clean(text) }
    if let hint = value(node.element, "AXPlaceholderValue") as? String, !hint.isEmpty { return clean(hint) }
    let inner = innerText(node)
    if !inner.isEmpty { return clean(inner) }
    return clean(value(node.element, "AXHelp") as? String ?? "")
}

var asked: Set<pid_t> = []

/// The app that has the keyboard.
func frontApp() -> (AXUIElement, NSRunningApplication)? {
    let system = AXUIElementCreateSystemWide()
    var pid: pid_t = 0
    if let focused = value(system, "AXFocusedApplication") { AXUIElementGetPid(focused as! AXUIElement, &pid) }
    if pid == 0 {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        pid = windows.first { $0[kCGWindowLayer as String] as? Int == 0 }?[kCGWindowOwnerPID as String] as? pid_t ?? 0
    }
    guard pid != 0, let app = NSRunningApplication(processIdentifier: pid) else { return nil }
    let element = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(element, 0.5)
    // Electron apps such as VS Code expose nothing until they are asked this way.
    if !asked.contains(pid), let bundle = app.bundleURL,
        FileManager.default.fileExists(atPath: bundle.appendingPathComponent("Contents/Frameworks/Electron Framework.framework").path)
    { AXUIElementSetAttributeValue(element, "AXManualAccessibility" as CFString, kCFBooleanTrue) }
    asked.insert(pid)
    return (element, app)
}

func list() -> [String: Any] {
    guard let (application, app) = frontApp() else { return ["error": "no app in front"] }
    var reply: [String: Any] = ["app": app.localizedName ?? "", "bundle": app.bundleIdentifier ?? ""]
    guard let found = value(application, "AXFocusedWindow") ?? (value(application, "AXWindows") as? [AnyObject])?.first else {
        reply["items"] = []
        return reply
    }
    let start = Date()
    let window = Node(found as! AXUIElement)
    reply["window"] = clean(window.title, 120)
    var items: [[String: Any]] = [], seen: Set<String> = [], read = 0, next = 0
    var queue: [(node: AXUIElement, clip: CGRect, parent: String, inRow: Bool)] = window.children.map { ($0, window.frame ?? .infinite, "", false) }
    while next < queue.count, read < 5000, items.count < 160, Date().timeIntervalSince(start) < 0.7 {
        let (element, clip, parent, inRow) = queue[next]
        next += 1
        read += 1
        let node = Node(element)
        var inside = clip
        // Lists wrap their items in unnamed groups, sometimes several deep.
        let wrapper = node.role == "AXGroup" && parent == "AXList" && node.title.isEmpty && node.about.isEmpty
        if let frame = node.frame {
            let visible = frame.intersection(clip)
            if visible.isNull || visible.width < 3 || visible.height < 3 { continue }
            if node.role == "AXScrollArea" { inside = visible }
            var kind = kinds[node.role]
            if node.role == "AXCell", inRow { kind = nil }
            if ["AXCloseButton", "AXMinimizeButton", "AXZoomButton", "AXFullScreenButton"].contains(node.subrole) { kind = nil }
            if node.role == "AXRadioButton", node.subrole == "AXTabButton" { kind = "tab" }
            if node.role == "AXGroup", parent == "AXList", !wrapper { kind = "item" }
            if let kind {
                let label = name(node)
                let x = visible.midX, y = visible.midY
                if !label.isEmpty, seen.insert("\(kind)|\(label)|\(Int(x / 4))|\(Int(y / 4))").inserted {
                    var item: [String: Any] = ["kind": kind, "name": label, "x": x, "y": y]
                    if !node.enabled { item["state"] = "disabled" }
                    else if node.selected { item["state"] = "selected" }
                    else if ["AXCheckBox", "AXRadioButton"].contains(node.role), let on = value(element, "AXValue") as? Int { item["state"] = on == 0 ? "off" : "on" }
                    items.append(item)
                }
            }
        }
        let row = inRow || node.role == "AXRow"
        for child in node.children { queue.append((child, inside, wrapper ? "AXList" : node.role, row)) }
    }
    reply["items"] = items.sorted { ($0["y"] as! CGFloat, $0["x"] as! CGFloat) < ($1["y"] as! CGFloat, $1["x"] as! CGFloat) }
    reply["partial"] = next < queue.count
    return reply
}

/// Scrolls one control to the middle of its scroll area. Not every app supports the
/// direct request, so otherwise the scroll bar is set from the control's position.
func scrollTo(_ node: Node, in area: AXUIElement?) -> Bool {
    if AXUIElementPerformAction(node.element, "AXScrollToVisible" as CFString) == .success { return true }
    guard let area, let frame = node.frame, let view = Node(area).frame, let bar = value(area, "AXVerticalScrollBar"),
        let document = (value(area, "AXContents") as? [AXUIElement])?.first.map({ Node($0, everything: true) })
    else { return false }
    // A list can report only its visible height, so the full height comes from what is in it.
    let content = document.children.compactMap { Node($0).frame }.reduce(document.frame ?? view) { $0.union($1) }
    guard content.height > view.height else { return false }
    let top = frame.midY - content.minY - view.height / 2
    let position = min(1, max(0, top / (content.height - view.height)))
    return AXUIElementSetAttributeValue(bar as! AXUIElement, "AXValue" as CFString, position as CFNumber) == .success
}

/// Looks through the whole window, out of view included, and scrolls to the best match.
func reveal(_ wanted: String) -> [String: Any] {
    guard let (application, _) = frontApp(), let window = value(application, "AXFocusedWindow") else { return ["error": "no window"] }
    let target = clean(wanted).lowercased(), start = Date()
    var queue: [(AXUIElement, AXUIElement?)] = [(window as! AXUIElement, nil)], next = 0, near: (Node, AXUIElement?)?
    while next < queue.count, next < 6000, Date().timeIntervalSince(start) < 1.2 {
        let (element, area) = queue[next]
        let node = Node(element, everything: true)
        next += 1
        if kinds[node.role] != nil {
            let label = name(node).lowercased()
            if label == target, scrollTo(node, in: area) { return ["found": label] }
            if near == nil, !label.isEmpty, label.hasPrefix(target) { near = (node, area) }
        }
        let inside = node.role == "AXScrollArea" ? element : area
        queue.append(contentsOf: node.children.map { ($0, inside) })
    }
    if let near, scrollTo(near.0, in: near.1) { return ["found": target] }
    return ["error": "not in this window"]
}

func focus() -> [String: Any] {
    guard let (application, app) = frontApp() else { return ["error": "no app in front"] }
    var reply: [String: Any] = ["app": app.localizedName ?? "", "bundle": app.bundleIdentifier ?? ""]
    if let focused = value(application, "AXFocusedUIElement") {
        let node = Node(focused as! AXUIElement)
        reply["role"] = node.role
        reply["label"] = clean(node.title.isEmpty ? node.about : node.title, 300)
    }
    return reply
}

/// The lines on screen sit beside the terminal's input, a few levels up.
func terminal() -> [String: Any] {
    guard let (application, _) = frontApp(), let focused = value(application, "AXFocusedUIElement") else { return ["error": "nothing has the keyboard"] }
    var element = focused as! AXUIElement
    for _ in 0..<5 {
        guard let parent = value(element, "AXParent") else { break }
        element = parent as! AXUIElement
        var lines: [String] = [], queue = [element], read = 0
        while read < queue.count, read < 1500 {
            let child = queue[read]
            read += 1
            if value(child, "AXRole") as? String == "AXStaticText", let text = value(child, "AXValue") as? String { lines.append(text) }
            queue.append(contentsOf: value(child, "AXChildren") as? [AXUIElement] ?? [])
        }
        if lines.count > 5 { return ["text": lines.joined(separator: "\n")] }
    }
    return ["error": "no terminal text"]
}

var saved: [[NSPasteboard.PasteboardType: Data]] = []

func copy(_ text: String) -> [String: Any] {
    let board = NSPasteboard.general
    saved = (board.pasteboardItems ?? []).map { item in
        Dictionary(uniqueKeysWithValues: item.types.compactMap { type in item.data(forType: type).map { (type, $0) } })
    }
    board.clearContents()
    return ["ok": board.setString(text, forType: .string)]
}

func restore() -> [String: Any] {
    let board = NSPasteboard.general
    board.clearContents()
    let items = saved.map { entry -> NSPasteboardItem in
        let item = NSPasteboardItem()
        for (type, data) in entry { item.setData(data, forType: type) }
        return item
    }
    saved = []
    return ["ok": items.isEmpty || board.writeObjects(items)]
}

while let line = readLine() {
    guard let request = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { continue }
    var reply: [String: Any]
    switch request["cmd"] as? String {
    case "list": reply = list()
    case "focus": reply = focus()
    case "reveal": reply = reveal(request["name"] as? String ?? "")
    case "terminal": reply = terminal()
    case "copy": reply = copy(request["text"] as? String ?? "")
    case "restore": reply = restore()
    default: reply = ["error": "unknown command"]
    }
    reply["id"] = request["id"]
    if let data = try? JSONSerialization.data(withJSONObject: reply) { print(String(decoding: data, as: UTF8.self)) }
}
