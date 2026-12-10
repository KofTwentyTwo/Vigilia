#!/usr/bin/env bash
set -euo pipefail

# Builds and packages redistributable macOS installers for Vigilia:
#   - dist/vigilia-<version>-macos-<arch>.dmg    (Finder disk image with 1-click Install-Vigilia.command)
#   - dist/vigilia-<version>-macos-<arch>.pkg    (User-domain unprivileged macOS Installer package)
#   - dist/vigilia-<version>-macos-<arch>.tar.gz (Compressed release archive)
#   - dist/SHA256SUMS.txt

if [[ "$(uname -s)" != "Darwin" ]]; then
   echo "Error: scripts/package-macos.sh must be run on macOS (Xcode + Metal toolchain required)." >&2
   exit 1
fi

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${VIGILIA_VERSION:-$(awk -F'"' '/^version[[:space:]]*=/ { print $2; exit }' "$REPO_ROOT/daemon/Cargo.toml")}"
VERSION="${VERSION:-0.1.0}"
ARCH="$(uname -m)"
DIST_DIR="${VIGILIA_DIST_DIR:-$REPO_ROOT/dist}"
PKG_NAME="vigilia-${VERSION}-macos-${ARCH}"
STAGE_DIR="$DIST_DIR/$PKG_NAME"
TAR_PATH="$DIST_DIR/${PKG_NAME}.tar.gz"
DMG_PATH="$DIST_DIR/${PKG_NAME}.dmg"
PKG_PATH="$DIST_DIR/${PKG_NAME}.pkg"
SKIP_TESTS="${SKIP_TESTS:-0}"

echo "=== Packaging $PKG_NAME ==="
mkdir -p "$DIST_DIR"
rm -rf "$STAGE_DIR" "$TAR_PATH" "$DMG_PATH" "$PKG_PATH"
mkdir -p "$STAGE_DIR/bin"

echo "[1/5] Building & verifying Rust vigilia-daemon (release)..."
(
   cd "$REPO_ROOT/daemon"
   cargo fmt --check
   cargo clippy --all-targets --all-features -- -D warnings -W clippy::pedantic
   if [[ "$SKIP_TESTS" != "1" ]]; then
      cargo test --locked
   fi
   cargo build --release --locked
)

echo "[2/5] Testing & building macOS Vigilia.saver and VigiliaPreview.app (Release)..."
(
   cd "$REPO_ROOT/macos"
   if [[ "$SKIP_TESTS" != "1" ]]; then
      swift test
   fi
   xcodegen generate
   xcodebuild -project Vigilia.xcodeproj -scheme VigiliaSaver -configuration Release build
   xcodebuild -project Vigilia.xcodeproj -scheme VigiliaPreview -configuration Release build
)

SAVER_BUILT="$REPO_ROOT/macos/build/Release/Vigilia.saver"
PREVIEW_BUILT="$REPO_ROOT/macos/build/Release/VigiliaPreview.app"
DAEMON_BUILT="$REPO_ROOT/daemon/target/release/vigilia-daemon"

if [[ ! -d "$SAVER_BUILT" ]]; then
   echo "Error: Vigilia.saver missing at $SAVER_BUILT" >&2
   exit 1
fi

echo "[3/5] Staging release bundle & Finder one-click installers..."
cp -f "$DAEMON_BUILT" "$STAGE_DIR/bin/vigilia-daemon"
chmod +x "$STAGE_DIR/bin/vigilia-daemon"
cp -R "$SAVER_BUILT" "$STAGE_DIR/Vigilia.saver"
if [[ -d "$PREVIEW_BUILT" ]]; then
   cp -R "$PREVIEW_BUILT" "$STAGE_DIR/VigiliaPreview.app"
fi

cp -f "$REPO_ROOT/scripts/install-macos.sh" "$STAGE_DIR/install-macos.sh"
cp -f "$REPO_ROOT/scripts/uninstall-macos.sh" "$STAGE_DIR/uninstall-macos.sh"
chmod +x "$STAGE_DIR/install-macos.sh" "$STAGE_DIR/uninstall-macos.sh"
cp -f "$REPO_ROOT/docs/INSTALL.md" "$STAGE_DIR/INSTALL.md"
cp -f "$REPO_ROOT/LICENSE" "$STAGE_DIR/LICENSE"

cat > "$STAGE_DIR/Install-Vigilia.command" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
PKG_DIR="$(cd "$(dirname "$0")" && pwd)"
"$PKG_DIR/install-macos.sh" --prebuilt "$PKG_DIR"
echo ""
read -r -p "Press Return to close..."
EOF
chmod +x "$STAGE_DIR/Install-Vigilia.command"

