# Validation record

## v0.2.1

All tests, the preview and the isolated Rex check passed. Every sheet decoded to the same pixels as before. One scan of about 640 processes took 0.23 ms of CPU, every two seconds.

## v0.2.0

Apple M1, 2026-12-30. The measurements further down are from v0.1.0 and were not repeated unless listed here.

- Ghostty 1.4.0, kitty 0.51.1, Alacritty 0.17.0 and Warp 0.2026.12.16 ran side by side, each with a synthetic process named `codex`. All four were found, changed to Working when it began printing and returned to Idle within about four seconds of it stopping.
- Real Codex, OpenCode and Antigravity left at their first screen in an empty home wrote nothing to the tty while idle, and an echoed key was not mistaken for work. No prompt was sent, so their Working state is inferred, not observed.
- The kitty focus command moved between two tabs. Warp received its session link, but that the right pane came forward was not confirmed. Ghostty's click script was not run, because it needs the user's Automation consent.
- Claude Code's `busy` and `idle` values were seen on live sessions. `waiting` follows its documentation and is covered by tests only.
- The desktop check passed without its CPU sampling: 1, 5, 10 and 0 panels, app restart and Rex server restart. An app without a Dock icon that opened later was found within five seconds.
- `footprint` reported 12 MB with four working pets, against 17 MB for v0.1.0. The Rex client is a separate process and is not included.

## v0.1.0

Apple M1, 8 GB, macOS 26.6.1 (25G76), Apple Swift 6.3.3, SDK 26.5, native arm64. Development session on 2026-12-29. Timing varies with other work on the machine.

## Measurements

`scripts/benchmark.sh` builds an optimized, instrumented Swift harness and uses both bundled atlases, the frame scheduler, CALayer assignment and Core Graphics draws into a 128 × 128 offscreen bitmap. It sleeps between frames. CPU is user plus system time divided by elapsed time, as a percentage of one core. Peaks are Darwin getrusage high-water marks in bytes. [Raw measurements](benchmark.csv)

| Workload | Seconds | Ticks | Harness CPU | Child CPU |
| --- | ---: | ---: | ---: | ---: |
| Idle | 12.00 | 15 | 0.4752% | 0 |
| One working | 12.00 | 116 | 0.4978% | 0 |
| Five working | 12.00 | 116 | 1.1932% | 0 |
| Ten working | 12.00 | 115 | 1.3371% | 0 |
| Hidden | 12.00 | 0 | 0.0030% | 0 |
| Failed reconnects | 16.08 | 0 | 0.0933% | 2.0074% |
| Ten working, longer run | 180.01 | 1,720 | 1.0578% | 0 |

Harness peak RSS was 14,385,152 bytes through all phases. The active cadence averaged 9.55–9.67 ticks/sec. No change in that peak was observed in the three-minute run. This is too short to establish leak freedom. The benchmark ran before a minor ear-animation adjustment and Codex sheet mapping correction. It does not measure AppKit window compositing, actual visibility notifications or a connected Rex stream.

Reconnect launched the installed Rex 1.0.1 CLI against deliberately absent local sockets. Children peaked at 38,436,864 bytes with 2.10% combined average CPU during that phase. The later nonzero child RSS entry in the CSV is the cumulative peak from reconnects. Adding the two separate high-water marks gives 52.8 MB, above the proposed 40 MB ceiling. They are not a simultaneous RSS sample. See the separate desktop measurements below for combined process usage.

## Desktop measurements

The packaged universal app ran natively on one display. The desktop check used a temporary home, an isolated Rex 1.0.1 server and real OSC 7501 sequences from disposable shell processes representing Claude Code and Codex before Antigravity was added. The regular Rex server continued running. No AI prompts were submitted.

Run `scripts/package.sh` and quit any existing AgentPet before running `scripts/desktop-smoke.sh`. It briefly shows up to ten panels and counts them using window metadata. It measures the packaged app plus its Rex CLI child once per second with `scripts/sample.sh`. Each table row averages 12 samples of macOS ps CPU estimates and summed RSS. The existing server and synthetic workloads are excluded. Transient snapshot clients can fall between samples. RSS can include shared pages more than once. [Raw desktop measurements](desktop.csv)

| Scenario | Mean CPU | Mean RSS (MiB) | Peak RSS (MiB) |
| --- | ---: | ---: | ---: |
| Resting, no agents | 0.00% | 80.18 | 82.12 |
| One working | 0.20% | 73.09 | 75.36 |
| Five working | 3.66% | 73.38 | 73.59 |
| Ten working | 4.65% | 65.96 | 66.61 |
| Hidden, two working | 0.01% | 80.28 | 80.28 |

