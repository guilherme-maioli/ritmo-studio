#!/bin/bash
# Run on a Mac: builds agent/dist/Ritmo, the folder to copy to each employee's Mac.
set -euo pipefail
cd "$(dirname "$0")/.."

[ "$(uname)" = Darwin ] || { echo "Run this on a Mac."; exit 1; }
[ -f server.env ] || { echo "Copy server.env.example to server.env and fill it in first."; exit 1; }
source server.env
[[ "${SUPABASE_URL:-}" =~ ^https://[A-Za-z0-9.-]+$ ]] || { echo "SUPABASE_URL should look like https://abc.supabase.co"; exit 1; }
[[ "${SUPABASE_PUBLISHABLE_KEY:-}" =~ ^sb_publishable_[A-Za-z0-9_-]+$ ]] || {
  echo "SUPABASE_PUBLISHABLE_KEY must be the key starting with sb_publishable_"; exit 1; }

# Built one architecture at a time, which avoids needing Xcode's own build system.
for arch in arm64 x86_64; do
  swift build -c release --product RitmoAgent --triple "$arch-apple-macosx13.0" --scratch-path ".build/$arch"
done

out=dist/Ritmo
rm -rf "$out"
contents="$out/Ritmo.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
lipo -create -output "$contents/MacOS/Ritmo" \
  "$(swift build -c release --triple arm64-apple-macosx13.0 --scratch-path .build/arm64 --show-bin-path)/RitmoAgent" \
  "$(swift build -c release --triple x86_64-apple-macosx13.0 --scratch-path .build/x86_64 --show-bin-path)/RitmoAgent"
cp Resources/Info.plist "$contents/Info.plist"
printf '{"url":"%s","publicKey":"%s"}\n' "$SUPABASE_URL" "$SUPABASE_PUBLISHABLE_KEY" > "$contents/Resources/server.json"
cp Resources/studio.ritmo.agent.plist scripts/install.sh scripts/uninstall.sh "$out/"
codesign --force --sign - "$out/Ritmo.app"
codesign --verify --strict "$out/Ritmo.app"
echo "Done. Copy the folder $PWD/$out to each Mac and run: bash install.sh"
