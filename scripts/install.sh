#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
src=dist/AgentPet.app
[[ -d "$src" ]] || scripts/build.sh
codesign --verify --strict "$src"
dir="${1:-/Applications}"
mkdir -p "$dir"
target="$dir/AgentPet.app"
if [[ -e "$target" ]]; then
    echo 'Quit AgentPet and replace the existing app in Finder.' >&2
    exit 1
fi
ditto "$src" "$target"
codesign --verify --strict "$target"
open "$target"
