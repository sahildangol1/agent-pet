#!/bin/bash
# Only a throwaway server with synthetic OSC output. Never touches the default socket.
set -euo pipefail
cd "$(dirname "$0")/.."
rex=$(command -v rex)
dir=$(mktemp -d /private/tmp/AgentPet.XXXXXX)
server=
stream=
cleanup() {
    if [[ -n "$stream" ]]; then kill "$stream" 2>/dev/null || true; fi
    if [[ -n "$server" ]]; then kill "$server" 2>/dev/null || true; wait "$server" || true; fi
    rm -rf "$dir"
}
trap cleanup EXIT
swiftc -O -package-name AgentPet Sources/PetCore/*.swift Tools/Smoke.swift -o "$dir/check"
export HOME="$dir"
unset REX_SERVER REX_BLOCK REX_CLIENT REX_SESSION REX_CONFIG
touch "$dir/init.lua"
socket="unix://$dir/server.sock"
"$rex" server run --state-dir "$dir/state" --config "$dir/init.lua" --no-fs --restore=false --listen "$socket" &
server=$!
for i in {1..50}; do
    [[ -S "$dir/server.sock" ]] && break
    kill -0 "$server" || exit 1
    sleep .1
done
[[ -S "$dir/server.sock" ]]
cli=("$rex" --autostart=false -S "$socket")
"${cli[@]}" events --all --json > "$dir/events" &
stream=$!
sleep .4
"${cli[@]}" new pet-smoke --shell=none -- /bin/sh -c 'printf "\033]7501;state=blocked:kind=permission:app=codex\007"; sleep 4; printf "\033]7501;state=clear\007"; sleep 1' >/dev/null
sleep 1
"${cli[@]}" do -e "$("$dir/check")" --json > "$dir/snapshot"
sleep 4
"$dir/check" "$dir/snapshot" "$dir/events"
