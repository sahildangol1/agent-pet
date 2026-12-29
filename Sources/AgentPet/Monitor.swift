import AppKit
import PetCore

private enum CLI {
    static func locate() -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = [
            home + "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex",
            "/opt/homebrew/bin/rex","/usr/local/bin/rex",home + "/.local/bin/rex",
            "/Applications/Rex.app/Contents/MacOS/rex"
        ]
        return paths.first(where: FileManager.default.isExecutableFile(atPath:)).map { URL(fileURLWithPath:$0) }
    }

    static func process(_ host: String, _ args: [String]) -> Process {
        let task = Process()
        task.executableURL = locate()
        task.environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("REX_") }
        task.arguments = ["--autostart=false","--timeout","6s"] + (host.isEmpty ? [] : ["-S",host]) + args
        task.standardError = FileHandle.nullDevice
        task.standardInput = FileHandle.nullDevice
        return task
    }

    static func run(_ host: String, _ args: [String]) -> Data? {
        let task = process(host,args)
        let pipe = Pipe()
        task.standardOutput = pipe
        guard task.executableURL != nil else { return nil }
        do {
            try task.run()
            DispatchQueue.global().asyncAfter(deadline:.now()+20) {
                if task.isRunning { task.terminate() }
            }
            var data = Data()
            while let chunk = try pipe.fileHandleForReading.read(upToCount:32768), !chunk.isEmpty {
                guard data.count + chunk.count <= 2_097_152 else { task.terminate(); return nil }
                data.append(chunk)
            }
            task.waitUntilExit()
            return task.terminationStatus == 0 ? data : nil
        } catch {
            if task.isRunning { task.terminate() }
            return nil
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
        var cleanup: Task<Void,Never>?
        var work: Task<Void,Never>?
    }
    private var connections = [String:Connection]()
    private var fleet = Fleet()
    var agents: [Agent] { Array(fleet.agents.values) }
    var statuses: [String:String] { connections.mapValues(\.status) }
    var changed: () -> Void = {}

    func stop() {
        for (host,c) in connections {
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
            connect(host,connection)
        }
    }

    private func connect(_ host: String, _ c: Connection) {
        let task = CLI.process(host,["events","--all","--json"])
        let pipe = Pipe()
        task.standardOutput = pipe
        guard task.executableURL != nil else { offline(host,c,"Rex missing"); return }
        do { try task.run() } catch { offline(host,c,"Cannot launch Rex"); return }
        c.stream = task
        c.pending = []
        c.status = "Syncing"
        snapshot(host,c,task)
        DispatchQueue.global(qos:.utility).async { [weak self] in
            var lines = EventLines()
            let handle = pipe.fileHandleForReading
            while let chunk = try? handle.read(upToCount:16384), !chunk.isEmpty {
                let events = lines.parse(chunk,host:host)
                if !events.isEmpty {
                    // Backpressure bounds queued events during bursts.
                    DispatchQueue.main.sync { [weak self] in
                        self?.receive(events,host,task)
                    }
                }
            }
            if task.isRunning { task.terminate() }
            task.waitUntilExit()
            DispatchQueue.main.async { [weak self] in
                guard let self, let current = self.connections[host], current.stream === task else { return }
                self.offline(host,current,"Disconnected")
            }
        }
    }

    private func receive(_ events: [Change], _ host: String, _ task: Process) {
        guard let c = connections[host], c.stream === task else { return }
        let old = fleet.agents
        for event in events {
            if case .refresh = event { snapshot(host,c,task); continue }
            if let count = c.pending?.count {
                if count < 2048 { c.pending?.append(event) }
                else { c.pending = nil; c.again = true }
            }
            fleet.apply(event)
        }
        if fleet.agents != old { changed() }
    }

    private func snapshot(_ host: String, _ c: Connection, _ task: Process) {
        if c.refreshing { c.again = true; return }
        c.refreshing = true
        c.pending = []
        c.work = Task { [weak self,weak c] in
            // The CLI exposes no subscription-ready marker. Let the stream attach before reading.
            try? await Task.sleep(for:.milliseconds(350))
            guard !Task.isCancelled else { return }
            let rows = await Task.detached(priority:.utility) {
                CLI.run(host,["do","--all","-e",Rex.snapshotScript,"--json"]).flatMap { Rex.snapshot($0,host:host) }
            }.value
            guard !Task.isCancelled, let self, let c, c.stream === task, task.isRunning else { return }
            c.refreshing = false
            if let rows, let pending = c.pending {
                c.cleanup?.cancel()
                self.fleet.synchronize(host:host,snapshot:rows,pending:pending)
                c.status = "Connected"
                c.retry = Backoff()
            } else if rows == nil {
                c.status = "Live · discovery retrying"
            }
            c.pending = nil
            self.changed()
            if c.again {
                c.again = false
                self.snapshot(host,c,task)
            } else if rows == nil {
                try? await Task.sleep(for:.seconds(c.retry.next()))
                if !Task.isCancelled { self.snapshot(host,c,task) }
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
            c.cleanup = Task { [weak self,weak c] in
                try? await Task.sleep(for:.seconds(90))
                guard !Task.isCancelled, let self, let c else { return }
                self.fleet.expire(host)
                c.cleanup = nil
                self.changed()
            }
        }
        c.work = Task { [weak self, weak c] in
            guard let delay = c?.retry.next() else { return }
            try? await Task.sleep(for:.seconds(delay))
            if !Task.isCancelled, let c { self?.connect(host,c) }
        }
    }

    func navigate(_ pane: Pane, failed: @escaping @MainActor () -> Void) {
        guard fleet.agents[pane] != nil else { return }
        Task {
            let selected = await Task.detached {
                CLI.run(pane.host,["do","session.select","session_id="+pane.session]) != nil &&
                CLI.run(pane.host,["focus","-s",pane.session,pane.block]) != nil
            }.value
            if selected {
                NSRunningApplication.runningApplications(withBundleIdentifier:"com.superlogical.rex").first?.activate()
            } else { failed() }
        }
    }
}
