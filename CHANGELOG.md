# AgentPet v0.2.1

- Downloads are about a third smaller: 0.6 MB instead of 0.9 MB. The art is pixel for pixel the same, stored with a palette.
- Removes a repeated process lookup when a pet is clicked.

Includes everything in v0.2.0. The package is ad hoc signed and not notarized.

# AgentPet v0.2.0

- Shows live status in every terminal, not only Rex. Claude Code reports working, idle, approval needed and input needed. Codex, Antigravity and OpenCode show working or idle.
- Clicking a pet opens the exact Warp pane, and the exact kitty window when kitty's remote control is on.
- Uses about 30% less memory: 12 MB instead of 17 MB with four pets on Apple Silicon.
- Stops drawing while the display sleeps, and finished pets animate at the resting rate.

The package is ad hoc signed and not notarized. Outside Rex, a Codex, Antigravity or OpenCode approval request shows as Idle. Alacritty has no way to select a window, so a click only brings it forward.

# AgentPet v0.1.0

Local development candidate for macOS 15 and later.

- Adds Maple, Orbit, Sprig and Onyx, four original companions with 18 animation rows each.
- Tracks Rex terminal status reports, nested tasks and process identities with one event client per monitored server.
- Finds Claude Code, Codex, Antigravity and OpenCode in any Mac terminal app, tmux, screen and zellij without Rex. These pets show No status.
- Selects the exact tab on click in Apple Terminal, iTerm2 and Ghostty 1.4+, and brings other apps forward.
- Finds Claude Code installed with its native installer, whose process is named after its version.
- Installs or updates with one command, using a published release when there is one.
- Shows the agent name and activity in pixel speech bubbles above individual and grouped pets, menu controls, login opt-in, drag, resize, Reduce Motion and portable appearance settings.
- Ships the MIT license with a universal application, ZIP, DMG and SHA-256 checksums.

The development build is ad hoc signed and has no notarization. Desktop discovery was tested with Claude Code, Codex, Antigravity (`agy`) and OpenCode on Apple Silicon. Navigation, login, Intel and multi-display behavior need validation. Granular poses depend on reliable metadata. Current OSC reports primarily describe general work and requests for input.
