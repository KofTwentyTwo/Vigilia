#!/usr/bin/env bash
set -euo pipefail

# Builds and packages polished native macOS consumer installers for Vigilia:
#   - dist/Vigilia-<version>-macOS.pkg  (Native macOS Installer.app wizard with Welcome/License/Finish)
#   - dist/Vigilia-<version>-macOS.dmg  (Clean Apple-style disk image containing Install Vigilia.pkg & Vigilia.app)
#   - dist/SHA256SUMS.txt

if [[ "$(uname -s)" != "Darwin" ]]; then
   echo "Error: scripts/package-macos.sh must be run on macOS (Xcode + Metal toolchain required)." >&2
   exit 1
fi

if [[ -n "${APPLE_SIGN_IDENTITY:-}" && "$APPLE_SIGN_IDENTITY" != "Developer ID Application: James Maes (UC9R3P8ZUU)" ]]; then
   echo "Expected the Grogu Developer ID Application identity" >&2
   exit 1
fi
if [[ -n "${APPLE_INSTALLER_IDENTITY:-}" && "$APPLE_INSTALLER_IDENTITY" != "Developer ID Installer: James Maes (UC9R3P8ZUU)" ]]; then
   echo "Expected the Grogu Developer ID Installer identity" >&2
   exit 1
fi

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${VIGILIA_VERSION:-$(awk -F'"' '/^version[[:space:]]*=/ { print $2; exit }' "$REPO_ROOT/daemon/Cargo.toml")}"
VERSION="${VERSION:-0.2.0}"
DIST_DIR="${VIGILIA_DIST_DIR:-$REPO_ROOT/dist}"
PKG_PATH="$DIST_DIR/Vigilia-${VERSION}-macOS.pkg"
DMG_PATH="$DIST_DIR/Vigilia-${VERSION}-macOS.dmg"
STAGE_DIR="$DIST_DIR/vigilia-${VERSION}-macos-stage"
SKIP_TESTS="${SKIP_TESTS:-0}"

echo "=== Packaging Vigilia ${VERSION} for macOS (Native .pkg Wizard & Clean .dmg) ==="
mkdir -p "$DIST_DIR"
rm -rf "$STAGE_DIR" "$PKG_PATH" "$DMG_PATH" "$DIST_DIR"/vigilia-"${VERSION}"-macos-*
mkdir -p "$STAGE_DIR/bin"

echo "[1/6] Generating native macOS AppIcon.icns from assets/icons/vigilia-1024.png..."
ICON_SRC="$REPO_ROOT/assets/icons/vigilia-1024.png"
ICNS_DEST="$REPO_ROOT/macos/Sources/Resources/AppIcon.icns"
if [[ -f "$ICON_SRC" ]] && command -v sips >/dev/null 2>&1 && command -v iconutil >/dev/null 2>&1; then
   ICONSET_DIR="$(mktemp -d)/AppIcon.iconset"
   mkdir -p "$ICONSET_DIR"
   for sz in 16 32 128 256 512; do
      sips -z "$sz" "$sz" "$ICON_SRC" --out "$ICONSET_DIR/icon_${sz}x${sz}.png" >/dev/null
      sz2=$((sz * 2))
      sips -z "$sz2" "$sz2" "$ICON_SRC" --out "$ICONSET_DIR/icon_${sz}x${sz}@2x.png" >/dev/null
   done
   iconutil -c icns "$ICONSET_DIR" -o "$ICNS_DEST"
   rm -rf "$(dirname "$ICONSET_DIR")"
   echo "  Generated $ICNS_DEST"
fi

echo "[2/6] Building & verifying Rust vigilia-daemon (release)..."
(
   cd "$REPO_ROOT/daemon"
   cargo fmt --check
   cargo clippy --all-targets --all-features -- -D warnings -W clippy::pedantic
   if [[ "$SKIP_TESTS" != "1" ]]; then
      cargo test --locked
   fi
   cargo build --release --locked
)

