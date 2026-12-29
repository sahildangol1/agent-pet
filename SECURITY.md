# Security and privacy

Report a vulnerability privately through the repository's Security tab once enabled. If private reporting is unavailable, request a private contact from the maintainer without disclosing the issue. Include affected versions and a minimal synthetic reproduction. Do not attach real events, transcripts, credentials or user configuration.

The app is a local desktop utility outside the Mac App Sandbox. It needs no screen recording, accessibility control, global input monitoring, root privileges or agent-side installation. It does not use AI, analytics or update services. Login registration is a user action using SMAppService.

Rex is a trusted executable with access to your terminals. The all-events pipe can transiently carry unrelated data such as clipboard events. AgentPet bounds lines and decodes only structural fields, status identity, state, kind and process/project metadata. Messages, titles, arguments and other free text are excluded from the model. No event logs, diagnostic history or verbose mode are provided. Connection diagnostics are short, fixed menu messages. OS-level crash reports are managed by macOS.

Remembered settings include optional host labels and pane IDs for manually customized layouts. They stay local. Appearance exports include any custom image in full, including image metadata. Use trusted images. Never treat an OSC report as proof of identity. A program in a pane can impersonate an agent. Inspect the terminal before responding to any request. Pet clicks request navigation only.

Terminal.app support reads the local process table: executable names, parent and foreground IDs, and the working directory of matched agents. It does not read arguments, environment or terminal contents. A click on a Terminal pet sends Apple Events to select that tab, which needs the macOS Automation permission. That permission technically allows broader control of Terminal. AgentPet runs one fixed script with a validated tty name.

Use trusted Rex installations and configured hosts. A remote host is opt-in and Rex manages its transport. Remove unused host labels. See README for full removal instructions.
