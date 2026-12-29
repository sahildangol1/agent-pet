#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh
app=dist/AgentPet.app
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
base=AgentPet-v$version-universal
notarize() {
    xcrun notarytool submit "$1" --key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER" --wait
}
if [[ -n ${NOTARY_KEY:-} ]]; then
    : "${SIGN_IDENTITY:?Developer ID required}" "${NOTARY_KEY_ID:?}" "${NOTARY_ISSUER:?}"
    ditto -c -k --keepParent "$app" .build/submit.zip
    notarize .build/submit.zip
    xcrun stapler staple "$app"
    spctl --assess --type execute "$app"
elif [[ -z ${SIGN_IDENTITY:-} ]]; then
    base=$base-dev
else
    base=$base-signed-only
fi
output=dist/$base
ditto -c -k --keepParent "$app" "$output.zip"
files=("$base.zip")
if [[ ${DMG:-1} == 1 ]]; then
    stage=$(mktemp -d .build/dmg.XXXXXX)
    trap 'rm -rf "$stage"' EXIT
    ditto "$app" "$stage/AgentPet.app"
    ln -s /Applications "$stage/Applications"
    hdiutil create -ov -fs HFS+ -format UDZO -volname AgentPet -srcfolder "$stage" "$output.dmg"
    if [[ -n ${SIGN_IDENTITY:-} ]]; then
        codesign --force --timestamp --sign "$SIGN_IDENTITY" "$output.dmg"
    fi
    if [[ -n ${NOTARY_KEY:-} ]]; then
        notarize "$output.dmg"
        xcrun stapler staple "$output.dmg"
    fi
    hdiutil verify "$output.dmg"
    # An intact disk image can still contain an invalid signed app.
    mountpoint=$(mktemp -d "$PWD/.build/mount.XXXXXX")
    hdiutil attach -readonly -nobrowse -mountpoint "$mountpoint" "$output.dmg" >/dev/null
    trap 'hdiutil detach "$mountpoint"; rmdir "$mountpoint"; rm -rf "$stage"' EXIT
    codesign --verify --strict "$mountpoint/AgentPet.app"
    cmp LICENSE "$mountpoint/AgentPet.app/Contents/Resources/LICENSE"
    files+=("$base.dmg")
fi
(cd dist; shasum -a 256 "${files[@]}" > "$base.sha256"; shasum -a 256 -c "$base.sha256")
