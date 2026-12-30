#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=dist/AgentPet.app
archs=${ARCHS:-arm64 x86_64}
mkdir -p dist .build
stage=$(mktemp -d .build/stage.XXXXXX)
trap 'rm -rf "$stage"' EXIT
dest=$stage/AgentPet.app/Contents
mkdir -p "$dest/MacOS" "$dest/Resources"
cp Info.plist "$dest/"
cp LICENSE Art/{Maple,Orbit,Sprig,Onyx}.png "$dest/Resources/"
icons=$stage/AgentPet.iconset
mkdir "$icons"
for n in 16 32 128 256 512; do
    sips -z "$n" "$n" Art/Icon.png --out "$icons/icon_${n}x$n.png" >/dev/null
    sips -z "$((2*n))" "$((2*n))" Art/Icon.png --out "$icons/icon_${n}x$n@2x.png" >/dev/null
done
swift Tools/Icon.swift "$icons" "$dest/Resources/AgentPet.icns"
slices=()
for arch in $archs; do
    args=(-c release --triple "$arch-apple-macosx" --product AgentPet -Xswiftc -Osize -Xlinker -dead_strip)
    if [[ ${LOCAL_SANDBOX:-0} == 1 ]]; then args+=(--disable-sandbox --manifest-cache none); fi
    swift build "${args[@]}"
    bin=$(swift build "${args[@]}" --show-bin-path)
    slices+=("$bin/AgentPet")
done
exe="$dest/MacOS/AgentPet"
lipo -create "${slices[@]}" -output "$exe"
lipo "$exe" -verify_arch $archs
strip -x "$exe"
if [[ -n ${SIGN_IDENTITY:-} ]]; then
    codesign --force --options runtime --entitlements AgentPet.entitlements --timestamp --sign "$SIGN_IDENTITY" "$stage/AgentPet.app"
else
    codesign --force --sign - "$stage/AgentPet.app"
fi
codesign --verify --strict --verbose=2 "$stage/AgentPet.app"
plutil -lint "$dest/Info.plist"
rm -rf "$app"
mv "$stage/AgentPet.app" "$app"
file "$app/Contents/MacOS/AgentPet"
