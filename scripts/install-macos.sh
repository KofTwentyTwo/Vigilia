#!/usr/bin/env bash
set -euo pipefail

# Unprivileged macOS installer for Vigilia (Rust daemon LaunchAgent + Metal Vigilia.saver)
# Usage:
#   ./scripts/install-macos.sh                     # Build from source and install
#   ./scripts/install-macos.sh --prebuilt <dir>    # Install from an extracted release package

PREBUILT_DIR=""
while [[ $# -gt 0 ]]; do
   case "$1" in
      --prebuilt)
         PREBUILT_DIR="${2:-}"
         shift 2
         ;;
      -h|--help)
         echo "Usage: $0 [--prebuilt <release-dir>]"
         exit 0
         ;;
      *)
         echo "Unknown option: $1" >&2
         exit 1
         ;;
   esac
done

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN_DIR="$HOME/.local/bin"
SAVER_DIR="$HOME/Library/Screen Savers"
APP_DIR="$HOME/Applications"
AGENT_DIR="$HOME/Library/LaunchAgents"
LOG_DIR="$HOME/Library/Logs"
PLIST_PATH="$AGENT_DIR/com.koftwentytwo.vigilia.daemon.plist"

mkdir -p "$BIN_DIR" "$SAVER_DIR" "$APP_DIR" "$AGENT_DIR" "$LOG_DIR"

echo "=== Vigilia macOS Installer ==="

# Unload existing LaunchAgent cleanly before replacing binary
launchctl bootout "gui/$(id -u)" "$PLIST_PATH" 2>/dev/null || true

if [[ -n "$PREBUILT_DIR" ]]; then
   PREBUILT_ABS="$(cd "$PREBUILT_DIR" && pwd)"
   DAEMON_SRC="$PREBUILT_ABS/bin/vigilia-daemon"
   SAVER_SRC="$PREBUILT_ABS/Vigilia.saver"
   PREVIEW_SRC="$PREBUILT_ABS/Vigilia.app"
   if [[ ! -d "$PREVIEW_SRC" ]]; then
      PREVIEW_SRC="$PREBUILT_ABS/VigiliaPreview.app"
   fi

   if [[ ! -x "$DAEMON_SRC" ]]; then
      echo "Error: prebuilt vigilia-daemon not found at $DAEMON_SRC" >&2
      exit 1
   fi
   if [[ ! -d "$SAVER_SRC" ]]; then
      echo "Error: prebuilt Vigilia.saver not found at $SAVER_SRC" >&2
      exit 1
   fi

   echo "[1/3] Installing prebuilt vigilia-daemon to $BIN_DIR..."
   cp -f "$DAEMON_SRC" "$BIN_DIR/vigilia-daemon"
   chmod +x "$BIN_DIR/vigilia-daemon"
   xattr -dr com.apple.quarantine "$BIN_DIR/vigilia-daemon" 2>/dev/null || true

   echo "[2/3] Installing Vigilia.saver to $SAVER_DIR..."
   rm -rf "$SAVER_DIR/Vigilia.saver"
   cp -R "$SAVER_SRC" "$SAVER_DIR/Vigilia.saver"
   xattr -dr com.apple.quarantine "$SAVER_DIR/Vigilia.saver" 2>/dev/null || true

   if [[ -d "$PREVIEW_SRC" ]]; then
      rm -rf "$APP_DIR/VigiliaPreview.app" "$APP_DIR/Vigilia Preview.app" "$APP_DIR/Vigilia.app"
      cp -R "$PREVIEW_SRC" "$APP_DIR/Vigilia.app"
      xattr -dr com.apple.quarantine "$APP_DIR/Vigilia.app" 2>/dev/null || true
   fi
else
   echo "[1/4] Building Rust vigilia-daemon (release)..."
   (cd "$REPO_ROOT/daemon" && cargo build --release --locked)
   cp -f "$REPO_ROOT/daemon/target/release/vigilia-daemon" "$BIN_DIR/vigilia-daemon"
   chmod +x "$BIN_DIR/vigilia-daemon"

   echo "[2/4] Generating Xcode project and building Vigilia.saver & VigiliaPreview (Release)..."
   (
      cd "$REPO_ROOT/macos"
      xcodegen generate
      xcodebuild -project Vigilia.xcodeproj -scheme VigiliaSaver -configuration Release build
      xcodebuild -project Vigilia.xcodeproj -scheme VigiliaPreview -configuration Release build
   )

   SAVER_BUILT="$REPO_ROOT/macos/build/Release/Vigilia.saver"
   PREVIEW_BUILT="$REPO_ROOT/macos/build/Release/VigiliaPreview.app"
   if [[ ! -d "$SAVER_BUILT" ]]; then
      echo "Error: Vigilia.saver not found at $SAVER_BUILT" >&2
      exit 1
   fi

   echo "[3/4] Installing Vigilia.saver to $SAVER_DIR..."
   rm -rf "$SAVER_DIR/Vigilia.saver"
   cp -R "$SAVER_BUILT" "$SAVER_DIR/Vigilia.saver"
   xattr -dr com.apple.quarantine "$SAVER_DIR/Vigilia.saver" 2>/dev/null || true

   if [[ -d "$PREVIEW_BUILT" ]]; then
      rm -rf "$APP_DIR/VigiliaPreview.app" "$APP_DIR/Vigilia Preview.app" "$APP_DIR/Vigilia.app"
      cp -R "$PREVIEW_BUILT" "$APP_DIR/Vigilia.app"
      xattr -dr com.apple.quarantine "$APP_DIR/Vigilia.app" 2>/dev/null || true
   fi
fi

echo "[Final] Registering unprivileged LaunchAgent for vigilia-daemon..."
cat > "$PLIST_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
   <key>Label</key>
   <string>com.koftwentytwo.vigilia.daemon</string>
   <key>ProgramArguments</key>
   <array>
      <string>$BIN_DIR/vigilia-daemon</string>
   </array>
   <key>RunAtLoad</key>
   <true/>
   <key>KeepAlive</key>
   <true/>
   <key>StandardOutPath</key>
   <string>$LOG_DIR/vigilia-daemon.log</string>
   <key>StandardErrorPath</key>
   <string>$LOG_DIR/vigilia-daemon.err.log</string>
</dict>
</plist>
EOF

launchctl bootstrap "gui/$(id -u)" "$PLIST_PATH"

HEALTHY="false"
for _ in $(seq 1 10); do
   sleep 0.5
   if curl -fsS "http://127.0.0.1:19773/healthz" >/dev/null 2>&1; then
      HEALTHY="true"
      break
   fi
done

echo ""
echo "Vigilia installed cleanly on macOS!"
echo "  Daemon:       $BIN_DIR/vigilia-daemon (LaunchAgent active, healthy=$HEALTHY)"
echo "  Screen Saver: $SAVER_DIR/Vigilia.saver"
if [[ -d "$APP_DIR/Vigilia.app" ]]; then
   echo "  Desktop App:  $APP_DIR/Vigilia.app"
fi
echo "  Next step:    Open System Settings -> Screen Saver and select 'Vigilia'."