echo "[3/6] Testing & building macOS Vigilia.saver and Vigilia.app (Release)..."
(
   cd "$REPO_ROOT/macos"
   if [[ "$SKIP_TESTS" != "1" ]]; then
      swift test
   fi
   xcodegen generate
   xcodebuild -project Vigilia.xcodeproj -scheme VigiliaSaver -configuration Release MARKETING_VERSION="$VERSION" build
   xcodebuild -project Vigilia.xcodeproj -scheme VigiliaPreview -configuration Release MARKETING_VERSION="$VERSION" build
)

SAVER_BUILT="$REPO_ROOT/macos/build/Release/Vigilia.saver"
PREVIEW_BUILT="$REPO_ROOT/macos/build/Release/VigiliaPreview.app"
DAEMON_BUILT="$REPO_ROOT/daemon/target/release/vigilia-daemon"

if [[ ! -d "$SAVER_BUILT" ]]; then
   echo "Error: Vigilia.saver missing at $SAVER_BUILT" >&2
   exit 1
fi

# Ensure custom AppIcon.icns is present inside both bundles
if [[ -f "$ICNS_DEST" ]]; then
   mkdir -p "$SAVER_BUILT/Contents/Resources"
   cp -f "$ICNS_DEST" "$SAVER_BUILT/Contents/Resources/AppIcon.icns"
   if [[ -d "$PREVIEW_BUILT" ]]; then
      mkdir -p "$PREVIEW_BUILT/Contents/Resources"
      cp -f "$ICNS_DEST" "$PREVIEW_BUILT/Contents/Resources/AppIcon.icns"
   fi
fi

APPLE_SIGN_IDENTITY="${APPLE_SIGN_IDENTITY:-}"
APPLE_INSTALLER_IDENTITY="${APPLE_INSTALLER_IDENTITY:-}"
APPLE_NOTARY_PROFILE="${APPLE_NOTARY_PROFILE:-}"
APPLE_API_KEY_PATH="${APPLE_API_KEY_PATH:-}"
APPLE_API_KEY_ID="${APPLE_API_KEY_ID:-}"
APPLE_API_ISSUER_ID="${APPLE_API_ISSUER_ID:-}"
REQUIRE_SIGNING="${REQUIRE_SIGNING:-0}"
REQUIRE_NOTARIZATION="${REQUIRE_NOTARIZATION:-0}"

if [[ "$REQUIRE_SIGNING" == "1" || "$REQUIRE_SIGNING" == "true" ]]; then
   if [[ -z "$APPLE_SIGN_IDENTITY" || -z "$APPLE_INSTALLER_IDENTITY" ]]; then
      echo "Error: REQUIRE_SIGNING is enabled but APPLE_SIGN_IDENTITY or APPLE_INSTALLER_IDENTITY is unset." >&2
      exit 1
   fi
fi

HAS_NOTARY_CREDS=0
if [[ -n "$APPLE_NOTARY_PROFILE" ]] || [[ -n "$APPLE_API_KEY_PATH" && -n "$APPLE_API_KEY_ID" && -n "$APPLE_API_ISSUER_ID" ]]; then
   HAS_NOTARY_CREDS=1
fi

if [[ "$REQUIRE_NOTARIZATION" == "1" || "$REQUIRE_NOTARIZATION" == "true" ]]; then
   if [[ "$HAS_NOTARY_CREDS" != "1" ]]; then
      echo "Error: REQUIRE_NOTARIZATION is enabled but neither APPLE_NOTARY_PROFILE nor APPLE_API_KEY_PATH/ID/ISSUER_ID is configured." >&2
      exit 1
   fi
   if [[ -z "$APPLE_SIGN_IDENTITY" || -z "$APPLE_INSTALLER_IDENTITY" ]]; then
      echo "Error: REQUIRE_NOTARIZATION requires Developer ID Application and Installer signing identities." >&2
      exit 1
   fi
fi

if [[ -z "$APPLE_SIGN_IDENTITY" || -z "$APPLE_INSTALLER_IDENTITY" ]]; then
   echo "WARNING: Building UNSIGNED macOS artifacts (set APPLE_SIGN_IDENTITY, APPLE_INSTALLER_IDENTITY, and REQUIRE_SIGNING=1 for Developer ID distribution)." >&2
