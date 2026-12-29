import Foundation

package enum Rex {
  // Look up the tab on click because Rex can move a pane between tabs.
  package static let destinationScript = #"""
    local apps = assert(rex.call("client.list", {kinds={"app"}}))
    local result = assert(rex.call("target.resolve", {
      kinds={"block"}, queries={rex.args.pane}, scope={session=rex.args.session}
    })).results[1]
    if result.status ~= "resolved" then return {} end
    local t = result.target
    return {clients=apps.clients, session_id=t.session_id, window_id=t.window_id, block_id=t.block_id}
    """#

  package static func destination(_ data: Data, for pane: Pane) -> (client: String, window: String)?
  {
    struct Destination: Decodable {
      struct Client: Decodable {
        struct Info: Decodable { let kind, platform: String? }
        let client_id, connection_state: String?
        let info: Info?
      }
      let clients: [Client]
      let session_id, window_id, block_id: String
    }
    guard let list = try? JSONDecoder().decode(Destination.self, from: data),
      list.session_id == pane.session, list.block_id == pane.block,
      valid(list.window_id, "window")
    else { return nil }
    let apps = list.clients.filter {
      $0.info?.kind == "app" && $0.info?.platform == "macos" && $0.connection_state == "connected"
    }
    guard apps.count == 1, let id = apps.first?.client_id, valid(id, "client") else { return nil }
    return (id, list.window_id)
  }

  static func valid(_ value: String, _ type: String) -> Bool {
    let suffix = value.dropFirst(type.count + 1)
    return value.hasPrefix(type + ":") && (1...80).contains(suffix.utf8.count)
      && suffix.utf8.allSatisfy { alphanumeric($0) || $0 == 45 || $0 == 95 }
  }

  static func alphanumeric(_ byte: UInt8) -> Bool {
    (48...57).contains(byte) || (65...90).contains(byte) || (97...122).contains(byte)
  }

  package static func validHost(_ host: String) -> Bool {
    guard let first = host.utf8.first, alphanumeric(first), host.utf8.count <= 64 else {
      return false
    }
    return host.utf8.allSatisfy { alphanumeric($0) || [45, 46, 95].contains($0) }
  }

  static func validPath(_ id: String) -> Bool {
    if id.isEmpty { return true }
    guard id.utf8.count <= 128 else { return false }
    let parts = id.split(separator: "/", omittingEmptySubsequences: false)
    return parts.count <= 8
      && parts.allSatisfy {
        (1...32).contains($0.utf8.count)
          && $0.utf8.allSatisfy { alphanumeric($0) || [43, 45, 46, 95].contains($0) }
      }
  }

  static func project(_ path: String?) -> String? {
    guard let path, path.utf8.count <= 4096 else { return nil }
    let leaf =
      path.hasPrefix("file:")
      ? URL(string: path)?.lastPathComponent : path.split(separator: "/").last.map(String.init)
    guard let leaf, (1...72).contains(leaf.utf8.count),
      leaf.unicodeScalars.allSatisfy({
        CharacterSet.alphanumerics.union(.init(charactersIn: " ._-+")).contains($0)
      })
    else { return nil }
    return leaf
  }

  private struct Status: Decodable {
    let id, app, effective_app, kind: String?
    let state: String
    func change(_ pane: Pane, key: String?) -> Change? {
      let path = key ?? id ?? ""
      guard validPath(path) else { return nil }
      if state == "clear" { return .remove(pane, [path]) }
      let name = app ?? effective_app
      guard let activity = Activity(state: state, kind: kind) else { return nil }
      return .report(
        pane, path,
        Record(app: name.map { Species(program: $0) == nil ? "other" : $0 }, activity: activity))
    }
  }

  private struct ProcessInfo: Decodable { let name, cwd: String? }
  private struct Payload: Decodable {
    let block_id, creator_name, name: String?
    let payload: Details?
  }
  private struct Outer: Decodable {
    struct Body: Decodable {
      let session_id: String?
      let event: Envelope?
    }
    let type: String
    let payload: Body
  }
  private struct Details: Decodable {
    let record: Status?
    let id, pwd: String?
    let ids: [String]?
    let foreground: ProcessInfo?
    let ancestors: [ProcessInfo]?
    func process(_ p: Pane) -> Change {
      let species =
        Species(program: foreground?.name)
        ?? ancestors?.lazy.compactMap { Species(program: $0.name) }.first
      return .process(p, species, project(foreground?.cwd))
    }
  }
  private struct Envelope: Decodable {
    let type: String
    let payload: Payload
  }

  package static func parse(_ data: Data, host: String) -> Change? {
    guard data.count <= 65536, let outer = try? JSONDecoder().decode(Outer.self, from: data) else {
      return nil
    }
    if outer.type == "session_created" { return .refresh }
    guard let session = outer.payload.session_id, valid(session, "session") else { return nil }
    if outer.type == "session_destroyed" { return .destroy(host, session) }
    guard outer.type == "session_event", let event = outer.payload.event,
      let block = event.payload.block_id, valid(block, "block")
    else { return nil }
    let p = Pane(host: host, session: session, block: block)
    if event.type == "block_closed" { return .close(p) }
    if event.type == "block_created" { return .refresh }
    guard event.type == "block_event", event.payload.creator_name == "com.superlogical.terminal"
    else { return nil }
    let body = event.payload.payload
    switch event.payload.name {
    case "child_exited": return .exited(p)
    case "process_changed": return body?.process(p)
    case "pwd_changed": return project(body?.pwd).map { .project(p, $0) }
    case "program_status_changed": return body?.record?.change(p, key: body?.id)
    case "program_status_removed":
      guard let ids = body?.ids, !ids.isEmpty, ids.count <= 256, ids.allSatisfy(validPath) else {
        return nil
      }
      return .remove(p, ids)
    default: return nil
    }
  }

  // A single read-only script in Rex's own CLI keeps startup independent of the number of processes.
  package static let snapshotScript = #"""
    local terminal = "com.superlogical.terminal"
    local out = {}
    local sessions = assert(rex.call("session.list"))
    for _,s in pairs(sessions.sessions or sessions) do
      local sid = s.session_id
      -- Finder and login items have no REX_BLOCK to implicitly attach a session.
      assert(rex.call("session.attach", {session_id=sid}))
      local blocks = assert(rex.call("session.list_blocks", {session_id=sid}))
      if blocks then
        for _,b in pairs(blocks.blocks or blocks) do
          if not b.creator_name or b.creator_name == terminal then
            local args = {session_id=sid, block_id=b.block_id}
            local proc = rex.block.call(terminal,"process",args) or {}
            local status = rex.block.call(terminal,"program_status",args) or {}
            local fg = proc.foreground or {}
            local row = {session=sid,block=b.block_id}
            if fg.name or fg.cwd then row.foreground={name=fg.name,cwd=fg.cwd} end
            for _,parent in pairs(proc.ancestors or {}) do
              if parent.name then
                row.ancestors = row.ancestors or {}
                table.insert(row.ancestors,{name=parent.name})
              end
            end
            for k,r in pairs(status.records or {}) do
              row.records = row.records or {}
              table.insert(row.records,{id=r.id or (type(k)=="string" and k or ""),state=r.state,
                app=r.app,effective_app=r.effective_app,kind=r.kind})
            end
            table.insert(out,row)
          end
        end
      end
    end
    return {count=#out,rows=out}
    """#

  package static func snapshot(_ data: Data, host: String) -> [Change]? {
    struct Header: Decodable { let count: Int }
    struct Row: Decodable {
      let session, block: String
      let foreground: ProcessInfo?
      let ancestors: [ProcessInfo]?
      let records: [Status]?
    }
    struct Result: Decodable { let rows: [Row] }
    let decoder = JSONDecoder()
    guard data.count <= 2_097_152, let header = try? decoder.decode(Header.self, from: data) else {
      return nil
    }
    if header.count == 0 { return [] }
    guard let result = try? decoder.decode(Result.self, from: data),
      result.rows.count == header.count
    else { return nil }
    var changes = [Change]()
    for row in result.rows where valid(row.session, "session") && valid(row.block, "block") {
      let p = Pane(host: host, session: row.session, block: row.block)
      let species =
        Species(program: row.foreground?.name)
        ?? row.ancestors?.lazy.compactMap { Species(program: $0.name) }.first
      changes.append(.process(p, species, project(row.foreground?.cwd)))
      for record in row.records ?? [] {
        if let change = record.change(p, key: nil) { changes.append(change) }
      }
    }
    return changes
  }
}

package struct EventLines {
  private var line = Data()
  private var dropping = false
  package init() {}
  package mutating func parse(_ data: Data, host: String) -> [Change] {
    var changes = [Change]()
    var start = data.startIndex
    while start < data.endIndex {
      let end = data[start...].firstIndex(of: 10) ?? data.endIndex
      if line.count + end - start > 65536 { dropping = true }
      if !dropping { line.append(data[start..<end]) }
      if end < data.endIndex {
        if !dropping, let change = Rex.parse(line, host: host) { changes.append(change) }
        line.removeAll(keepingCapacity: true)
        dropping = false
      }
      start = end + 1
    }
    return changes
  }
}

package struct Backoff {
  private var delay = 1
  package init() {}
  package mutating func next() -> Int {
    defer { delay = min(60, delay * 2) }
    return delay
  }
}
