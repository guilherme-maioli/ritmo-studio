#!/bin/bash
# Removes Ritmo from this account, including activity that was not sent yet.
set -euo pipefail
label=studio.ritmo.agent
launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
tccutil reset AppleEvents "$label" >/dev/null 2>&1 || true
rm -f "$HOME/Library/LaunchAgents/$label.plist"
rm -rf "$HOME/Applications/Ritmo.app" "$HOME/Library/Application Support/Ritmo"
defaults delete "$label" 2>/dev/null || true
echo "Ritmo was removed from this account."