elif [[ "$HAS_NOTARY_CREDS" != "1" ]]; then
   echo "WARNING: Building signed but UNNOTARIZED macOS artifacts (set APPLE_NOTARY_PROFILE or APPLE_API_* and REQUIRE_NOTARIZATION=1 for Gatekeeper notarization)." >&2
fi

# Optionally sign daemon and app/saver bundles with Developer ID Application (Hardened Runtime + secure timestamp)
if [[ -n "$APPLE_SIGN_IDENTITY" ]]; then
   echo "[3.5/6] Code-signing macOS binaries with Developer ID Application..."
   codesign --force --options runtime --timestamp --sign "$APPLE_SIGN_IDENTITY" "$DAEMON_BUILT"
   codesign --force --deep --options runtime --timestamp --sign "$APPLE_SIGN_IDENTITY" "$SAVER_BUILT"
   if [[ -d "$PREVIEW_BUILT" ]]; then
      codesign --force --deep --options runtime --timestamp --sign "$APPLE_SIGN_IDENTITY" "$PREVIEW_BUILT"
   fi
   codesign --verify --strict --verbose=2 "$DAEMON_BUILT"
   codesign --verify --deep --strict --verbose=2 "$SAVER_BUILT"
   if [[ -d "$PREVIEW_BUILT" ]]; then
      codesign --verify --deep --strict --verbose=2 "$PREVIEW_BUILT"
   fi
fi

# Keep internal prebuilt stage (used by scripts/install-macos.sh --prebuilt in dev/CI)
cp -f "$DAEMON_BUILT" "$STAGE_DIR/bin/vigilia-daemon"
chmod +x "$STAGE_DIR/bin/vigilia-daemon"
cp -R "$SAVER_BUILT" "$STAGE_DIR/Vigilia.saver"
if [[ -d "$PREVIEW_BUILT" ]]; then
   cp -R "$PREVIEW_BUILT" "$STAGE_DIR/Vigilia.app"
fi

echo "[4/6] Building native macOS Installer Wizard (${PKG_PATH})..."
WORK_TMP="$(mktemp -d)"
trap 'rm -rf "$WORK_TMP"' EXIT

PKG_ROOT="$WORK_TMP/root"
PKG_SCRIPTS="$WORK_TMP/scripts"
PKG_RES="$WORK_TMP/resources"
COMP_PKG="$WORK_TMP/VigiliaComponent.pkg"
mkdir -p "$PKG_ROOT/.local/bin" "$PKG_ROOT/Library/Screen Savers" "$PKG_ROOT/Applications" "$PKG_SCRIPTS" "$PKG_RES"

cp -f "$DAEMON_BUILT" "$PKG_ROOT/.local/bin/vigilia-daemon"
chmod +x "$PKG_ROOT/.local/bin/vigilia-daemon"
cp -R "$SAVER_BUILT" "$PKG_ROOT/Library/Screen Savers/Vigilia.saver"
if [[ -d "$PREVIEW_BUILT" ]]; then
   cp -R "$PREVIEW_BUILT" "$PKG_ROOT/Applications/Vigilia.app"
fi

cat > "$PKG_SCRIPTS/postinstall" <<'POSTEOF'
#!/usr/bin/env bash
set -euo pipefail
USER_HOME="$HOME"
PLIST="$USER_HOME/Library/LaunchAgents/com.koftwentytwo.vigilia.daemon.plist"
mkdir -p "$USER_HOME/Library/LaunchAgents" "$USER_HOME/Library/Logs"

# Clean up legacy pre-0.5.0 preview bundle names if present
rm -rf "$USER_HOME/Applications/VigiliaPreview.app" 2>/dev/null || true
rm -rf "$USER_HOME/Applications/Vigilia Preview.app" 2>/dev/null || true

# Clear quarantine attributes on freshly installed bundles
xattr -dr com.apple.quarantine "$USER_HOME/Library/Screen Savers/Vigilia.saver" 2>/dev/null || true
xattr -dr com.apple.quarantine "$USER_HOME/Applications/Vigilia.app" 2>/dev/null || true
xattr -dr com.apple.quarantine "$USER_HOME/.local/bin/vigilia-daemon" 2>/dev/null || true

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
killall legacyScreenSaver 2>/dev/null || true
exit 0
POSTEOF
chmod +x "$PKG_SCRIPTS/postinstall"

