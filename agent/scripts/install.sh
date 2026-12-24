#!/bin/bash
# Run on the employee's Mac, in that person's account: bash install.sh
# Run it again to update; the token and any unsent activity are kept.
# To enter a different token, also keeping unsent activity: bash install.sh --new-token
set -euo pipefail
cd "$(dirname "$0")"

label=studio.ritmo.agent
app="$HOME/Applications/Ritmo.app"
support="$HOME/Library/Application Support/Ritmo"
plist="$HOME/Library/LaunchAgents/$label.plist"

[ "$(uname)" = Darwin ] || { echo "Run this on a Mac."; exit 1; }
[ "$(id -u)" -ne 0 ] || { echo "Run this without sudo, in the employee's own account."; exit 1; }
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 13 ] || {
  echo "Ritmo needs macOS 13 or newer. This Mac has $(sw_vers -productVersion)."; exit 1; }
[ -d Ritmo.app ] || { echo "Ritmo.app is missing. Run the install.sh inside the built Ritmo folder."; exit 1; }

mkdir -p "$support" "$HOME/Applications" "$HOME/Library/LaunchAgents"
chmod 700 "$support"

if [ ! -s "$support/token" ] || [ "${1:-}" = --new-token ]; then
  read -r -s -p "Paste this Mac's token from the dashboard: " token; echo
  [[ "$token" =~ ^[0-9a-f]{64}$ ]] || { echo "That is not a valid token (64 letters and digits)."; exit 1; }
  (umask 077; printf '%s' "$token" > "$support/token")
fi

launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
for _ in 1 2 3 4 5 6 7 8 9 10; do # bootout returns before the agent has finished saving
  launchctl print "gui/$(id -u)/$label" >/dev/null 2>&1 || break
  sleep 0.5
done
rm -rf "$app"
cp -R Ritmo.app "$app"
xattr -dr com.apple.quarantine "$app" 2>/dev/null || true
# macOS ties the browser permission to the exact build, so an old answer would block a new version.
tccutil reset AppleEvents "$label" >/dev/null 2>&1 || true
sed "s|__APP__|$app|" "$label.plist" > "$plist"
launchctl enable "gui/$(id -u)/$label"
launchctl bootstrap "gui/$(id -u)" "$plist"
echo "Installed. Look for the clock icon in the menu bar; it starts at every login."
echo "When macOS asks whether Ritmo may control Google Chrome or Safari, click Allow (or OK)."
