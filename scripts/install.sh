#!/bin/bash
set -euo pipefail
# Installs AgentPet or updates an existing copy.
cd "$(dirname "$0")/.."
dir="${1:-/Applications}"
target="$dir/AgentPet.app"
id() { plutil -extract CFBundleIdentifier raw "$1/Contents/Info.plist" 2>/dev/null; }
if [[ -L "$target" ]] || [[ -e "$target" && "$(id "$target")" != app.agentpet.AgentPet ]]; then
    echo "$target is not AgentPet. Move it first." >&2
    exit 1
fi
xcrun --find swift >/dev/null 2>&1 || { echo 'Swift is missing. Run: xcode-select --install' >&2; exit 1; }
scripts/build.sh
mkdir -p "$dir"
stage=$(mktemp -d "$dir/.agentpet.XXXXXX")
trap 'rm -rf "$stage"' EXIT
# Copy and verify before touching the installed app.
ditto dist/AgentPet.app "$stage/AgentPet.app"
codesign --verify --strict "$stage/AgentPet.app"
# A normal quit lets the app stop its Rex client.
osascript -l JavaScript -e 'ObjC.import("AppKit"); $.NSRunningApplication.runningApplicationsWithBundleIdentifier("app.agentpet.AgentPet").js.forEach(a => a.terminate)' >/dev/null
for _ in {1..50}; do pgrep -x AgentPet >/dev/null || break; sleep .2; done
if pgrep -x AgentPet >/dev/null; then echo 'AgentPet did not quit. Quit it from the paw menu and retry.' >&2; exit 1; fi
rm -rf "$target"
mv "$stage/AgentPet.app" "$target"
open "$target"
echo "Installed $(plutil -extract CFBundleShortVersionString raw "$target/Contents/Info.plist") in $dir"
