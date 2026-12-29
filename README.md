# AgentPet

Maple follows Claude Code, Orbit follows Codex, and Sprig follows Antigravity (`agy`) in Rex and Apple's Terminal. The paw menu controls the whole desktop. No account, hooks, project files or model calls.

![Four offscreen AppKit panel captures showing working, approval, completion and idle](docs/panels.png)

**v0.1.0 development build** for macOS 15 and later. Both Apple Silicon and Intel slices are packaged. Tested on Apple Silicon with Claude Code, Codex and Antigravity in Rex 1.0.1. The local package is ad hoc signed. See [verification and performance](docs/Performance.md).

## Supported terminals

AgentPet is a separate Mac app, but it only sees agents in these terminals:

| Terminal | Pet appears | Live status | Click opens |
|---|---|---|---|
| Rex (tested with 1.0.1) | Yes | Working, input needed, done, failed | Session and pane |
| Apple Terminal | Yes | No, shows **No status** | Window and tab |
| iTerm2, Ghostty, tmux, others | No | No | No |

Rex is optional if you only use Apple Terminal.

## Install and use

1. Install Xcode 16 or later, or its command line tools (`xcode-select --install`). Then run:

   ```sh
   git clone https://github.com/sahildangol1/agent-pet.git
   cd agent-pet
   scripts/install.sh
   ```

2. Maple rests on your desktop until an agent starts. **To update later**, run `git pull && scripts/install.sh` in the same folder. Your settings are kept.
3. Run `claude`, `codex` or `agy` in a supported terminal. A pet appears within a few seconds and leaves when the agent exits. No agent or terminal settings to change.
4. Click a pet to jump to its exact tab. For Rex, first turn on **Remote Control** in Rex → Settings → General. It is off by default and lets programs connected to your Rex server control the Rex app. For Apple Terminal, macOS asks once for permission. If you declined, allow it under System Settings → Privacy & Security → Automation.

| To | Do this |
|---|---|
| Move a pet | Drag it. **Reset layout** undoes all moves and sizes |
| Resize | Right-click the pet, or **Global size** for all |
| See project, agent and elapsed time | Hover |
| Combine all pets into one | **Compact summary**. Automatic above 24 agents or when the screen is full |
| Hide or freeze pets | **Hide pets** or **Pause motion** |
| Start with your Mac | **Launch at login** |
| Fix a lost Rex connection | **Rex hosts → Reconnect** |

Bold items are in the paw menu in the menu bar. AgentPet never types into your terminal. Clicking a Rex pet needs exactly one connected Mac Rex client.

**Remote Rex hosts** are opt-in. Add up to eight trusted labels from `rex hosts` under **Rex hosts → Add remote host**. Enter only the label, never a URL or credentials. Rex handles authentication and keeps connecting until you remove the host.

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

Use the bundle for running the app. A bare SwiftPM executable has no packaged art. `scripts/install.sh` builds, quits a running AgentPet, installs or replaces it in Applications and opens it. Pass `"$HOME/Applications"` for a user-only install. [Build and release instructions](docs/Release.md)

## Update or remove

Run `git pull && scripts/install.sh`. Preferences survive and sessions are rediscovered. Check **Launch at login** afterwards. There is no background updater.

For removal, turn off **Launch at login**, quit and move the app to Trash. If macOS shows a pending login request, remove it under System Settings → General → Login Items & Extensions. To remove stored appearance, positions and remote labels too, delete `~/Library/Application Support/AgentPet` and run `defaults delete app.agentpet.AgentPet`. Exported files remain wherever you saved them.

With a source checkout, quit first and run `scripts/uninstall.sh /Applications --purge`. This unregisters the login item and deletes the app and preferences. Omit `--purge` to keep preferences. No Rex or agent files are changed.

[Security](SECURITY.md) · [Contributing](CONTRIBUTING.md) · [Release notes](CHANGELOG.md) · [MIT license](LICENSE)
