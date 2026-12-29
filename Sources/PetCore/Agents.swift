import Foundation

package enum Species: String, Codable, CaseIterable, Sendable {
  case claude = "Claude Code"
  case codex = "Codex"
  case antigravity = "Antigravity"
  case opencode = "OpenCode"

  package var displayName: String { self == .claude ? "Claude" : rawValue }

  init?(program: String?) {
    switch program?.lowercased() {
    case "claude", "claude-code": self = .claude
    case "codex", "codex-cli": self = .codex
    case "agy", "antigravity": self = .antigravity
    // The npm package names its Mac binary opencode.exe.
    case "opencode", "opencode.exe": self = .opencode
    default: return nil
    }
  }
}

package enum Activity: String, CaseIterable, Sendable {
  // Atlas row order is part of the file format.
  case idle, starting, thinking, planning, working, reading, editing, executing, testing
  case compacting, question, permission, auth, completed, failed, disconnected, unknown, blocked

  init?(state: String, kind: String?) {
    switch state {
    case "idle": self = .idle
    case "working": self = .working
    case "done": self = .completed
    case "error": self = .failed
    case "blocked":
      switch kind {
      case "permission": self = .permission
      case "auth": self = .auth
      case "question": self = .question
      default: self = .blocked
      }
    default: return nil
    }
  }

  package var label: String {
    switch self {
    case .permission: "Approval needed"
    case .auth: "Sign in"
    case .question: "Question"
    case .blocked: "Input needed"
    case .unknown: "No status"
    default: rawValue.capitalized
    }
  }

  package var priority: Int {
    switch self {
    case .permission, .auth, .question, .blocked: 5
    case .failed: 4
    case .completed: 2
    case .idle, .unknown, .disconnected: 1
    default: 3
    }
  }
}

package struct Pane: Hashable, Sendable {
  package let host, session, block: String
  package init(host: String, session: String, block: String) {
    self.host = host
    self.session = session
    self.block = block
  }
  package var key: String { [host, session, block].joined(separator: "/") }
  package var source: String {
    host == Terminals.host ? session : host.isEmpty ? "Local" : host
  }
}

package struct Agent: Equatable, Sendable {
  package let pane: Pane
  package let species: Species
  package let activity: Activity
  package let project: String?
  package let since: Date

  package init(
    _ pane: Pane, _ species: Species, _ activity: Activity, _ project: String? = nil,
    since: Date = .now
  ) {
    self.pane = pane
    self.species = species
    self.activity = activity
    self.project = project
    self.since = since
  }
}

package struct Record: Equatable, Sendable {
  let app: String?
  let activity: Activity
}

package enum Change: Sendable {
  case report(Pane, String, Record)
  case remove(Pane, [String])
  case process(Pane, Species?, String?)
  case project(Pane, String)
  case exited(Pane)
  case close(Pane)
  case destroy(String, String)
  case refresh
}

private struct Terminal {
  var process: Species?
  var project: String?
  var records: [String: Record] = [:]

  var leader: (Species, Activity)? {
    var best: (Species, Activity, String)?
    for (id, record) in records {
      var path = id
      while !path.isEmpty && records[path]?.app == nil {
        path = path.lastIndex(of: "/").map { String(path[..<$0]) } ?? ""
      }
      let app = records[path]?.app
      guard let species = app == nil ? process : Species(program: app) else { continue }
      let activity = record.activity
      if let (_, current, key) = best,
        (current.priority, key) >= (activity.priority, id)
      {
        continue
      }
      best = (species, activity, id)
    }
    if let best { return (best.0, best.1) }
    return process.map { ($0, .unknown) }
  }
}

package struct Fleet {
  private var terminals: [Pane: Terminal] = [:]
  package private(set) var agents: [Pane: Agent] = [:]
  package init() {}

  package mutating func expire(_ host: String) {
    agents = agents.filter { $0.key.host != host || $0.value.activity != .disconnected }
  }

  package mutating func clear(_ host: String) {
    terminals = terminals.filter { $0.key.host != host }
    agents = agents.filter { $0.key.host != host }
  }

  package mutating func disconnect(_ host: String, now: Date = .now) {
    terminals = terminals.filter { $0.key.host != host }
    for (key, a) in agents where key.host == host && a.activity != .disconnected {
      agents[key] = Agent(key, a.species, .disconnected, a.project, since: now)
    }
  }

  package mutating func synchronize(
    host: String, snapshot: [Change], pending: [Change], now: Date = .now
  ) {
    let before = agents
    clear(host)
    for change in snapshot + pending { apply(change, now: now) }
    for (key, a) in agents where key.host == host {
      if let old = before[key], old.species == a.species && old.activity == a.activity {
        agents[key] = Agent(key, a.species, a.activity, a.project, since: old.since)
      }
    }
  }

  package mutating func apply(_ change: Change, now: Date = .now) {
    let key: Pane
    switch change {
    case .refresh: return
    case .destroy(let host, let session):
      terminals = terminals.filter { $0.key.host != host || $0.key.session != session }
      agents = agents.filter { $0.key.host != host || $0.key.session != session }
      return
    case .close(let pane):
      terminals[pane] = nil
      agents[pane] = nil
      return
    case .report(let p, _, _), .remove(let p, _), .process(let p, _, _), .project(let p, _),
      .exited(let p):
      key = p
    }
    guard terminals[key] != nil || terminals.count < 2048 else { return }
    var terminal = terminals[key] ?? Terminal()
    switch change {
    case .exited:
      // OSC 7501 results survive child exit in panes kept open by Rex.
      terminal.process = nil
      terminal.records = terminal.records.filter {
        $0.value.activity == .completed || $0.value.activity == .failed
      }
    case .process(_, let species, let project):
      // Rex can keep OSC 7501 records after an agent exits back to an interactive shell.
      if terminal.process != nil && species == nil { terminal.records.removeAll() }
      terminal.process = species
      terminal.project = project ?? terminal.project
    case .project(_, let project): terminal.project = project
    case .report(_, let id, let record):
      if terminal.records.count < 256 || terminal.records[id] != nil {
        terminal.records[id] = record
      }
    case .remove(_, let ids):
      for id in ids {
        terminal.records = terminal.records.filter {
          !id.isEmpty && $0.key != id && !$0.key.hasPrefix(id + "/")
        }
      }
    default: return
    }
    terminals[key] =
      terminal.process == nil && terminal.records.isEmpty && terminal.project == nil
      ? nil : terminal
    if let (species, activity) = terminal.leader {
      let old = agents[key]
      let same = old?.species == species && old?.activity == activity
      agents[key] = Agent(
        key, species, activity, terminal.project, since: same ? old?.since ?? now : now)
    } else {
      agents[key] = nil
    }
  }
}