The combined process tree exceeded the 40 MB memory goal in every desktop scenario. The short idle sample met the 0.5% CPU target at ps resolution. A displayed zero reflects rounding. Active CPU varied substantially, reaching 14.4% in one sample with five pets. RSS dropped as the run progressed so differences between rows cannot establish memory cost per pet. Longer steady-state and energy measurements remain outstanding.

A separate 15-second sample after launching the packaged app against the real local Rex server averaged 1.63% CPU and 86.02 MiB summed RSS across AgentPet and its single CLI child. This measurement preceded the addition of Antigravity and two-line labels. The two live agents were Codex and Claude Code. The sample includes launch settling time.

## Verified behavior

- All 20 Swift tests passed, including a pipe that stays open until the first small batch has reached the state manager. A macOS Foundation pipe read previously delayed events until buffer fill or EOF. The streaming path now uses a single POSIX read per chunk.
- The live local Rex server exposed a working Codex session and an idle Claude Code session. The release app displayed two distinct panels on the desktop. Opening the bundle a second time retained a single instance. Running the snapshot without inherited Rex environment variables reproduced a 409 conflict before the fix. Explicit session attachment restored discovery.
- The isolated Rex smoke check verified a real permission report, startup snapshot and removal. The desktop run verified five and ten individual windows, recovery of all ten on app restart, replacement by two after the disposable server restarted, no visible panels when hidden and CLI cleanup after quitting.
- `scripts/preview.sh` exercised speech bubble bounds for all six sizes plus individual and compact counts. The preview also exercises a mouse click on each pet. A separate CLI test verifies the resulting client, session and pane arguments with a test double. The screenshot is an offscreen rendering of the actual AppKit views with synthetic states.
- Apple Silicon and Intel slices target macOS 15. The ZIP and DMG include the MIT notice. Packaging checks the app signature inside a mounted, read-only image because a valid image checksum alone missed Finder metadata that broke strict signature verification.

- Support for other terminals was checked on Apple Silicon. Synthetic `opencode` and version-named `claude` executables inside real detached `screen` sessions were identified, while two live Claude Code sessions in Rex were not counted twice. The generated click scripts compiled against the scripting dictionaries of Apple Terminal, the current iTerm2 release and Ghostty 1.4.0. None was run. Discovery through iTerm2, Ghostty, Warp, kitty, WezTerm, Alacritty, editors, tmux and zellij is covered by synthetic process tables only.
- OpenCode 2.4.1 in a disposable Rex server and home was identified and reported idle through OSC 7501. No prompt was sent, so its other states are unverified.
- The piped installer was checked against a local stand-in release server, including a tampered archive, which it refused. Quitting and opening the app were stubbed.
- An earlier build's Terminal.app discovery was checked on Apple Silicon with the packaged app, a disposable home and synthetic executables named `claude` and `codex`. Two tabs produced two panels, which left after the processes exited. A scan took 0.1 ms without agents and 2 ms with two. Selecting a tab by click was only compiled, not run, because it needs the user's Automation consent. Real agents in Terminal, Intel and a Developer ID build remain untested.

## Required before public distribution

1. Rerun tests, preview, isolated Rex smoke and desktop checks on each release platform. The smoke script starts only a temporary server and writes synthetic OSC reports, with no AI agent. Confirm the parser sees both the record and removal.
2. Exercise more live Claude Code, Codex and Antigravity states. Confirm process-only fallback, new panes, blocked and cleared events, session moves and closure. Test Rex quit/relaunch only on a disposable server. Check remote labels and multiple clients. Verify that clicking focuses the intended pane without sending input.
3. Exercise drag between displays, size overrides, Space changes, full screen, display removal, Reduce Motion, hiding, wake, replacement, second launch, login, logout and reboot. Confirm the original app exits and the Rex clients stop on quit. Repeat on Intel and macOS 15.
4. Run `scripts/sample.sh 600` for idle, one, five and ten active agents, hidden and reconnecting, then a multi-hour soak. The script samples the app and descendants using ps once per second. The CPU column is the OS moving estimate and RSS may double-count shared pages. Check transient child peaks, energy, allocations and frame times in Instruments. Compare idle after warmup with the complete process tree included.
5. Test a notarized archive downloaded with quarantine on a clean Mac. Validate login registration and uninstall. Record actual results here before promoting the build.
