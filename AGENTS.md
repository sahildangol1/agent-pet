# AgentPet development

- Use ponytail at full level for coding when available. Keep changes small and native. Apply senior-notes only for a new finding. Suggest /compact at a natural break above 60% context usage.
- Target macOS 15 and Swift 6. Keep the shipped binary free from scripting runtimes and third-party packages.
- Keep Rex read-only except explicit clicks to navigate. Do not read agent logs, capture terminals, change agent configurations, send prompts or restart existing Rex servers.
- Keep event fixtures synthetic. Do not log raw events. Preserve bounded buffers, one stream per server and the shared animation timer.
- Run scripts/test.sh and scripts/package.sh. Use scripts/preview.sh after rendering changes and scripts/rex-smoke.sh for the throwaway Rex integration test. Record verification limits.
- Regenerate art with swift Art/Draw.swift. Preserve the Activity row order and fixture coverage.
- Never publish, push, notarize, alter login registration or enable remote hosts without approval. Report changes and failed checks concisely.