COMPONENT_PLIST="$STAGE_DIR/component.plist"
pkgbuild --analyze --root "$PKG_ROOT" "$COMPONENT_PLIST" >/dev/null
/usr/libexec/PlistBuddy -c "Print" "$COMPONENT_PLIST" >/dev/null 2>&1 && {
   BUNDLE_COUNT=$(/usr/libexec/PlistBuddy -c "Print" "$COMPONENT_PLIST" 2>/dev/null | grep -c "Dict {" || true)
   for ((idx = 0; idx < BUNDLE_COUNT; idx++)); do
      /usr/libexec/PlistBuddy -c "Set :${idx}:BundleIsRelocatable false" "$COMPONENT_PLIST" 2>/dev/null || true
   done
}

pkgbuild \
   --root "$PKG_ROOT" \
   --component-plist "$COMPONENT_PLIST" \
   --scripts "$PKG_SCRIPTS" \
   --identifier "com.koftwentytwo.vigilia" \
   --version "$VERSION" \
   --install-location "/" \
   "$COMP_PKG" >/dev/null

# Plain-English branded Welcome, License, and Conclusion screens for macOS Installer.app
cat > "$PKG_RES/welcome.html" <<EOF
<!DOCTYPE html>
<html>
<head><meta charset="utf-8"><style>
body { font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif; font-size: 13px; line-height: 1.5; color: #1d1d1f; margin: 16px; }
h1 { font-size: 20px; font-weight: 600; margin-bottom: 8px; }
ul { padding-left: 18px; }
li { margin-bottom: 6px; }
</style></head>
<body>
<h1>Welcome to Vigilia ${VERSION}</h1>
<p>Vigilia brings your displays to life with a real-time, HDR 3D Mainframe Metropolis screen saver powered by Metal 3.</p>
<ul>
   <li><strong>Unified Multi-Monitor Panorama:</strong> Renders one continuous 3D scene spanning all of your displays with automatic screen-size framing.</li>
   <li><strong>100% Local &amp; Private:</strong> Uses only local machine sensors with zero AI tokens or cloud uploads.</li>
   <li><strong>OLED-Safe Design:</strong> A floating status overlay glides gently across your displays to prevent burn-in.</li>
</ul>
<p>This installer adds the <strong>Vigilia</strong> screen saver, the standalone <strong>Vigilia</strong> desktop monitor app in your Applications folder, and the lightweight background telemetry service for your user account — no administrator password required.</p>
</body>
</html>
EOF

cp -f "$REPO_ROOT/LICENSE" "$PKG_RES/license.txt"

cat > "$PKG_RES/conclusion.html" <<EOF
<!DOCTYPE html>
<html>
<head><meta charset="utf-8"><style>
body { font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif; font-size: 13px; line-height: 1.5; color: #1d1d1f; margin: 16px; }
h1 { font-size: 20px; font-weight: 600; margin-bottom: 8px; }
ol { padding-left: 18px; }
li { margin-bottom: 6px; }
</style></head>
<body>
<h1>Vigilia Is Ready</h1>
<p>Vigilia has been installed cleanly and the local background telemetry service is running.</p>
<ol>
   <li>Open <strong>System Settings &rarr; Screen Saver</strong>.</li>
   <li>Scroll to the bottom and select <strong>Vigilia</strong>.</li>
   <li>Click <strong>Options&hellip;</strong> to pick your color theme or multi-monitor preference.</li>
</ol>
<p>You can also launch <strong>Vigilia</strong> directly from your Applications folder anytime to monitor your live fleet on your desktop (or fullscreen on a dedicated display).</p>
</body>
</html>
EOF

cat > "$WORK_TMP/distribution.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
   <title>Vigilia ${VERSION}</title>
   <welcome file="welcome.html" mime-type="text/html"/>
   <license file="license.txt" mime-type="text/plain"/>
   <conclusion file="conclusion.html" mime-type="text/html"/>
   <options customize="never" require-scripts="false" hostArchitectures="arm64,x86_64"/>
   <domains enable_anywhere="false" enable_currentUserHome="true" enable_localSystem="false"/>
   <choices-outline>
      <line choice="default">
         <line choice="com.koftwentytwo.vigilia"/>
      </line>
   </choices-outline>
   <choice id="default"/>
   <choice id="com.koftwentytwo.vigilia" visible="false">
      <pkg-ref id="com.koftwentytwo.vigilia"/>
   </choice>
   <pkg-ref id="com.koftwentytwo.vigilia" version="${VERSION}" onConclusion="none">VigiliaComponent.pkg</pkg-ref>
</installer-gui-script>
EOF

if [[ -n "$APPLE_INSTALLER_IDENTITY" ]]; then
   echo "  Signing installer package with Developer ID Installer..."
   productbuild \
      --distribution "$WORK_TMP/distribution.xml" \
      --resources "$PKG_RES" \
      --package-path "$WORK_TMP" \
      --sign "$APPLE_INSTALLER_IDENTITY" \
      --timestamp \
      "$PKG_PATH" >/dev/null
   pkgutil --check-signature "$PKG_PATH"
else
   productbuild \
      --distribution "$WORK_TMP/distribution.xml" \
      --resources "$PKG_RES" \
      --package-path "$WORK_TMP" \
      "$PKG_PATH" >/dev/null
fi

notarize_and_staple() {
   local target="$1"
   if [[ -n "$APPLE_NOTARY_PROFILE" ]]; then
      echo "  Notarizing $(basename "$target") via keychain profile..."
      xcrun notarytool submit "$target" --keychain-profile "$APPLE_NOTARY_PROFILE" --wait
      xcrun stapler staple "$target"
   elif [[ -n "$APPLE_API_KEY_PATH" && -n "$APPLE_API_KEY_ID" && -n "$APPLE_API_ISSUER_ID" ]]; then
      echo "  Notarizing $(basename "$target") via App Store Connect API key..."
      xcrun notarytool submit "$target" \
         --key "$APPLE_API_KEY_PATH" \
         --key-id "$APPLE_API_KEY_ID" \
         --issuer "$APPLE_API_ISSUER_ID" \
         --wait
      xcrun stapler staple "$target"
   fi
}

notarize_and_staple "$PKG_PATH"

echo "[5/6] Building clean Apple-style disk image (${DMG_PATH})..."
DMG_SRC="$WORK_TMP/dmg-contents"
mkdir -p "$DMG_SRC"
cp -f "$PKG_PATH" "$DMG_SRC/Install Vigilia.pkg"
if [[ -d "$PREVIEW_BUILT" ]]; then
   cp -R "$PREVIEW_BUILT" "$DMG_SRC/Vigilia.app"
fi

# Apply the custom Vigilia icon directly onto "Install Vigilia.pkg" so Finder displays a crisp emblem
if [[ -f "$ICNS_DEST" ]] && command -v swift >/dev/null 2>&1; then
   swift -e "
import AppKit
let icon = NSImage(contentsOfFile: \"$ICNS_DEST\")
if let icon {
   NSWorkspace.shared.setIcon(icon, forFile: \"$DMG_SRC/Install Vigilia.pkg\", options: [])
}
" 2>/dev/null || true
fi

hdiutil create \
   -volname "Vigilia ${VERSION}" \
   -srcfolder "$DMG_SRC" \
   -ov \
   -format UDZO \
   "$DMG_PATH" >/dev/null

if [[ -n "$APPLE_SIGN_IDENTITY" ]]; then
   echo "  Code-signing disk image with Developer ID Application..."
   codesign --force --timestamp --sign "$APPLE_SIGN_IDENTITY" "$DMG_PATH"
   codesign --verify --strict --verbose=2 "$DMG_PATH"
fi
notarize_and_staple "$DMG_PATH"

echo "[6/6] Writing SHA-256 checksums..."
(
   cd "$DIST_DIR"
   shasum -a 256 "Vigilia-${VERSION}-macOS.pkg" "Vigilia-${VERSION}-macOS.dmg" > SHA256SUMS.txt
)

echo ""
echo "macOS native installers ready in $DIST_DIR:"
ls -lh "$PKG_PATH" "$DMG_PATH" "$DIST_DIR/SHA256SUMS.txt"
