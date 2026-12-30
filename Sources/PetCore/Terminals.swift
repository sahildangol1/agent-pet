import Darwin
import Foundation

// Terminals other than Rex publish no agent status. The process table supplies identity and project,
// and Claude Code's session state or the tty's timestamps supply activity.
package enum Terminals {
  // The space keeps this distinct from every valid Rex host label.
  package static let host = "This Mac"

  package struct App: Sendable {
    let bundle, name: String
    package init(bundle: String, name: String) {
      self.bundle = bundle
      self.name = name
    }
  }

  package struct Target: Equatable, Sendable {
    package let app: pid_t
    let bundle, tty: String
    // The process on that tty whose environment names its kitty or Warp window.
    var process: pid_t = 0
  }

  struct Row {
    let pid, parent: pid_t
    let foreground: Bool
    let tty: dev_t
    let name: String
  }

  private static let multiplexers: Set = ["tmux", "screen", "zellij"]
  private static let iTerm = "com.googlecode.iterm2"

  // The nearest app or multiplexer above a process.
  private static func owner(_ row: Row, _ table: [pid_t: Row], _ apps: [pid_t: App]) -> (
    pid: pid_t, name: String
  )? {
    var parent = row.parent
    for _ in 0..<64 {
      if let app = apps[parent] { return (parent, app.name) }
      // Rex reports its own panes. An agent started by another agent belongs to the outer one's pet.
      guard let next = table[parent], next.name != "rex", Species(program: next.name) == nil
      else { return nil }
      if multiplexers.contains(next.name) { return (next.pid, next.name) }
      // iTerm2 keeps shells in a helper that outlives the app.
      if next.name.hasPrefix("iTermServer") {
        return apps.first { $0.value.bundle == iTerm }.map { ($0.key, $0.value.name) }
      }
      parent = next.parent
    }
    return nil
  }

  static func leaders(_ rows: [Row], apps: [pid_t: App]) -> [(row: Row, app: String)] {
    let table = Dictionary(rows.map { ($0.pid, $0) }, uniquingKeysWith: { $1 })
    return rows.compactMap { row in
      guard row.foreground, Species(program: row.name) != nil else { return nil }
      return owner(row, table, apps).map { (row, $0.name) }
    }
  }

  // An agent inside a multiplexer resolves to the tab showing it, if exactly one does.
  static func target(_ tty: dev_t, _ rows: [Row], apps: [pid_t: App]) -> (app: pid_t, row: Row)? {
    let table = Dictionary(rows.map { ($0.pid, $0) }, uniquingKeysWith: { $1 })
    guard let row = leaders(rows, apps: apps).first(where: { $0.row.tty == tty })?.row,
      let found = owner(row, table, apps)
    else { return nil }
    if apps[found.pid] != nil { return (found.pid, row) }
    let clients = rows.compactMap { client -> (app: pid_t, row: Row)? in
      guard client.foreground, client.name == found.name, let app = owner(client, table, apps),
        apps[app.pid] != nil
      else { return nil }
      return (app.pid, client)
    }
    return clients.count == 1 ? clients[0] : nil
  }

  static func block(_ tty: String) -> String? {
    let id = tty.dropFirst(3)
    return tty.hasPrefix("ttys") && (2...8).contains(id.utf8.count)
      && id.utf8.allSatisfy(Rex.alphanumeric) ? String(id) : nil
  }

  private static func block(_ tty: dev_t) -> String? {
    devname(tty, S_IFCHR).flatMap { block(String(cString: $0)) }
  }

  // Agents redraw constantly while working and fall silent at a prompt.
  static func activity(output: Double, input: Double, now: Double, previous: Activity?) -> Activity {
    // Output right after typing is an echo and says nothing about the agent.
    if now - input < 3 { return previous ?? .idle }
    return now - output < 4 && output - input > 1.5 ? .working : .idle
  }

  // The status that `claude agents --json` prints. Nothing else in the file is decoded.
  static func claude(_ data: Data) -> Activity? {
    struct Session: Decodable { let status, waitingFor: String? }
    guard let session = try? JSONDecoder().decode(Session.self, from: data) else { return nil }
    switch session.status {
    case "busy": return .working
    case "idle": return .idle
    case "waiting":
      return ["permission prompt", "sandbox request"].contains(session.waitingFor)
        ? .permission : .blocked
    default: return nil
    }
  }

  private static func activity(_ row: Row, _ tty: String, _ previous: Activity?) -> Activity {
    if Species(program: row.name) == .claude {
      let file = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: ".claude/sessions/\(row.pid).json")
      if let handle = try? FileHandle(forReadingFrom: file),
        let data = try? handle.read(upToCount: 65536), let activity = claude(data)
      {
        return activity
      }
    }
    var info = stat()
    guard stat("/dev/tty" + tty, &info) == 0 else { return .unknown }
    func seconds(_ time: timespec) -> Double { Double(time.tv_sec) + Double(time.tv_nsec) / 1e9 }
    return activity(
      output: seconds(info.st_mtimespec), input: seconds(info.st_atimespec),
      now: Date.now.timeIntervalSince1970, previous: previous)
  }

  package static func snapshot(_ agents: [Pane: Agent], _ apps: () -> [pid_t: App]) -> [Change]? {
    guard let rows = processes() else { return nil }
    // Listing apps and naming devices is slower than the scan, so skip both without an agent.
    guard rows.contains(where: { $0.foreground && Species(program: $0.name) != nil }) else {
      return []
    }
    return leaders(rows, apps: apps()).flatMap { row, app -> [Change] in
      guard let tty = block(row.tty) else { return [] }
      let pane = Pane(host: host, session: app, block: tty)
      let state = activity(row, tty, agents[pane]?.activity)
      return [
        .process(pane, Species(program: row.name), Rex.project(directory(row.pid))),
        .report(pane, "", Record(app: nil, activity: state)),
      ]
    }
  }

  package static func locate(_ pane: Pane, apps: [pid_t: App]) -> Target? {
    guard let rows = processes(),
      let row = leaders(rows, apps: apps).first(where: { block($0.row.tty) == pane.block })?.row,
      let found = target(row.tty, rows, apps: apps), let app = apps[found.app],
      let tty = block(found.row.tty)
    else { return nil }
    return Target(app: found.app, bundle: app.bundle, tty: tty, process: found.row.pid)
  }

  private static func processes() -> [Row]? {
    var mib = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
    let stride = MemoryLayout<kinfo_proc>.stride
    var size = 0
    guard sysctl(&mib, 3, nil, &size, nil, 0) == 0 else { return nil }
    // Leave room for processes started between the two calls.
    var list = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 64)
    size = list.count * stride
    guard sysctl(&mib, 3, &list, &size, nil, 0) == 0 else { return nil }
    return list.prefix(size / stride).map { item in
      let info = item.kp_eproc
      let name = withUnsafeBytes(of: item.kp_proc.p_comm) {
        String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
      }
      let pid = item.kp_proc.p_pid
      return Row(
        pid: pid, parent: info.e_ppid, foreground: info.e_pgid == info.e_tpgid, tty: info.e_tdev,
        name: name.first?.isNumber == true && versionedClaude(pid) ? "claude" : name)
    }
  }

  // Claude Code's native installer names the executable after its version: claude/versions/2.1.0.
  private static func versionedClaude(_ pid: pid_t) -> Bool {
    var path = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
    let count = proc_pidpath(pid, &path, UInt32(path.count))
    return count > 0
      && String(decoding: path.prefix(Int(count)), as: UTF8.self).contains("/claude/versions/")
  }

  private static func directory(_ pid: pid_t) -> String? {
    var info = proc_vnodepathinfo()
    let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
    guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
    return withUnsafeBytes(of: info.pvi_cdir.vip_path) {
      String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
    }
  }

  // Terminals that can select a tab by tty. The rest are only brought forward.
  static func script(_ target: Target) -> String? {
    guard block("tty" + target.tty) != nil else { return nil }
    let tty = "\"/dev/tty\(target.tty)\""
    let body: String
    switch target.bundle {
    case "com.apple.Terminal":
      body = """
        repeat with w in windows
          try
            repeat with t in tabs of w
              if tty of t is \(tty) then
                set miniaturized of w to false
                set selected of t to true
                set index of w to 1
                return true
              end if
            end repeat
          on error number n
            if n is -1743 or n is -1712 then error number n
          end try
        end repeat
        """
    case iTerm:
      body = """
        repeat with w in windows
          repeat with t in tabs of w
            repeat with s in sessions of t
              if tty of s is \(tty) then
                select w
                select t
                select s
                return true
              end if
            end repeat
          end repeat
        end repeat
        """
    case "com.mitchellh.ghostty":
      // Ghostty has had a tty property since 1.4. Older versions fail to compile this.
      body = """
        repeat with t in terminals
          if tty of t is \(tty) then
            focus t
            return true
          end if
        end repeat
        """
    default: return nil
    }
    return """
      with timeout of 10 seconds
        tell application id "\(target.bundle)"
          \(body)
        end tell
      end timeout
      return false
      """
  }

  // kitty and Warp name each window in variables their shells inherit. Only these are kept.
  static func variables(_ block: [UInt8]) -> [String: String] {
    var values = [String: String]()
    for item in block.split(separator: 0) {
      let pair = String(decoding: item, as: UTF8.self).split(separator: "=", maxSplits: 1)
      if pair.count == 2,
        ["KITTY_LISTEN_ON", "KITTY_WINDOW_ID", "WARP_FOCUS_URL"].contains(pair[0])
      {
        values[String(pair[0])] = String(pair[1])
      }
    }
    return values
  }

  private static func variables(of process: pid_t) -> [String: String] {
    var mib = [CTL_KERN, KERN_PROCARGS2, process]
    var size = 0
    guard sysctl(&mib, 3, nil, &size, nil, 0) == 0 else { return [:] }
    var bytes = [UInt8](repeating: 0, count: size)
    guard sysctl(&mib, 3, &bytes, &size, nil, 0) == 0 else { return [:] }
    return variables(Array(bytes.prefix(size)))
  }

  static func kitty(_ values: [String: String]) -> [String]? {
    guard let socket = values["KITTY_LISTEN_ON"], socket.hasPrefix("unix:"),
      let window = values["KITTY_WINDOW_ID"], (1...10).contains(window.utf8.count),
      window.utf8.allSatisfy({ (48...57).contains($0) })
    else { return nil }
    return ["@", "--to", socket, "focus-window", "--match", "id:" + window]
  }

  static func warp(_ values: [String: String]) -> URL? {
    guard let link = values["WARP_FOCUS_URL"],
      link.wholeMatch(of: #/warp[a-z]*://session/[0-9a-fA-F-]{32,36}/#) != nil
    else { return nil }
    return URL(string: link)
  }

  // Arguments for kitty's own client. It answers only if the user enabled remote control.
  package static func kittyCommand(_ target: Target) -> [String]? {
    target.bundle == "net.kovidgoyal.kitty" ? kitty(variables(of: target.process)) : nil
  }

  package static func warpLink(_ target: Target) -> URL? {
    target.bundle.hasPrefix("dev.warp.") ? warp(variables(of: target.process)) : nil
  }

  // Runs only on a click. macOS asks for Automation consent the first time. False means it was refused.
  @MainActor package static func select(_ target: Target) -> Bool {
    guard let source = script(target) else { return true }
    var error: NSDictionary?
    NSAppleScript(source: source)?.executeAndReturnError(&error)
    return error?[NSAppleScript.errorNumber] as? Int != -1743
  }
}
