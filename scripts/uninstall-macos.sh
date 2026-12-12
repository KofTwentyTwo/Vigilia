#!/usr/bin/env bash
set -euo pipefail

PURGE_CONFIG="false"
while [[ $# -gt 0 ]]; do
   case "$1" in
      --purge-config)
         PURGE_CONFIG="true"
         shift
         ;;
      -h|--help)
         echo "Usage: $0 [--purge-config]"
         exit 0
         ;;
      *)
         echo "Unknown option: $1" >&2
         exit 1
         ;;
   esac
done

PLIST_PATH="$HOME/Library/LaunchAgents/com.koftwentytwo.vigilia.daemon.plist"
launchctl bootout "gui/$(id -u)" "$PLIST_PATH" 2>/dev/null || true
rm -f "$PLIST_PATH"
rm -f "$HOME/.local/bin/vigilia-daemon"
rm -rf "$HOME/Library/Screen Savers/Vigilia.saver"
rm -rf "$HOME/Applications/Vigilia.app"
rm -rf "$HOME/Applications/Vigilia Preview.app"
rm -rf "$HOME/Applications/VigiliaPreview.app"

if [[ "$PURGE_CONFIG" == "true" ]]; then
   rm -rf "$HOME/.config/vigilia"
   rm -rf "$HOME/Library/Application Support/Vigilia"
   echo "Purged Vigilia config and local snapshot state."
fi

echo "Vigilia uninstalled cleanly from macOS."
