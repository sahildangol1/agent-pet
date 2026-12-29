# Architecture

## One-way monitoring

AgentPet is a Swift 6 accessory application. The local host key is the empty string. Each opt-in remote uses its Rex label. The stable key combines host, full session ID and full block ID. A pane has one companion, including when several OSC task paths are active. A command running in an agent's foreground can remain associated via the reported ancestors. Two independently running agents in different panes have distinct identities.

`Monitor` owns one long-lived **Rex CLI child per host**. The CLI is an additional native process and its memory counts. Short-lived Rex calls read startup snapshots and perform user-initiated navigation. There are no agent hooks, per-pet processes, direct socket clients or pipes into agent stdin. Quitting terminates the event clients. After a hard kill, an orphaned CLI may remain until its next pipe write or server shutdown. Rex sessions and agents remain independent.

The resolver checks the Rex Server app's current-version link in the user's Application Support directory and common Homebrew and local bin directories. It skips the Rex app bundle because its executable is the GUI, which would open extra windows. No interactive shell runs. Rex receives separate argument strings, a small environment allowlist, null stdin and `--autostart=false`. Only remote labels enable `-S`. A changed label or two aliases of the same server can change or duplicate identities.

## Discovery and reconciliation

1. Start `rex events --all --json`. The [event envelope](https://www.superlogical.com/rex/docs/reference/events) wraps terminal notifications inside a session event and a block event. A background reader splits bounded lines, skips unrelated events and hands typed changes to the main actor with backpressure. The CLI can deliver unrelated private payloads. No raw events go into diagnostics, state or files.
2. After a 350 ms subscription head start, run a fixed read-only [Rex Lua script](https://www.superlogical.com/rex/docs/reference/lua) with `rex do -e`. It uses [session.list and session.list_blocks](https://www.superlogical.com/rex/docs/reference/api), explicitly attaching to each session before listing its blocks, then the terminal's process and program_status methods. This requires a single extra CLI invocation for the host. No Lua runtime ships with AgentPet. No code is installed in Rex.
3. Apply changes immediately. Replace just that server's state with its snapshot, replay up to 2,048 buffered changes and preserve timestamps of unchanged activities. On overflow discard the partial synchronization and re-read. A session or block creation requests another coalesced snapshot. The CLI has no atomic snapshot/stream boundary here. A slow subscription can miss changes in that gap. Reconnect manually if an entry appears stale.
4. Child exit clears active work but preserves named results in a kept-open pane. Closing the block removes its pane. A destroyed session removes its panes. On stream EOF, discard the host's raw state, mark existing pets disconnected, expire them after 90 seconds and retry with a 1–60 second exponential delay. Discovery errors retry while the live stream runs. Client join/leave events concern Rex viewers and do not end agents. Wake restarts discovery. No saved activity is restored.

The parser recognizes exact claude, claude-code, codex, codex-cli, agy, antigravity, opencode and opencode.exe identities case-insensitively. It uses [OSC 7501](https://www.superlogical.com/rex/docs/build/program-status) state and blocked kind only. Children inherit the nearest named ancestor. Clearing a path removes its subtree. Input requests outrank errors, work, completion and idle. Equal priorities within a pane break ties by path. A report replaces its previous record. Repeats leave observation time unchanged. Done and error stay visible until Rex updates, acknowledges by removal or closes the pane. A click resolves the single connected macOS Rex app, then uses [session.select and focus](https://www.superlogical.com/rex/docs/reference/cli). Selecting the tab is a client action, so it needs Rex's Remote Control setting. Focus alone does not change the visible tab. When Rex refuses, the alert shows its message. A click never sends an acknowledgment keystroke. Rex decides the acknowledgment policy.

The code caps a line at 64 KiB, a snapshot at 2 MiB, a pane at 256 records and the whole fleet at 2,048 terminals. Larger inputs may be dropped. The integration targets the public CLI. Rex 1.0.1 requires session.attach for a CLI without an inherited pane. The isolated smoke test runs without REX_BLOCK to cover this launch path. Another terminal adapter should supply `Change` values and implement its own user-initiated focus action.

## Other terminals

`Terminals` scans the process table every two seconds with no child process. A pet is a foreground process whose executable name is a known agent and whose nearest recognized ancestor is a running Mac app, so new terminals need no code. App helpers nested in another bundle are skipped. An agent started by another agent stays with the outer pet. Anything below a process named `rex` is left to Rex, so it is not counted twice. The key is the fixed host `This Mac`, which no Rex label can match, plus the app name and the tty. Activity is always unknown.

Three cases need names. tmux, screen and zellij servers are detached from the terminal, so an agent below one belongs to the multiplexer. iTerm2 keeps shells in `iTermServer`, which outlives the app. Claude Code's native installer names its executable after the version, so a numeric name is checked against the executable path.

A click looks the tty up again. For a multiplexer it continues with the tab running its only attached client, and refuses when there are several. Apple Terminal, iTerm2 and Ghostty 1.4+ then run a fixed AppleScript that finds the tab by tty. Every other app is only brought forward, as is one whose script finds nothing. With several copies of an app running, macOS chooses which comes forward. Notarized builds need `AgentPet.entitlements` for the scripts. An agent whose executable is plain `node` is missed.

## Rendering

AppKit creates borderless nonactivating panels on all Spaces, with a nearest-filtered sprite layer and an optional speech bubble above the sprite. Its shape and caption update on layout or state changes. One timer drives every panel at 10 Hz, dropping to 1.25 Hz for exclusively idle, unknown and disconnected states. Hidden, paused and Reduce Motion states stop the timer. The app reuses cropped CGImages across panes. Core Animation implicit actions are disabled during updates. Positions are clamped to the display with greatest overlap. Inactive positions are pruned above 256 saved entries.

## Sprite sheets

Run `swift Art/Draw.swift` to regenerate the original art. Run `scripts/preview.sh` to render real NSPanel content views offscreen at 2× and check resize and key-window behavior.

Import a single transparent PNG or WebP up to 4,000,000 bytes. The native layout has eight columns and 18 rows of square cells, 8–128 pixels per side. Each row has eight frames, beginning at the top left. Order is idle, starting, thinking, planning, working, reading, editing, executing, testing, compacting, question, permission, authentication, completed, failed, disconnected, unknown and general blocked. The four bundled sheets are 512 × 1152.

The importer also accepts [Codex-style sheets](https://codexpets.org/guides/codex-pet-spritesheet-format) at 1536 × 1872 and 1536 × 2288. It uses the first nine rows with 192 × 208 cells and skips unused trailing cells. Pointer poses, manifest timing and ZIP packs are not supported. Use just the image. No third-party sheets ship here.
