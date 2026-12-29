# Release procedure

The version source is Info.plist. Increment the semantic version and integer build number together. Confirm ownership of the chosen bundle identifier before the first signed release. Changing it later affects preferences and login registration. Review [validation](Performance.md) before public distribution.

## Build locally

```sh
scripts/test.sh
scripts/preview.sh
scripts/rex-smoke.sh
scripts/package.sh
scripts/desktop-smoke.sh
(cd dist && shasum -a 256 -c AgentPet-v0.1.0-universal-dev.sha256)
```

Packaging compiles each CPU target with SwiftPM release optimization, joins the slices with lipo, copies the character PNGs, builds the icon, strips symbols and signs. It produces a development ZIP and compressed HFS+ DMG with an Applications link, plus SHA-256 checksums. Use `DMG=0 scripts/package.sh` for ZIP only. A consistent command sequence is provided. SDK differences, signatures, timestamps and disk image metadata prevent a byte-for-byte guarantee.

By default the signature is ad hoc. There is no Apple trust chain or notarization. GitHub CI builds development artifacts for checks. The manually dispatched release workflow only produces downloadable workflow artifacts and has read-only repository permissions.

## Developer ID and notarization

Obtain Apple Developer Program membership, a Developer ID Application certificate including its private key, and an App Store Connect team API key with notarization access. On a local release Mac import the identity into Keychain. Set `SIGN_IDENTITY` to its full Developer ID Application name, `NOTARY_KEY` to the protected .p8 file path, and `NOTARY_KEY_ID` and `NOTARY_ISSUER` to the Apple key and issuer IDs. Run `scripts/package.sh` only when authorized to submit to Apple. It signs with hardened runtime, submits a ZIP, staples and assesses the app, rebuilds the ZIP, then signs, submits and staples the DMG. Setting only the identity yields a signed-only build.

For Actions, create a protected **release** environment with required reviewers and restrict it to trusted version tags. Set these environment secrets in Settings → Environments → release. Never put them in source control or shell history.

| Secret | Value |
| --- | --- |
| DEVELOPER_ID_P12_BASE64 | Base64 of the exported Developer ID identity |
| DEVELOPER_ID_PASSWORD | Export password |
| SIGN_IDENTITY | Complete signing identity |
| NOTARY_KEY_BASE64 | Base64 of the team API key file |
| NOTARY_KEY_ID | Key ID |
| NOTARY_ISSUER | Issuer UUID |

The workflow uses a temporary keychain and removes key files on exit. Signing, notarization, GitHub workflows and publication have not been exercised remotely.

## Publish only after approval

If handed a bundle instead of a regular working tree, clone it into a fresh directory first. This removes the local bundle URL from the remote list.

```sh
git clone -b main dist/AgentPet-v0.1.0.bundle AgentPet-release
cd AgentPet-release
git remote remove origin
```

Confirm the app includes the MIT notice. Complete desktop validation, review and commit the release notes and fixes, then use GitHub CLI from a clean checkout. These commands create public resources. They assume a new repository in the signed-in user's account.

```sh
gh auth status
owner=$(gh api user --jq .login)
gh repo create "$owner/AgentPet" --public --source=. --remote=origin
git push -u origin main
git tag -a v0.1.0 -m 'AgentPet v0.1.0'
git push origin v0.1.0
gh workflow run release.yml --ref v0.1.0 -f notarize=true
gh run list --workflow release.yml --branch v0.1.0
```

Use the displayed run ID for the next commands. If the release environment requires review, approve the intended run in Actions. Confirm CI passed on the tagged commit. Inspect the downloaded package on a clean Mac before publishing.

```sh
read -r run_id
gh run watch "$run_id" --exit-status
gh run download "$run_id" -n AgentPet-v0.1.0 -D dist/release
(cd dist/release && shasum -a 256 -c AgentPet-v0.1.0-universal.sha256)
gh release create v0.1.0 --verify-tag --draft --title 'AgentPet v0.1.0' \
  --notes-file CHANGELOG.md dist/release/*.zip dist/release/*.dmg dist/release/*.sha256
gh release edit v0.1.0 --draft=false
```

`scripts/install.sh` downloads the ZIP and `.sha256` of the latest published release, so keep those asset names and the `v` tag prefix.

For a future Homebrew tap, create `Casks/agentpet.rb` with the verified notarized DMG URL and SHA-256, a macOS Sequoia minimum, the AgentPet.app artifact and optional zap entries for its preferences and Application Support. Test installation, upgrade, login removal and uninstall on clean machines before announcing a cask.
