import AppKit
import PetCore

struct CLI: Sendable {
  let executable: URL?
  // Returns the reason for a failure.
  func select(_ pane: Pane) -> String? {
    let lookup = run(
      pane.host,
      [
        "do", "-e", Rex.destinationScript,
        "pane=" + pane.block, "session=" + pane.session, "--json",
      ])
    guard let result = lookup.data, let target = Rex.destination(result, for: pane) else {
      return lookup.error ?? "Check that one Mac Rex client is connected and the pane still exists."
    }
    // Focus alone changes the server but not the tab Rex shows. This needs Remote Control in Rex.
    let chosen = run(
      pane.host,
      [
        "-C", target.client, "do", "session.select",
        "session_id=" + pane.session, "window_id=" + target.window,
      ])
    if chosen.data == nil { return chosen.error ?? "Check that Remote Control is enabled in Rex." }
    let focused = run(
      pane.host, ["focus", "-s", pane.session, "-w", target.window, pane.block])
    return focused.data == nil ? (focused.error ?? "Could not focus the pane.") : nil
  }
  static func locate() -> URL? {
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    let paths = [
      home
        + "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex",
      "/opt/homebrew/bin/rex", "/usr/local/bin/rex", home + "/.local/bin/rex",
    ]
    return paths.first(where: FileManager.default.isExecutableFile(atPath:)).map {
      URL(fileURLWithPath: $0)
    }
  }

  func process(_ host: String, _ args: [String]) -> Process {
    let task = Process()
    // Assigning nil raises an Objective-C exception.
    if let url = executable ?? CLI.locate() { task.executableURL = url }
    task.environment = ProcessInfo.processInfo.environment.filter {
      ["HOME", "USER", "LOGNAME", "TMPDIR", "LANG", "PATH", "SSH_AUTH_SOCK"].contains($0.key)
    }
    task.arguments =
      ["--autostart=false", "--timeout", "6s"] + (host.isEmpty ? [] : ["-S", host]) + args
    task.standardError = FileHandle.nullDevice
    task.standardInput = FileHandle.nullDevice
    return task
  }

  private final class ErrorBuffer: @unchecked Sendable {
    // Written solely by the stderr reader before errGroup.wait() completes.
    var data = Data()
  }

  func run(_ host: String, _ args: [String]) -> (data: Data?, error: String?) {
    let task = process(host, args)
    let pipe = Pipe()
    let errPipe = Pipe()
    task.standardOutput = pipe
    task.standardError = errPipe
    guard task.executableURL != nil else { return (nil, "Rex CLI not found.") }
    let errorBuffer = ErrorBuffer()
    let errGroup = DispatchGroup()
    do {
      try task.run()
      DispatchQueue.global(qos: .utility).async(group: errGroup) {
        var buf = [UInt8](repeating: 0, count: 1024)
        while true {
          let n = Darwin.read(errPipe.fileHandleForReading.fileDescriptor, &buf, buf.count)
          if n < 0 && errno == EINTR { continue }
          guard n > 0 else { break }
          errorBuffer.data.append(contentsOf: buf.prefix(min(n, 1024 - errorBuffer.data.count)))
        }
      }
      DispatchQueue.global().asyncAfter(deadline: .now() + 20) { [weak task] in
        guard let task else { return }
        if task.isRunning { task.terminate() }
      }
      var data = Data()
      while let chunk = try pipe.fileHandleForReading.read(upToCount: 32768), !chunk.isEmpty {
        guard data.count + chunk.count <= 2_097_152 else {
          task.terminate()
          errGroup.wait()
          return (nil, nil)
        }
        data.append(chunk)
      }
      task.waitUntilExit()
      errGroup.wait()
      if task.terminationStatus == 0 { return (data, nil) }
      let raw = String(decoding: errorBuffer.data, as: UTF8.self)
      let line =
        raw.split(whereSeparator: \.isNewline)
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .first { !$0.isEmpty }
      let message = line.map { String($0.unicodeScalars.filter { $0.value >= 32 }.prefix(240)) }
      return (nil, message)
    } catch {
      if task.isRunning { task.terminate() }
      errGroup.wait()
      return (nil, nil)
    }
  }
}

