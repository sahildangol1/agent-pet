#!/bin/bash
set -euo pipefail
app="${1:-/Applications}/AgentPet.app"
[[ ! -L "$app" && "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" == app.agentpet.AgentPet ]]
if pgrep -x AgentPet >/dev/null; then echo 'Quit AgentPet first.' >&2; exit 1; fi
codesign --verify --strict "$app"
"$app/Contents/MacOS/AgentPet" --unregister-login
rm -rf "$app"
if [[ ${2:-} == --purge ]]; then
    defaults delete app.agentpet.AgentPet 2>/dev/null || true
    rm -rf "$HOME/Library/Application Support/AgentPet"
fi
