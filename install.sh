#!/bin/bash
# Installs Claude Dive on a Mac. It lists what is missing and asks before adding anything.
#   ./install.sh          ask first
#   ./install.sh --yes    do not ask
# Everything goes in ~/.claude-dive, apart from the `dive` and `claude-dive` commands in ~/.local/bin
# and the general tools listed below. Run it again to update.
set -euo pipefail

DESKDIVE_REPO=https://github.com/lymvista/DeskDive
DESKDIVE_COMMIT=bea062db9e93bc136875e3a00cb411fd57bcabb8
HOME_DIR="$HOME/.claude-dive"
COMMAND="$HOME/.local/bin/claude-dive"
SOURCE="$(cd "$(dirname "$0")" && pwd)"
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

have() { command -v "$1" >/dev/null 2>&1; }
stop() { printf '\n%s\n' "$1" >&2; exit 1; }
step() { printf '\n==> %s\n' "$1"; }

[ "$(uname -s)" = Darwin ] || stop 'Claude Dive only works on a Mac.'
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || stop 'Claude Dive needs macOS 14 or newer.'
if ! xcode-select -p >/dev/null 2>&1; then
    xcode-select --install || true
    stop "Apple's Command Line Tools are needed. Finish the window that just opened, then run this again."
fi

node_ok() { have node && [ "$(node -p 'process.versions.node.split(".")[0]')" -ge 22 ]; }

formulas=()
node_ok || formulas+=(node)
have ffmpeg || formulas+=(ffmpeg)
have uv || formulas+=(uv)
if [ ${#formulas[@]} -gt 0 ] && ! have brew; then
    stop "These are missing: ${formulas[*]}. Install Homebrew from https://brew.sh, then run this again."
fi

echo 'Claude Dive will set up:'
for formula in ${formulas[@]+"${formulas[@]}"}; do echo "  - $formula, with Homebrew"; done
have claude || echo '  - Claude Code, with the official installer from claude.ai'
have cargo || echo '  - Rust, with the official installer from rustup.rs (DeskDive is built from source)'
echo '  - DeskDive, built from source with a small patch'
echo '  - Python 3.12 and faster-whisper for local speech-to-text, plus a 140 MB speech model'
echo '  - the Claude Agent SDK and zod, from npm'
echo "All of Claude Dive's own files go in $HOME_DIR."
if [ "${1:-}" != --yes ]; then
    read -r -p 'Continue? [y/N] ' answer
    [[ $answer =~ ^[Yy] ]] || stop 'Nothing was installed.'
fi

if [ ${#formulas[@]} -gt 0 ]; then
    step "Installing ${formulas[*]}"
    brew install "${formulas[@]}"
    hash -r
    node_ok || stop 'Node.js 22 or newer is still not the one in use. Check `node --version`.'
fi
if ! have claude; then
    step 'Installing Claude Code'
    curl -fsSL https://claude.ai/install.sh | bash
fi
if ! have cargo; then
    step 'Installing Rust'
    curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --no-modify-path
fi

mkdir -p "$HOME_DIR/bin" "$(dirname "$COMMAND")"

step 'Copying Claude Dive'
rm -rf "$HOME_DIR/app"
mkdir -p "$HOME_DIR/app"
cp -R "$SOURCE/src" "$SOURCE/package.json" "$SOURCE/package-lock.json" "$SOURCE"/LICENSE-* "$SOURCE/NOTICE" \
    "$SOURCE/THIRD_PARTY_LICENSES" "$HOME_DIR/app/"
(cd "$HOME_DIR/app" && npm ci --omit=dev --no-audit --no-fund)

step 'Setting up local speech-to-text'
# A Python of its own: the newest one often has no build of what faster-whisper needs.
export UV_PYTHON_INSTALL_DIR="$HOME_DIR/python"
[ -x "$HOME_DIR/venv/bin/python" ] || uv venv --quiet --python 3.12 --managed-python "$HOME_DIR/venv"
uv pip sync --quiet --python "$HOME_DIR/venv/bin/python" "$SOURCE/requirements.txt"

# Rebuilt only when the commit or the patch changes.
wanted="$DESKDIVE_COMMIT $(shasum -a 256 "$SOURCE/patches/deskdive.patch" | cut -d' ' -f1)"
if [ ! -x "$HOME_DIR/bin/deskdive" ] || [ "$(cat "$HOME_DIR/bin/deskdive.version" 2>/dev/null)" != "$wanted" ]; then
    step 'Building DeskDive (a few minutes)'
    build="$(mktemp -d)"
    trap 'rm -rf "$build"' EXIT
    git init -q "$build"
    git -C "$build" fetch -q --depth 1 "$DESKDIVE_REPO" "$DESKDIVE_COMMIT"
    git -C "$build" checkout -q FETCH_HEAD
    git -C "$build" apply "$SOURCE/patches/deskdive.patch"
    (cd "$build" && cargo build --release --locked)
    rm -f "$HOME_DIR/bin/deskdive"
    cp "$build/target/release/deskdive" "$HOME_DIR/bin/deskdive"
    echo "$wanted" > "$HOME_DIR/bin/deskdive.version"
fi

step 'Building the accessibility reader'
rm -f "$HOME_DIR/bin/names"
swiftc -O "$HOME_DIR/app/src/names.swift" -o "$HOME_DIR/bin/names"

step 'Checking that it can hear'
check="$(mktemp -d)"
say -o "$check/said.aiff" 'open the front window'
ffmpeg -y -loglevel error -i "$check/said.aiff" -ac 1 -ar 16000 "$check/said.wav"
heard="$(echo "$check/said.wav" | "$HOME_DIR/venv/bin/python" -u "$HOME_DIR/app/src/speech.py" 2>/dev/null | tail -1)"
rm -rf "$check"
case "$heard" in
    *[Ww]indow*) echo 'Speech-to-text works.' ;;
    *) stop "Speech-to-text is not working: $heard" ;;
esac

cat > "$COMMAND" <<'RUN'
#!/bin/sh
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
exec node "$HOME/.claude-dive/app/src/listen.mjs" "$@"
RUN
chmod +x "$COMMAND"

# `dive` is the short name. Other tools use it too, so one that is not ours is left alone.
SHORT="$(dirname "$COMMAND")/dive"
start=dive
taken="$(command -v dive || true)"
if [ -n "$taken" ] && ! grep -q claude-dive "$taken"; then
    start=claude-dive
    echo "Another tool here is already called dive ($taken), so start this one with claude-dive."
elif [ ! -e "$SHORT" ]; then
    ln -s "$COMMAND" "$SHORT"
fi

cat <<DONE

Claude Dive is installed. Three things only you can do:

  1. Sign in to Claude Code, if you have not: run \`claude\` once.
  2. Run \`$start\`. If it is not found, open a new terminal, or add ~/.local/bin to PATH.
  3. Allow the app you run it from (Terminal, for example) under System Settings >
     Privacy & Security: Microphone, Accessibility, and Screen & System Audio Recording.
     Then quit that app fully and open it again.
DONE
