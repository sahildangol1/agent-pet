import Darwin
import Foundation

// Terminal.app publishes no agent status, so the process table supplies identity and project only.
package enum TerminalApp {
  package static let bundle = "com.apple.Terminal"
  // The space keeps this distinct from every valid Rex host label.
  package static let host = "macOS Terminal"

  struct Row {
    let pid, parent: pid_t
    let foreground: Bool
    let tty: dev_t
    let name: String
  }

  // shortcut: matches the executable name, so an agent running as plain "node" is missed. Read argv if one ships that way.
  static func leaders(_ rows: [Row], under app: pid_t) -> [Row] {
    let table = Dictionary(rows.map { ($0.pid, $0) }, uniquingKeysWith: { $1 })
    return rows.filter { row in
      guard row.foreground, Species(program: row.name) != nil else { return false }
      var parent = row.parent
      for _ in 0..<64 {
        if parent == app { return true }
        // An agent started by another agent belongs to the outer one's pet.
        guard let next = table[parent], Species(program: next.name) == nil else { return false }
        parent = next.parent
      }
      return false
    }
  }

  static func block(_ tty: String) -> String? {
    let id = tty.dropFirst(3)
    return tty.hasPrefix("ttys") && (2...8).contains(id.utf8.count)
      && id.utf8.allSatisfy(Rex.alphanumeric) ? String(id) : nil
  }

  package static func snapshot(under app: pid_t) -> [Change]? {
    guard let rows = processes() else { return nil }
    return leaders(rows, under: app).compactMap { row in
      // devname is slow, so resolve it for matched agents only.
      devname(row.tty, S_IFCHR).flatMap { block(String(cString: $0)) }.map {
        .process(
          Pane(host: host, session: "tty", block: $0), Species(program: row.name),
          Rex.project(directory(row.pid)))
      }
    }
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
      return Row(
        pid: item.kp_proc.p_pid, parent: info.e_ppid, foreground: info.e_pgid == info.e_tpgid,
        tty: info.e_tdev, name: name)
    }
  }

  private static func directory(_ pid: pid_t) -> String? {
    var info = proc_vnodepathinfo()
    let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
    guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
    return withUnsafeBytes(of: info.pvi_cdir.vip_path) {
      String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
    }
  }

  // Runs only on a click. macOS asks for Automation consent the first time.
  @MainActor package static func select(_ pane: Pane) -> Bool {
    guard block("tty" + pane.block) != nil else { return false }
    let script = NSAppleScript(
      source: """
        with timeout of 10 seconds
          tell application id "\(bundle)"
            repeat with w in windows
              try
                repeat with t in tabs of w
                  if tty of t is "/dev/tty\(pane.block)" then
                    set miniaturized of w to false
                    set selected of t to true
                    set index of w to 1
                    activate
                    return true
                  end if
                end repeat
              on error number n
                if n is -1743 or n is -1712 then error number n
              end try
            end repeat
          end tell
        end timeout
        return false
        """)
    return script?.executeAndReturnError(nil).booleanValue ?? false
  }
}