@MainActor
final class Monitor {
  private final class Connection {
    var stream: Process?
    var status = "Connecting"
    var pending: [Change]? = []
    var refreshing = false
    var again = false
    var retry = Backoff()
    var cleanup: Task<Void, Never>?
    var work: Task<Void, Never>?
  }
  private let cli: CLI
  private let scanTerminals: Bool
  init(executable: URL? = nil, scanTerminals: Bool = true) {
    cli = CLI(executable: executable)
    self.scanTerminals = scanTerminals
  }
  private var connections = [String: Connection]()
  private var fleet = Fleet()
  private var terminal: Task<Void, Never>?
  // Listing apps costs more than the rest of a scan, so keep the list until one opens or quits.
  private var running: [pid_t: Terminals.App]?
  // Launch notifications skip apps without a Dock icon. This does not.
  private var appChanges: NSKeyValueObservation?
  var agents: [Agent] { Array(fleet.agents.values) }
  var statuses: [String: String] { connections.mapValues(\.status) }
  var changed: () -> Void = {}

  func stop() {
    terminal?.cancel()
    fleet.clear(Terminals.host)
    for (host, c) in connections {
      c.work?.cancel()
      c.cleanup?.cancel()
      if let stream = c.stream, stream.isRunning { stream.terminate() }
      fleet.clear(host)
    }
    connections.removeAll()
    changed()
  }

  func start(_ hosts: [String]) {
    stop()
    for host in [""] + Set(hosts.filter(Rex.validHost)).sorted() {
      let connection = Connection()
      connections[host] = connection
      connect(host, connection)
    }
    if scanTerminals {
      running = nil
      appChanges = NSWorkspace.shared.observe(\.runningApplications) { [weak self] _, _ in
        Task { @MainActor in self?.running = nil }
      }
      terminal = Task { [weak self] in
        while !Task.isCancelled {
          self?.scan()
          try? await Task.sleep(for: .seconds(2), tolerance: .milliseconds(500))
        }
      }
    }
  }

  private static func apps() -> [pid_t: Terminals.App] {
    var apps = [pid_t: Terminals.App]()
    for app in NSWorkspace.shared.runningApplications {
      // Skip helpers nested inside another app, such as VS Code's. Rex reports its own panes.
      guard let bundle = app.bundleIdentifier, !bundle.hasPrefix("com.superlogical."),
        let path = app.bundleURL?.path, path.hasSuffix(".app"), !path.contains(".app/")
      else { continue }
      apps[app.processIdentifier] = .init(bundle: bundle, name: app.localizedName ?? bundle)
    }
    return apps
  }

  private func scan() {
    let rows = Terminals.snapshot(fleet.agents) {
      let apps = running ?? Self.apps()
      running = apps
      return apps
    }
    guard let rows else { return }
    let old = fleet.agents
    fleet.synchronize(host: Terminals.host, snapshot: rows, pending: [])
    if fleet.agents != old { changed() }
  }

  private func connect(_ host: String, _ c: Connection) {
    let task = cli.process(host, ["events", "--all", "--json"])
    let pipe = Pipe()
    task.standardOutput = pipe
    guard task.executableURL != nil else {
      offline(host, c, "Rex missing")
      return
    }
    do { try task.run() } catch {
      offline(host, c, "Cannot launch Rex")
      return
    }
    c.stream = task
    c.pending = []
    c.status = "Syncing"
    snapshot(host, c, task)
    DispatchQueue.global(qos: .utility).async { [weak self] in
      var lines = EventLines()
      // FileHandle.read(upToCount:) can wait for a full buffer or EOF on macOS pipes.
      var buffer = [UInt8](repeating: 0, count: 16384)
      while true {
        let count = Darwin.read(pipe.fileHandleForReading.fileDescriptor, &buffer, buffer.count)
        if count < 0 && errno == EINTR { continue }
        guard count > 0 else { break }
        let events = lines.parse(Data(buffer.prefix(count)), host: host)
        if !events.isEmpty {
          // Backpressure bounds queued events during bursts.
          DispatchQueue.main.sync { [weak self] in
            self?.receive(events, host, task)
          }
        }
      }
      if task.isRunning { task.terminate() }
      task.waitUntilExit()
      DispatchQueue.main.async { [weak self] in
        guard let self, let current = self.connections[host], current.stream === task else {
          return
        }
        self.offline(host, current, "Disconnected")
      }
    }
  }

  private func receive(_ events: [Change], _ host: String, _ task: Process) {
    guard let c = connections[host], c.stream === task else { return }
    let old = fleet.agents
    for event in events {
      if case .refresh = event {
        snapshot(host, c, task)
        continue
      }
      if let count = c.pending?.count {
        if count < 2048 {
          c.pending?.append(event)
        } else {
          c.pending = nil
          c.again = true
        }
      }
      fleet.apply(event)
    }
    if fleet.agents != old { changed() }
  }

