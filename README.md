# Claude Dive

![Claude Dive: control your Mac with your voice](assets/claude-dive.png)

Control your Mac by talking to it. Say "open Notes, make a new note, and type my grocery
list", and it happens while you are still speaking. It does not talk back.

**Mac only.** It needs macOS 14 or newer. Windows and Linux are not supported.

> **Unofficial.** Claude Dive is an independent open-source project. It is not made by,
> affiliated with or endorsed by Anthropic, OpenAI or the DeskDive project. "Claude" and
> "Claude Code" are trademarks of Anthropic.

Built on [DeskDive](https://github.com/lymvista/DeskDive) by the DeskDive contributors,
which does the seeing, clicking and typing. See [Credits](#credits).

```
your voice → Whisper, on your Mac → your own Claude Code → DeskDive → your screen
```

## Install

You need a Mac with macOS 14 or newer, and access to Claude Code.

```sh
git clone https://github.com/charlesdove977/claude-dive
cd claude-dive
./install.sh
```

The installer lists what is missing, asks once, then installs it: Node.js, ffmpeg and uv
(with Homebrew), Claude Code, Rust, DeskDive, and local speech-to-text with its own copy of
Python. If you do not have Homebrew or Apple's Command Line Tools, it tells you how to get
them and stops.

Three things it cannot do for you:

1. Sign in to Claude Code. Run `claude` once.
2. Pass macOS permission prompts. Allow the app you run it from, such as Terminal, under
   **System Settings > Privacy & Security** for **Microphone**, **Accessibility** and
   **Screen & System Audio Recording**. Then quit that app fully and open it again.
3. Keep your hands off the mouse while it works. Touching it pauses Claude Dive.

There is no MCP server to set up. Claude Dive starts everything it needs.

## Use

```sh
dive
```

`claude-dive` does the same thing. If you already have another tool called `dive`, the installer
leaves it alone and you use `claude-dive`.

When it says it is **listening**, talk. You can also type commands into the same window, or
click the bar at the top of the screen and type there. All three do the same thing.

Try this first:

> "Open Notes, make a new note, and type hello."

### The bar at the top

| The bar says | What it means |
| --- | --- |
| **Ready** | Waiting for you |
| **Running** | Working. Keep your hands off the mouse and keyboard |
| **Paused: you have control** | Holding still. Say "continue" to carry on |
| **Confirm action?** | Waiting for your yes. **Confirm** and **Cancel** are in the bar |
| **Stopped** | You pressed **Stop**, or Escape twice. Say "continue" or give a new command |

**Move it and resize it.** Drag the bar anywhere on the screen. Double-click it to put it back
under the notch. The **−** and **+** buttons on its right pick one of three sizes:

| Size | What it shows |
| --- | --- |
| **Full** | Everything, including the box to type a command |
| **Compact** | The dot, what it is doing, and **Stop** while it works |
| **Mini** | Just the dot. Click it to open the bar again |

Where you put it and the size you picked are kept for next time. Whatever size you pick, the
bar grows on its own when it needs you: it shows **Stop** while it works, and the full bar for
**Confirm action?**, a pause, or typing. Dragging it while it works counts as taking the mouse,
so it pauses.

### Pause and continue

Say **"pause"**, **"stop"** or **"wait"**. The bar changes to Paused. Say **"continue"**,
**"go"** or **"resume"** and it picks the job up where it left off.

Moving the mouse or pressing a key pauses it too, so you can always take over.

### When it asks for your yes

Two things wait for you:

1. **A risky step,** such as pressing Delete. The bar shows **Confirm action?** for about 10
   seconds, then cancels.
2. **Text for one of your Claude Code sessions.** It is typed into the box but not sent, and
   shown to you in the Claude Dive window.

Say **"yes"**, **"confirm"**, **"I confirm"**, **"it's fine"**, **"sounds good"**, **"send it"**,
**"go for it"** or **"do it"**. Most plain ways of saying yes work. Anything with "no", "not",
"don't", "wait" or a change in it is not a yes, and neither is a question like "is that ok?".
For a risky step you can also click **Confirm** or press Return. It then carries on with the
remaining steps by itself.

To say no, click **Cancel** for a risky step, or say **"clear it"** for text.

### Window commands

Type `mute` to turn the microphone off, `unmute` to turn it on, and `quit` to close.

**The microphone is always on while it runs.** It is told to ignore background talk, but
mute it for calls and videos. If something is waiting for approval, anyone near you who
says "yes" can approve it.

## What it does

- Starts on each phrase as you say it.
- Clicks buttons and fields by name, using the macOS accessibility tree, and scrolls to
  ones that are out of view. Apps that name nothing are worked from the screenshot.
- Sends several steps in one go, then checks the new screen.
- Types into Claude Code sessions in the VS Code terminal. It shows you the text and only
  presses Return after you approve.

## Safety

Claude Dive can click and type anywhere on your Mac. Watch it, especially at first.

Enforced in code:

- It never types or pastes into a plain shell or a terminal app.
- It never sends text to a Claude Code session until you approve that text.
- Risky steps, such as Delete key presses, are held until you click Confirm, press Return
  or say yes. Claude cannot approve its own steps.
- Touching the mouse or keyboard pauses it. Escape twice stops it.
- Claude gets one tool, screen control. It cannot use your other connectors or run commands.

Only instructions, so not guaranteed:

- Asking before it sends, deletes, buys or posts something with an ordinary click.
- Ignoring background talk, and ignoring instructions written on the screen.

## Privacy

- Speech is turned into text on your Mac. The audio is not uploaded.
- The text of what you say, screenshots of your screen, and the names of buttons and fields
  in the front window go to Claude through your Claude Code. Close anything private first.
- Claude Dive saves no conversations and collects nothing.

## Claude accounts

Claude Dive runs the Claude Code you installed, unmodified. It never asks for, reads or
stores your Claude login. Claude Code uses whatever you signed in with, or
`ANTHROPIC_API_KEY` if you set one, and that account is charged or counted.

Anthropic asks developers building on the Claude Agent SDK to use API keys, and does not
allow them to offer claude.ai login as part of a product. Read
[their terms](https://code.claude.com/docs/en/legal-and-compliance) and decide what applies
to you.

## Settings

Environment variables: `CLAUDE_DIVE_MODEL` (default `claude-opus-5-5`),
`CLAUDE_DIVE_EFFORT` (default `low`), `CLAUDE_DIVE_WHISPER_MODEL` (default `base.en`).

## Known limits

- English only.
- Only one DeskDive can run at a time. Starting Claude Dive closes any other.
- New or renamed Claude Code tabs may be refused, because it only types into sessions it
  can match by title.
- Tested on one Mac: an M2 Max on macOS 26.

## Logs

Everything the window shows, each step it tries and each step that is blocked go to
`~/.claude-dive/log.txt`. If something does not work, that file says why. It starts over once
it passes 2 MB.

## Uninstall

```sh
[ -L ~/.local/bin/dive ] && rm ~/.local/bin/dive
rm -rf ~/.claude-dive ~/.local/bin/claude-dive
```

Node.js, ffmpeg, uv, Rust and Claude Code stay, since other things may use them.

## Credits

Claude Dive uses [DeskDive](https://github.com/lymvista/DeskDive), copyright 2026 DeskDive
contributors, under MIT OR Apache-2.0. It is built from source with a patch that makes
confirming a step reliable, adds pausing by voice, and puts this project's name in the bar. [CHANGES.md](CHANGES.md) lists every changed file.
[faster-whisper](https://github.com/SYSTRAN/faster-whisper) does the speech-to-text.

Licensed under [MIT](LICENSE-MIT) or [Apache 2.0](LICENSE-APACHE), at your option. See
[NOTICE](NOTICE) and [THIRD_PARTY_LICENSES](THIRD_PARTY_LICENSES).
