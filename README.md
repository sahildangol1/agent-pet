# AgentPet

Desktop pets that show what your coding agents are doing, in almost any Mac terminal. Click one to jump to its agent. No account, hooks, project files or model calls.

![Four offscreen AppKit panel captures showing working, approval, completion and idle](docs/panels.png)

**v0.2.0** for macOS 15 and later. Both Apple Silicon and Intel slices are packaged. Tested on Apple Silicon with Claude Code, Codex, Antigravity and OpenCode in Rex 1.0.1. The package is ad hoc signed and not notarized. See [verification and performance](docs/Performance.md).

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/sahildangol1/agent-pet/main/scripts/install.sh | bash
```

Run it again to update. Your settings are kept.

It installs the latest release after checking its checksum. Until a release is published it builds from source, which needs Xcode 16 or later, or its command line tools (`xcode-select --install`). Without write access to Applications it uses the Applications folder in your home.

## Supported agents

| Agent | Command | Pet |
|---|---|---|
| Claude Code | `claude` | Maple |
| Codex | `codex` | Orbit |
| Antigravity | `agy` | Sprig |
| OpenCode | `opencode` | Onyx |

You can swap pets or load your own under **Appearance** in the paw menu.

## Supported terminals

| Terminal | Live status | Click opens |
|---|---|---|
| Rex (tested with 1.0.1) | Working, input needed, done, failed | Session and pane |
| Apple Terminal, iTerm2, Ghostty 1.4+, Warp | Yes, see below | Exact tab |
| kitty | Yes, see below | Exact tab if you enabled [remote control](https://sw.kovidgoyal.net/kitty/remote-control/) with `listen_on`, otherwise the app |
| Alacritty, WezTerm, VS Code, Cursor, Zed, JetBrains and other apps that run a shell | Yes, see below | The app |
| tmux, screen, zellij | Yes, see below | The tab attached to it, when there is exactly one |

There is no fixed list: a pet appears for any Mac app with a supported agent in one of its terminals. Agents running on another machine over SSH are not seen. Outside Rex, status works like this:

- **Claude Code** reports working, idle, approval needed and input needed.
- **Codex, Antigravity and OpenCode** show working or idle, judged by whether they are drawing to the terminal. An approval request looks idle.

Live status was checked in Ghostty, kitty, Alacritty and Warp with a stand-in agent. See [verification](docs/Performance.md).

## Use

1. Maple rests on your desktop until an agent starts.
2. Start an agent. A pet appears within a few seconds and leaves when the agent exits. No agent or terminal settings to change.
3. Click a pet to jump to it. For Rex, first turn on **Remote Control** in Rex → Settings → General. It is off by default and lets programs connected to your Rex server control the Rex app. For Apple Terminal, iTerm2 and Ghostty, macOS asks once for permission. If you declined, allow it under System Settings → Privacy & Security → Automation.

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

Rex can report idle, working, input needed, completed and failed. It can distinguish questions, authentication and approvals. The CLI and agent versions determine what actually appears. In Rex, an identified process without a status shows **No status**. An unrecognized wrapper without a report may be invisible. The extra poses for planning, thinking, reading, editing, execution, testing and compaction are available in the renderer. OSC 7501 does not identify these activities. AgentPet ignores messages, titles and prompt text. [Integration details](docs/Architecture.md)

![Original pose selection from the sprite generator](docs/poses.png)

### Appearance and migration

Activity appears in a pixel speech bubble above each pet. Under **Appearance**, toggle **Activity labels** to hide routine bubbles. Input requests, failures and the compact summary stay visible. Use **Appearance** to switch each agent between Maple, Orbit, Sprig, Onyx and one imported sheet. Load a transparent PNG or WebP, then assign **Custom**. Export/import a JSON file to transfer global size, captions, snap, translucency, character choices, grouping and any embedded sheet. This excludes machine layout, Rex hosts, live activity and login consent. Only share art you have permission to distribute. Export includes the original image bytes and any embedded metadata. [Atlas specification](docs/Architecture.md#sprite-sheets)

## Build on a Mac

Use Xcode 16+ or a Swift 6 toolchain with macOS SDK, Swift Testing and Apple packaging tools. No package downloads.

```sh
scripts/test.sh
scripts/build.sh
open dist/AgentPet.app
scripts/package.sh
```

Use the bundle for running the app. A bare SwiftPM executable has no packaged art. From a checkout, `scripts/install.sh` builds for this Mac's processor, quits a running AgentPet, installs or replaces it in Applications and opens it. Pass a folder to install elsewhere. [Build and release instructions](docs/Release.md)

## Update or remove

Run the install command again, or `git pull && scripts/install.sh` in a checkout. Preferences survive and sessions are rediscovered. Check **Launch at login** afterwards. There is no background updater.

For removal, turn off **Launch at login**, quit and move the app to Trash. If macOS shows a pending login request, remove it under System Settings → General → Login Items & Extensions. To remove stored appearance, positions and remote labels too, delete `~/Library/Application Support/AgentPet` and run `defaults delete app.agentpet.AgentPet`. Exported files remain wherever you saved them.

With a source checkout, quit first and run `scripts/uninstall.sh /Applications --purge`. This unregisters the login item and deletes the app and preferences. Omit `--purge` to keep preferences. No Rex or agent files are changed.

[Security](SECURITY.md) · [Contributing](CONTRIBUTING.md) · [Release notes](CHANGELOG.md) · [MIT license](LICENSE)