  private func snapshot(_ host: String, _ c: Connection, _ task: Process) {
    if c.refreshing {
      c.again = true
      return
    }
    let cli = self.cli
    c.work?.cancel()
    c.refreshing = true
    c.pending = []
    c.work = Task { [weak self, weak c] in
      // The CLI exposes no subscription-ready marker. Let the stream attach before reading.
      try? await Task.sleep(for: .milliseconds(350))
      guard !Task.isCancelled else { return }
      let rows = await Task.detached(priority: .utility) {
        cli.run(host, ["do", "-e", Rex.snapshotScript, "--json"]).data.flatMap {
          Rex.snapshot($0, host: host)
        }
      }.value
      guard !Task.isCancelled, let self, let c, c.stream === task, task.isRunning else { return }
      c.refreshing = false
      if let rows, let pending = c.pending {
        c.cleanup?.cancel()
        self.fleet.synchronize(host: host, snapshot: rows, pending: pending)
        c.status = "Connected"
        c.retry = Backoff()
      } else if rows == nil {
        c.status = "Live · discovery retrying"
      }
      c.pending = nil
      self.changed()
      if c.again {
        c.again = false
        self.snapshot(host, c, task)
      } else if rows == nil {
        try? await Task.sleep(for: .seconds(c.retry.next()))
        if !Task.isCancelled { self.snapshot(host, c, task) }
      }
    }
  }

  private func offline(_ host: String, _ c: Connection, _ reason: String) {
    c.stream = nil
    c.work?.cancel()
    c.refreshing = false
    c.pending = nil
    c.status = reason
    fleet.disconnect(host)
    changed()
    if c.cleanup == nil || c.cleanup?.isCancelled == true {
      c.cleanup = Task { [weak self, weak c] in
        try? await Task.sleep(for: .seconds(90))
        guard !Task.isCancelled, let self, let c else { return }
        self.fleet.expire(host)
        c.cleanup = nil
        self.changed()
      }
    }
    c.work = Task { [weak self, weak c] in
      guard let delay = c?.retry.next() else { return }
      try? await Task.sleep(for: .seconds(delay))
      if !Task.isCancelled, let c { self?.connect(host, c) }
    }
  }

  func navigate(_ pane: Pane, failed: @escaping @MainActor (String) -> Void) {
    guard let agent = fleet.agents[pane], agent.activity != .disconnected else { return }
    if pane.host == Terminals.host {
      guard let target = Terminals.locate(pane, apps: Self.apps()),
        let app = NSRunningApplication(processIdentifier: target.app)
      else {
        failed(
          "Check that the tab still exists. An agent in tmux, screen or zellij needs exactly one attached tab."
        )
        return
      }
      if let command = Terminals.kittyCommand(target),
        let kitten = app.bundleURL?.appending(path: "Contents/MacOS/kitten")
      {
        let task = Process()
        task.executableURL = kitten
        task.arguments = command
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        try? task.run()
      }
      if let link = Terminals.warpLink(target), let url = app.bundleURL {
        NSWorkspace.shared.open(
          [link], withApplicationAt: url, configuration: NSWorkspace.OpenConfiguration())
        return
      }
      if Terminals.select(target) {
        Task { await activate(app, failed) }
      } else {
        failed(
          "Allow AgentPet to control \(app.localizedName ?? pane.source) under System Settings → Privacy & Security → Automation."
        )
      }
      return
    }
    let cli = self.cli
    Task {
      if let error = await Task.detached(operation: { cli.select(pane) }).value {
        failed(error)
        return
      }
      guard
        let app = NSRunningApplication.runningApplications(
          withBundleIdentifier: "com.superlogical.rex"
        ).first
      else {
        failed("Rex app is not running.")
        return
      }
      await activate(app, failed)
    }
  }

  private func activate(_ app: NSRunningApplication, _ failed: @MainActor (String) -> Void) async {
    NSApp.yieldActivation(to: app)
    let config = NSWorkspace.OpenConfiguration()
    config.createsNewApplicationInstance = false
    do {
      guard let url = app.bundleURL else { throw CocoaError(.fileNoSuchFile) }
      _ = try await NSWorkspace.shared.openApplication(at: url, configuration: config)
    } catch { failed("Could not activate \(app.localizedName ?? "the app").") }
  }
}