cat > "$STAGE_DIR/Uninstall-Vigilia.command" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
PKG_DIR="$(cd "$(dirname "$0")" && pwd)"
"$PKG_DIR/uninstall-macos.sh"
echo ""
read -r -p "Press Return to close..."
EOF
chmod +x "$STAGE_DIR/Uninstall-Vigilia.command"

cat > "$STAGE_DIR/README.md" <<EOF
# Vigilia ${VERSION} (macOS ${ARCH} Package)

No Xcode, Rust, or administrator privileges are required.

## Quick Install

1. Double-click **Install-Vigilia.command** (or run \`./install-macos.sh --prebuilt .\`).
2. Open **System Settings -> Screen Saver** and choose **Vigilia**.
3. Optional: Launch **VigiliaPreview.app** from \`~/Applications/\` for a live interactive window.

## Uninstall

Double-click **Uninstall-Vigilia.command** (or run \`./uninstall-macos.sh --purge-config\`).

See **INSTALL.md** for Tailscale multi-machine pairing, \`vigilia.toml\`, and troubleshooting.
EOF

echo "[4/5] Building .tar.gz, .dmg, and user-domain .pkg installers..."
tar -C "$DIST_DIR" -czf "$TAR_PATH" "$PKG_NAME"

if command -v hdiutil >/dev/null 2>&1; then
   hdiutil create -volname "Vigilia ${VERSION}" -srcfolder "$STAGE_DIR" -ov -format UDZO "$DMG_PATH" >/dev/null
fi

if command -v pkgbuild >/dev/null 2>&1; then
   PKG_ROOT="$(mktemp -d)"
   PKG_SCRIPTS="$(mktemp -d)"
   trap 'rm -rf "$PKG_ROOT" "$PKG_SCRIPTS"' EXIT

   mkdir -p "$PKG_ROOT/.local/bin" "$PKG_ROOT/Library/Screen Savers" "$PKG_ROOT/Applications" "$PKG_ROOT/Library/LaunchAgents"
   cp -f "$STAGE_DIR/bin/vigilia-daemon" "$PKG_ROOT/.local/bin/vigilia-daemon"
   cp -R "$STAGE_DIR/Vigilia.saver" "$PKG_ROOT/Library/Screen Savers/Vigilia.saver"
   if [[ -d "$STAGE_DIR/VigiliaPreview.app" ]]; then
      cp -R "$STAGE_DIR/VigiliaPreview.app" "$PKG_ROOT/Applications/VigiliaPreview.app"
   fi

   cat > "$PKG_SCRIPTS/postinstall" <<'POSTEOF'
#!/usr/bin/env bash
set -euo pipefail
USER_HOME="$HOME"
PLIST="$USER_HOME/Library/LaunchAgents/com.koftwentytwo.vigilia.daemon.plist"
mkdir -p "$USER_HOME/Library/LaunchAgents" "$USER_HOME/Library/Logs"
cat > "$PLIST" <<PLISTEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
   <key>Label</key>
   <string>com.koftwentytwo.vigilia.daemon</string>
   <key>ProgramArguments</key>
   <array>
      <string>${USER_HOME}/.local/bin/vigilia-daemon</string>
   </array>
   <key>RunAtLoad</key>
   <true/>
   <key>KeepAlive</key>
   <true/>
   <key>StandardOutPath</key>
   <string>${USER_HOME}/Library/Logs/vigilia-daemon.log</string>
   <key>StandardErrorPath</key>
   <string>${USER_HOME}/Library/Logs/vigilia-daemon.err.log</string>
</dict>
</plist>
PLISTEOF
launchctl bootout "gui/$(id -u)" "$PLIST" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST" 2>/dev/null || true
exit 0
POSTEOF
   chmod +x "$PKG_SCRIPTS/postinstall"

   pkgbuild \
      --root "$PKG_ROOT" \
      --scripts "$PKG_SCRIPTS" \
      --identifier "com.koftwentytwo.vigilia" \
      --version "$VERSION" \
      --install-location "~" \
      "$PKG_PATH" >/dev/null
fi

echo "[5/5] Writing SHA-256 checksums..."
(
   cd "$DIST_DIR"
   shasum -a 256 "${PKG_NAME}.tar.gz" $( [[ -f "$DMG_PATH" ]] && echo "${PKG_NAME}.dmg" ) $( [[ -f "$PKG_PATH" ]] && echo "${PKG_NAME}.pkg" ) > SHA256SUMS.txt
)

echo ""
echo "macOS release packages ready in $DIST_DIR:"
ls -lh "$DIST_DIR/${PKG_NAME}."* "$DIST_DIR/SHA256SUMS.txt"
