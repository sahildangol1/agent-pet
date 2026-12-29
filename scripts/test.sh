#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
args=(--disable-xctest --enable-swift-testing)
if [[ ${LOCAL_SANDBOX:-0} == 1 ]]; then args+=(--disable-sandbox --manifest-cache none); fi
dev="$(xcode-select -p)/Library/Developer"
if [[ -d "$dev/Frameworks/Testing.framework" ]]; then
    args+=(-Xswiftc "-F$dev/Frameworks" -Xlinker -rpath -Xlinker "$dev/Frameworks" -Xlinker -rpath -Xlinker "$dev/usr/lib")
fi
swift test "${args[@]}"
