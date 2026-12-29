# AgentPet

Maple follows Claude Code, Orbit follows Codex, and Sprig follows Antigravity (`agy`) in Rex. Gemini CLI is unsupported. The paw menu controls the whole desktop. No account, hooks, project files or model calls.

![Four offscreen AppKit panel captures showing working, approval, completion and idle](docs/panels.png)

**v0.1.0 development build** for macOS 15 and later. Both Apple Silicon and Intel slices are packaged. Tested on Apple Silicon with Claude Code, Codex and Antigravity in Rex 1.0.1. The local package is ad hoc signed. See [verification and performance](docs/Performance.md).

## Install and use

1. Install Rex and open it. The integration targets the Rex 1.0.1 CLI and servers supporting OSC 7501. No need to edit Rex or agent settings.
2. For a published release, download the universal ZIP or DMG and the SHA-256 file from GitHub Releases. Compare the download with the matching line in the checksum file using `shasum -a 256 filename`.
3. Move AgentPet.app into Applications. Open it and choose **Launch at login** in the paw menu. Approve the login item in System Settings if macOS requests it. A prebuilt app needs no developer tools. Ad hoc development builds may be blocked by Gatekeeper. Use a locally built copy until a notarized release is available.
4. A resting Maple appears by default. Rex monitoring follows every local session, including background tabs. The paw menu shows the connection state. If Rex starts later, AgentPet retries automatically. Choose **Rex hosts → Reconnect** to retry immediately.

Hover for a project basename when known, agent, host, session and block suffixes and elapsed time since the app observed the state. Click the pet or its speech bubble to bring Rex forward and focus its session and pane. With multiple instances of the same agent, the bubble adds the last four characters of its pane ID. Navigation needs one connected Mac Rex client. AgentPet sends no keystrokes. Drag across displays and release to snap. Right-click for a size override or use **Global size**. **Reset layout** clears saved positions and individual sizes.

**Compact summary** shows the count and the highest priority state. The **Agents** menu lists all detected panes. The app groups automatically when the estimated grid is full or there are more than 24 panes. **Pause motion** freezes animation while status updates continue. **Hide pets** persists until you show them. System Reduce Motion also stops the clock.

Remote monitoring is opt-in. Enter a trusted, preconfigured Rex host label under **Rex hosts → Add remote host**. Rex handles authentication. Do not enter a URL, credentials or SSH command. Up to eight extra labels are supported. Use one label per distinct server. Network access by Rex for that host continues until removed.

### Does it work outside Rex?

AgentPet runs independently, but discovery requires Rex. Sessions on a monitored Rex server are visible wherever you access them. Running a supported agent directly in Terminal.app, iTerm2, Ghostty or a plain tmux session does not produce a pet. Without a Rex connection, the resting companion remains available.

### How much can the pets tell?

Rex can report idle, working, input needed, completed and failed. It can distinguish questions, authentication and approvals. The CLI and agent versions determine what actually appears. An identified process without a status shows **No status**. An unrecognized wrapper without a report may be invisible. The extra poses for planning, thinking, reading, editing, execution, testing and compaction are available in the renderer. OSC 7501 does not identify these activities. AgentPet ignores messages, titles and prompt text. [Integration details](docs/Architecture.md)

![Original pose selection from the sprite generator](docs/poses.png)

### Appearance and migration

Activity appears in a pixel speech bubble above each pet. Under **Appearance**, toggle **Activity labels** to hide routine bubbles. Input requests, failures and the compact summary stay visible. Use **Appearance** to switch each agent between Maple, Orbit, Sprig and one imported sheet. Load a transparent PNG or WebP, then assign **Custom**. Export/import a JSON file to transfer global size, captions, snap, translucency, character choices, grouping and any embedded sheet. This excludes machine layout, Rex hosts, live activity and login consent. Only share art you have permission to distribute. Export includes the original image bytes and any embedded metadata. [Atlas specification](docs/Architecture.md#sprite-sheets)

## Build on a Mac

Use Xcode 16+ or a Swift 6 toolchain with macOS SDK, Swift Testing and Apple packaging tools. No package downloads.

```sh
scripts/test.sh
scripts/build.sh
open dist/AgentPet.app
scripts/package.sh
```

Use the bundle for running the app. A bare SwiftPM executable has no packaged art. `scripts/install.sh` copies a build into Applications and opens it, refusing to overwrite another copy. Pass `"$HOME/Applications"` for a user-only install. [Build and release instructions](docs/Release.md)

## Update or remove

Quit from the paw menu. Replace the old app in the same Applications directory with the new version. Launch once and check login registration. Preferences survive replacement. Sessions are rediscovered. There is no updater or background download.

For removal, turn off **Launch at login**, quit and move the app to Trash. If macOS shows a pending login request, remove it under System Settings → General → Login Items & Extensions. To remove stored appearance, positions and remote labels too, delete `~/Library/Application Support/AgentPet` and run `defaults delete app.agentpet.AgentPet`. Exported files remain wherever you saved them.

With a source checkout, quit first and run `scripts/uninstall.sh /Applications --purge`. This unregisters the login item and deletes the app and preferences. Omit `--purge` to keep preferences. No Rex or agent files are changed.

[Security](SECURITY.md) · [Contributing](CONTRIBUTING.md) · [Release notes](CHANGELOG.md) · [MIT license](LICENSE)
