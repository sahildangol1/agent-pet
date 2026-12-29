import Foundation
import Testing

@testable import AgentPet

// A disposable folder holding a stand-in Rex CLI.
func fakeRex(_ script: String) throws -> URL {
  let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
  let cli = folder.appending(path: "rex")
  try script.write(to: cli, atomically: true, encoding: .utf8)
  try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: cli.path)
  return folder
}

@Test @MainActor
func streamRestart() async throws {
  let script = #"""
    #!/bin/sh
    cd "$(dirname "$0")" || exit 2
    case "$4" in
      events)
        [ "$5 $6" = "--all --json" ] || exit 1
        if [ ! -f started ]; then
          touch started
          head -n 3 events.jsonl
          while [ ! -f received ]; do sleep .05; done
          exit 0
        fi
        exec sleep 10 ;;
      do) cat startup.json ;;
      *) exit 1 ;;
    esac
    """#
  let temp = try fakeRex(script)
  defer { try? FileManager.default.removeItem(at: temp) }
  for file in ["events.jsonl", "startup.json"] {
    try fixture(file).write(to: temp.appending(path: file))
  }
  let monitor = Monitor(executable: temp.appending(path: "rex"), scanTerminals: false)
  var permission = false
  var disconnected = false
  var recovered = false
  monitor.changed = { [weak monitor] in
    guard let agent = monitor?.agents.first(where: { $0.pane == local }) else { return }
    if agent.activity == .permission { permission = true }
    if agent.activity == .disconnected { disconnected = true }
    if disconnected && agent.activity == .idle { recovered = true }
  }
  monitor.start([])
  defer { monitor.stop() }
  // Verify the first small event batch is visible before EOF, with the pipe still open.
  for _ in 0..<60 where !permission || monitor.statuses[""] != "Connected" {
    try await Task.sleep(for: .milliseconds(50))
  }
  #expect(monitor.agents.first(where: { $0.pane == local })?.activity == .permission)
  try Data().write(to: temp.appending(path: "received"))
  for _ in 0..<100 where !recovered { try await Task.sleep(for: .milliseconds(50)) }
  #expect(permission)
  #expect(disconnected)
  #expect(recovered)
  #expect(monitor.agents.count == 3)
  monitor.stop()
  #expect(monitor.agents.isEmpty)
}

@Test func clickSelectsOnlyTheTargetSessionAndPane() throws {
  let script = #"""
    #!/bin/sh
    cd "$(dirname "$0")" || exit 1
    shift 3
    if [ "$1" = do ]; then
      echo "$4 $5" >> calls
      echo '{"session_id":"session:aa","block_id":"block:11","window_id":"window:77","clients":[{"client_id":"client:mac","connection_state":"connected","info":{"kind":"app","platform":"macos"}}]}'
    else
      echo "$*" >> calls
    fi
    """#
  let dir = try fakeRex(script)
  defer { try? FileManager.default.removeItem(at: dir) }
  #expect(CLI(executable: dir.appending(path: "rex")).select(local) == nil)
  let calls = try String(contentsOf: dir.appending(path: "calls"), encoding: .utf8)
  #expect(
    calls
      == "pane=block:11 session=session:aa\n-C client:mac do session.select session_id=session:aa window_id=window:77\nfocus -s session:aa -w window:77 block:11\n"
  )
}

// Covers the missing CLI on machines without Rex, such as CI.
@Test func missingCLIDoesNotRaise() {
  #expect(CLI(executable: nil).process("", []).executableURL == CLI.locate())
}

@Test func clickSurfacesRexError() throws {
  let script = #"""
    #!/bin/sh
    shift 3
    if [ "$1" = do ]; then
      echo '{"session_id":"session:aa","block_id":"block:11","window_id":"window:77","clients":[{"client_id":"client:mac","connection_state":"connected","info":{"kind":"app","platform":"macos"}}]}'
    else
      echo "Error: Remote Control is disabled" >&2
      exit 1
    fi
    """#
  let dir = try fakeRex(script)
  defer { try? FileManager.default.removeItem(at: dir) }
  #expect(
    CLI(executable: dir.appending(path: "rex")).select(local) == "Error: Remote Control is disabled"
  )
}
