# Validation record for v0.1.0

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

Reconnect launched the installed Rex 1.0.1 CLI against deliberately absent local sockets. Children peaked at 38,436,864 bytes with 2.10% combined average CPU during that phase. The later nonzero child RSS entry in the CSV is the cumulative peak from reconnects. Adding the two separate high-water marks gives 52.8 MB, above the proposed 40 MB ceiling. They are not a simultaneous RSS sample. The 0.5% idle target and 10–40 MB whole-app target are **unverified**. No live CPU, energy, latency or long-duration memory claim is justified.

## Checks performed

- Eleven Swift Testing tests passed via `scripts/test.sh`, including a real Process and pipe driving a synthetic CLI, forced EOF, retry, fresh snapshot, settings round trip, sheet geometry, malicious inputs and multiple display bounds.
- `scripts/preview.sh` rendered offscreen nonactivating NSPanel views at two sizes. The panel screenshot in the README uses synthetic states. No desktop was captured.
- Both Mach-O slices report minimum OS 15.0. Strict ad hoc code signature verification, ZIP extraction and byte comparison, DMG checksum verification and SHA-256 validation passed.
- Installed Rex reports 1.0.1, API revision 31. Checked CLI usage for events, session selection, focus, process calls and host selection. The live socket returned `connect: operation not permitted`. `scripts/rex-smoke.sh` reached `bind: operation not permitted` on a temporary isolated server. Neither agent CLI was invoked. Actual status emission, snapshot shape and navigation remain unverified.
- The packaged launch exited 134 in `_RegisterApplication` during `NSApplication.shared`, before the delegate. A minimal standalone AppKit program enumerated zero displays and reproduced exit 134 when bundled. This sandbox cannot establish whether the app launches successfully on the desktop.

## Required before public distribution

1. Run the tests, preview and isolated Rex smoke script on an unrestricted Mac with Rex. The smoke script starts only a temporary server and writes synthetic OSC reports, with no AI agent. Confirm the parser sees both the record and removal.
2. Launch the installed bundle with existing Claude Code and Codex sessions. Confirm process-only fallback, new panes, blocked and cleared events, session moves and closure. Test Rex quit/relaunch only on a disposable server. Check remote labels and multiple clients. Verify that clicking focuses the intended pane without sending input.
3. Exercise drag between displays, size overrides, Space changes, full screen, display removal, Reduce Motion, hiding, wake, replacement, second launch, login, logout and reboot. Confirm the original app exits and the Rex clients stop on quit. Repeat on Intel and macOS 15.
4. Run `scripts/sample.sh 600` for idle, one, five and ten active agents, hidden and reconnecting, then a multi-hour soak. The script samples the app and descendants using ps once per second. The CPU column is the OS moving estimate and RSS may double-count shared pages. Check transient child peaks, energy, allocations and frame times in Instruments. Compare idle after warmup with the complete process tree included.
5. Test a notarized archive downloaded with quarantine on a clean Mac. Validate login registration and uninstall. Record actual results here before promoting the build.
