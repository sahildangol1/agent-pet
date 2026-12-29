import Foundation

@main enum Smoke {
  static func main() throws {
    if CommandLine.arguments.count == 1 {
      print(Rex.snapshotScript)
      return
    }
    let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
    let stream = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
    var lines = EventLines()
    var fleet = Fleet()
    guard let snapshot = Rex.snapshot(data, host: "") else { fatalError("Unrecognized snapshot") }
    fleet.synchronize(host: "", snapshot: snapshot, pending: [])
    precondition(
      fleet.agents.values.contains { $0.activity == .permission && $0.species == .codex })
    var reported = false
    var removed = false
    for event in lines.parse(stream, host: "") {
      switch event {
      case .report(_, _, let record): reported = reported || record.activity == .permission
      case .remove: removed = true
      default: break
      }
    }
    precondition(reported && removed, "Missing OSC report or removal")
    print("Rex snapshot, program_status_changed and program_status_removed verified")
  }
}
