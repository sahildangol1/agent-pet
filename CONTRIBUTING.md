# Contributing

Start with [the architecture](docs/Architecture.md). Use a Mac with Swift 6, macOS SDK 15 or newer and Swift Testing. Run `scripts/test.sh`, `scripts/preview.sh` and `scripts/package.sh`. Format Swift changes with `swift format -i -r Sources Tests Tools Art`.

Keep patches focused. For event changes add synthetic regression cases including a malformed input and a disconnect. For rendering changes compare panel captures at several sizes and run the benchmark. Include macOS, CPU and Rex versions with results. Redact projects, hostnames and session IDs. Never include raw terminal events, prompts or signing material.

Document new assets and their redistribution rights in [the art license](Art/LICENSE.md). The proposed source license is awaiting owner approval.
