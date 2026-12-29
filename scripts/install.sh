#!/bin/bash
# Installs or updates AgentPet. Works from a checkout, or on its own:
#   curl -fsSL https://raw.githubusercontent.com/sahildangol1/agent-pet/main/scripts/install.sh | bash
set -euo pipefail

repo=${AGENTPET_REPO:-https://github.com/sahildangol1/agent-pet}
work=

id() { plutil -extract CFBundleIdentifier raw "$1/Contents/Info.plist" 2>/dev/null; }

# Builds for this processor only.
build() {
    xcrun --find swift >/dev/null 2>&1 || { echo 'Swift is missing. Run: xcode-select --install' >&2; exit 1; }
    ARCHS=$(uname -m) "$1/scripts/build.sh"
    app="$1/dist/AgentPet.app"
}

# Succeeds only for a published release whose checksum matches.
download() {
    local tag base
    tag=$(curl -fsSLI -o /dev/null -w '%{url_effective}' "$repo/releases/latest") || return 1
    [[ "$tag" == */tag/v* ]] || return 1
    tag=${tag##*/}
    for base in "AgentPet-$tag-universal" "AgentPet-$tag-universal-dev"; do
        curl -fsSL "$repo/releases/download/$tag/$base.zip" -o "$work/$base.zip" 2>/dev/null || continue
        curl -fsSL "$repo/releases/download/$tag/$base.sha256" -o "$work/sums" || return 1
        (cd "$work" && grep -F "  $base.zip" sums | shasum -a 256 -c -) || { echo 'Checksum mismatch. Nothing was installed.' >&2; exit 1; }
        ditto -x -k "$work/$base.zip" "$work/release"
        app="$work/release/AgentPet.app"
        return
    done
    return 1
}

main() {
    local dir=${1:-/Applications} app= here=
    if [[ $# == 0 && ! -w "$dir" ]]; then dir="$HOME/Applications"; fi
    local target="$dir/AgentPet.app"
    if [[ -L "$target" ]] || [[ -e "$target" && "$(id "$target")" != app.agentpet.AgentPet ]]; then
        echo "$target is not AgentPet. Move it first." >&2
        exit 1
    fi
    work=$(mktemp -d)
    trap 'rm -rf "$work" "${stage:-}"' EXIT
    # Empty when piped into bash.
    if [[ -n ${BASH_SOURCE[0]:-} ]]; then here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd); fi
    if [[ -n "$here" && -f "$here/Package.swift" ]]; then
        build "$here"
    elif ! download; then
        echo 'No published release. Building from source.'
        mkdir "$work/source"
        curl -fsSL "$repo/archive/refs/heads/main.tar.gz" | tar -xz --strip-components 1 -C "$work/source"
        build "$work/source"
    fi
    mkdir -p "$dir"
    stage=$(mktemp -d "$dir/.agentpet.XXXXXX")
    # Copy and verify before touching the installed app.
    ditto "$app" "$stage/AgentPet.app"
    codesign --verify --strict "$stage/AgentPet.app"
    [[ "$(id "$stage/AgentPet.app")" == app.agentpet.AgentPet ]]
    # A normal quit lets the app stop its Rex client.
    osascript -l JavaScript -e 'ObjC.import("AppKit"); $.NSRunningApplication.runningApplicationsWithBundleIdentifier("app.agentpet.AgentPet").js.forEach(a => a.terminate)' >/dev/null
    for _ in {1..50}; do pgrep -x AgentPet >/dev/null || break; sleep .2; done
    if pgrep -x AgentPet >/dev/null; then echo 'AgentPet did not quit. Quit it from the paw menu and retry.' >&2; exit 1; fi
    rm -rf "$target"
    mv "$stage/AgentPet.app" "$target"
    open "$target"
    echo "Installed $(plutil -extract CFBundleShortVersionString raw "$target/Contents/Info.plist") in $dir"
}

# Reading to the last line first means a cut-off download runs nothing.
main "$@" </dev/null
