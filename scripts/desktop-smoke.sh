#!/bin/bash
set -euo pipefail
# Runs the packaged app on the current desktop with a disposable home and Rex server.
cd "$(dirname "$0")/.."
if pgrep -x AgentPet >/dev/null; then echo "Quit AgentPet before the desktop test." >&2; exit 1; fi
[[ -x dist/AgentPet.app/Contents/MacOS/AgentPet ]] || scripts/build.sh
mkdir -p .build
swiftc Tools/DesktopProbe.swift -o .build/DesktopProbe
unset REX_SERVER REX_BLOCK REX_CLIENT REX_SESSION REX_CONFIG
rex=$(command -v rex)
app="$PWD/dist/AgentPet.app/Contents/MacOS/AgentPet"
probe="$PWD/.build/DesktopProbe"
dir=$(mktemp -d /private/tmp/pets.XXXXXX)
server=
pid=
quitapp() {
    local child
    child=$(pgrep -P "$pid" -x rex || true)
    "$probe" "$pid" terminate
    wait "$pid" || true
    sleep 0.5
    if [[ -n "$child" ]] && kill -0 "$child" 2>/dev/null; then echo "CLI remained after quit"; return 1; fi
    pid=
}
cleanup() {
    if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; fi
    if [[ -n "$server" ]]; then kill "$server" 2>/dev/null || true; wait "$server" || true; fi
    rm -rf "$dir"
}
trap cleanup EXIT
mkdir -p "$dir/.local/bin" "$dir/Library/Application Support/rex"
ln -s "$rex" "$dir/.local/bin/rex"
touch "$dir/init.lua"
socket="unix://$dir/Library/Application%20Support/rex/server.sock"
newserver() {
    HOME="$dir" "$rex" server run --listen "$socket" --state-dir "$dir/state" --no-fs --config "$dir/init.lua" --restore=false --log-level error &
    server=$!
    for i in {1..50}; do
        [[ -S "$dir/Library/Application Support/rex/server.sock" ]] && break
        kill -0 "$server"
        sleep .1
    done
    [[ -S "$dir/Library/Application Support/rex/server.sock" ]]
}
startapp() {
    CFFIXED_USER_HOME="$dir" HOME="$dir" "$app" "$@" &
    pid=$!
    sleep 3
    kill -0 "$pid"
}
add() {
    HOME="$dir" "$rex" --autostart=false -S "$socket" new "probe$1" --shell=none -- /bin/sh -c 'printf "\033]7501;state=working:app=%s\007" "$1"; exec /bin/sleep 160' sh "$2" >/dev/null
}
check() {
    for i in {1..70}; do
        actual=$("$probe" "$pid")
        if [[ "$actual" == "$1" ]]; then echo "Verified $actual panels"; return; fi
        sleep .3
    done
    echo "Expected $1 panels, found $actual"; exit 1
}
measure() {
    sleep 3
    scripts/sample.sh 12 >".build/desktop-$1.csv"
    awk -F, 'NR>1 {c+=$3;r+=$4; if($4>peak)peak=$4}END{print NR-1,"samples",c/(NR-1),"% CPU",r/(NR-1),"KiB mean",peak,"KiB peak"}' ".build/desktop-$1.csv"
}
newserver
startapp
check 1
measure idle
add 1 codex
sleep 1
measure one
for i in {2..5}; do add "$i" claude-code; done
check 5
measure five
for i in {6..10}; do add "$i" antigravity; done
check 10
measure ten
quitapp
startapp
check 10
echo "Restart recovered all agents"
kill "$server"; wait "$server" || true; server=
newserver
add 1 claude-code
add 2 codex
check 2
echo "Recovered after isolated server restart"
quitapp
startapp -hidden YES
check 0
measure hidden
quitapp
echo "PASS"
