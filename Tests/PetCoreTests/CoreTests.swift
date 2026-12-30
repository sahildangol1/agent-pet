import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import PetCore

let local = Pane(host: "", session: "session:aa", block: "block:11")
func fixture(_ name: String) throws -> Data {
  try Data(
    contentsOf: #require(
      Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures")))
}
func changes() throws -> [Change] {
  var reader = EventLines()
  return reader.parse(try fixture("events.jsonl"), host: "")
}

@Test func fragmentedPipe() throws {
  var reader = EventLines()
  var stream = Data(repeating: 65, count: 65000)
  stream.append(Data(repeating: 66, count: 3000))
  stream.append(10)
  stream.append(try fixture("events.jsonl"))
  var count = 0
  for byte in stream { count += reader.parse(Data([byte]), host: "").count }
  #expect(count == 6)
}
@Test func lifecycle() throws {
  let events = try changes()
  #expect(events.count == 6)
  var fleet = Fleet()
  let expected: [Activity?] = [.unknown, .working, .permission, .working, nil, nil]
  for (event, state) in zip(events, expected) {
    fleet.apply(event)
    #expect(fleet.agents[local]?.activity == state)
    let prior = fleet.agents
    fleet.apply(event)
    #expect(prior == fleet.agents)
  }
}
@Test func recovery() throws {
  let snapshot = try #require(Rex.snapshot(fixture("startup.json"), host: ""))
  var fleet = Fleet()
  fleet.synchronize(host: "", snapshot: snapshot, pending: Array(try changes().prefix(3)))
  #expect(fleet.agents.count == 3)
  #expect(fleet.agents[local]?.activity == .permission)
  #expect(fleet.agents[local]?.project == "demo")
  fleet.synchronize(
    host: "remote", snapshot: try #require(Rex.snapshot(fixture("startup.json"), host: "remote")),
    pending: [])
  #expect(fleet.agents.count == 6)
  fleet.disconnect("")
  #expect(fleet.agents.values.filter { $0.activity == .disconnected }.count == 3)
  fleet.expire("")
  #expect(fleet.agents.count == 3)
  fleet.synchronize(host: "", snapshot: snapshot, pending: [.destroy("", "session:aa")])
  #expect(fleet.agents.count == 4)
  fleet.synchronize(host: "", snapshot: snapshot, pending: [.close(local)])
  #expect(fleet.agents.count == 5)
  #expect(fleet.agents[local] == nil)
  #expect(Rex.snapshot(Data("{}".utf8), host: "") == nil)
}
@Test func hierarchy() {
  var fleet = Fleet()
  func report(_ id: String, _ app: String?, _ state: Activity) {
    fleet.apply(.report(local, id, Record(app: app, activity: state)))
  }
  report("sub", nil, .question)
  #expect(fleet.agents.isEmpty)
  report("", "codex", .working)
  #expect(fleet.agents[local]?.activity == .question)
  report("sub", "other", .permission)
  #expect(fleet.agents[local]?.activity == .working)
  report("", "codex", .completed)
  #expect(fleet.agents[local]?.activity == .completed)
  fleet.apply(.remove(local, [""]))
  #expect(fleet.agents.isEmpty)
  #expect(Activity(state: "blocked", kind: "auth") == .auth)
  #expect(Activity(state: "blocked", kind: "other") == .blocked)
  #expect(Activity(state: "working", kind: "testing") == .working)
  #expect(Activity(state: "error", kind: nil) == .failed)
  #expect(Activity(state: "busy", kind: nil) == nil)
}
@Test func rejection() throws {
  #expect(!Rex.validPath("a//b"))
  #expect(!Rex.validPath(String(repeating: "a", count: 33)))
  #expect(!Rex.validHost("--help"))
  #expect(!Rex.validHost("ssh://host"))
  #expect(Rex.validHost("build-1"))
  let sample = String(decoding: try fixture("events.jsonl"), as: UTF8.self).split(separator: "\n")[
    2]
  for (what, replacement) in [
    ("session:aa", "-v"), ("block:11", "block:x;whoami"), ("terminal", "plugin"),
    ("job/build", "job//build"), ("blocked", "testing"),
    ("program_status_changed", "selection_copied"),
  ] {
    let line = sample.replacingOccurrences(of: what, with: replacement)
    #expect(Rex.parse(Data(line.utf8), host: "") == nil)
  }
  #expect(Rex.parse(Data([0, 255]), host: "") == nil)
  #expect(Rex.project("file://local/folder/demo") == "demo")
  #expect(Rex.project("/tmp/new\nline") == nil)
}
@Test func retryAndAnimation() {
  var retry = Backoff()
  #expect((0..<9).map { _ in retry.next() } == [1, 2, 4, 8, 16, 32, 60, 60, 60])
  #expect(Motion.interval(for: [.working], suspended: true) == nil)
  #expect(Motion.interval(for: [.idle], suspended: false) == 0.8)
  #expect(Motion.interval(for: [.completed], suspended: false) == 0.8)
  #expect(Motion.interval(for: [.idle, .permission], suspended: false) == 0.1)
  #expect(Motion.interval(for: [], suspended: false) == nil)
}
@Test func artwork() throws {
  var root = URL(fileURLWithPath: #filePath)
  for _ in 0..<3 { root.deleteLastPathComponent() }
  #expect(Atlas(data: Data()) == nil)
  #expect(Atlas(data: try Data(contentsOf: root.appending(path: "Art/Icon.png"))) == nil)
  for name in Character.allCases.filter({ $0 != .custom }).map(\.rawValue) {
    let data = try Data(contentsOf: root.appending(path: "Art/" + name + ".png"))
    let atlas = try #require(Atlas(data: data))
    for state in Activity.allCases {
      let frames = (0..<8).map { atlas.frame(state, $0) }
      #expect(frames.allSatisfy { $0.width == 64 && $0.height == 64 })
      #expect(frames[0] === atlas.frame(state, 8))
    }
    var appearance = Appearance()
    appearance.claude = .custom
    appearance.pack = data
    #expect(Appearance.load(try JSONEncoder().encode(appearance)) == appearance)
    appearance.size = -1
    #expect(Appearance.load(try JSONEncoder().encode(appearance)) == nil)
  }
}
@Test func multipleDisplays() {
  let frame = CGRect(x: -1280, y: 20, width: 1280, height: 700)
  let size = CGSize(width: 100, height: 100)
  #expect(
    Placement.clamp(CGPoint(x: -120, y: 30), size: size, screen: frame, snap: true)
      == CGPoint(x: -120, y: 20))
  #expect(
    Placement.clamp(CGPoint(x: 300, y: 800), size: size, screen: frame, snap: false)
      == CGPoint(x: -100, y: 620))
}

@Test func compatibleSheets() throws {
  for height in [1872, 2288] {
    let context = try #require(
      CGContext(
        data: nil, width: 1536, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let data = NSMutableData()
    let destination = try #require(
      CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
    CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
    #expect(CGImageDestinationFinalize(destination))
    let atlas = try #require(Atlas(data: data as Data))
    #expect(atlas.frame(.permission, 0) === atlas.frame(.question, 6))
    #expect(atlas.frame(.failed, 0) !== atlas.frame(.failed, 6))
    #expect(atlas.frame(.failed, 0).height == 208)
  }
}

@Test func resultSurvivesExitUntilAcknowledged() throws {
  let exit = try changes()[4]
  for state in [Activity.completed, .failed] {
    var fleet = Fleet()
    fleet.apply(.report(local, "", Record(app: "codex", activity: state)))
    fleet.apply(exit)
    #expect(fleet.agents[local]?.activity == state)
    fleet.apply(.remove(local, [""]))
    #expect(fleet.agents.isEmpty)
  }
}

@Test func staleStatusClearsWhenAgentReturnsToShell() {
  var fleet = Fleet()
  fleet.apply(.process(local, .codex, "demo"))
  fleet.apply(.report(local, "", Record(app: "codex", activity: .working)))
  #expect(fleet.agents[local]?.activity == .working)
  fleet.apply(.process(local, nil, "demo"))
  #expect(fleet.agents[local] == nil)
}

@Test func programIdentity() throws {
  for (name, species) in [
    ("agy", Species.antigravity), ("antigravity", .antigravity), ("opencode", .opencode),
    ("opencode.exe", .opencode), ("gemini", nil), ("gemini-cli", nil),
  ] {
    let data = Data(
      """
      {"count":2,"rows":[
      {"session":"session:aa","block":"block:11","foreground":{"name":"\(name)"}},
      {"session":"session:aa","block":"block:22","records":[{"state":"done","app":"\(name)"}]}]}
      """.utf8)
    var fleet = Fleet()
    fleet.synchronize(host: "", snapshot: try #require(Rex.snapshot(data, host: "")), pending: [])
    #expect(fleet.agents.count == (species == nil ? 0 : 2))
    if let species {
      #expect(fleet.agents[local]?.species == species)
      #expect(fleet.agents.values.contains { $0.species == species && $0.activity == .completed })
    }
  }
}

@Test func olderAppearanceStillLoads() throws {
  let old = Data(
    #"{"claude":"Maple","codex":"Orbit","size":128,"compact":false,"captions":true,"snap":true,"dim":false}"#
      .utf8)
  var looks = try #require(Appearance.load(old))
  for (species, character) in [(Species.antigravity, Character.sprig), (.opencode, .onyx)] {
    #expect(looks[species] == character)
    looks[species] = .orbit
  }
  #expect(Appearance.load(try JSONEncoder().encode(looks)) == looks)
}

@Test func unambiguousMacClient() {
  let app =
    #"{"client_id":"client:abc","connection_state":"connected","info":{"kind":"app","platform":"macos"}}"#
  func select(_ items: String, window: String = "window:77", block: String = "block:11") -> String?
  {
    let reply = """
      {"clients":[\(items)],"window_id":"\(window)","session_id":"session:aa","block_id":"\(block)"}
      """
    return Rex.destination(Data(reply.utf8), for: local)?.client
  }
  #expect(select(app) == "client:abc")
  #expect(select(app, window: "--help") == nil)
  #expect(select(app, block: "block:other") == nil)
  #expect(select(app + "," + app) == nil)
  #expect(select(app.replacingOccurrences(of: "client:abc", with: "--help")) == nil)
  #expect(select(app.replacingOccurrences(of: "macos", with: "ios")) == nil)
}

@Test func terminalProcesses() {
  func row(
    _ pid: Int32, _ parent: Int32, _ name: String, foreground: Bool = true
  ) -> Terminals.Row {
    .init(pid: pid, parent: parent, foreground: foreground, tty: pid, name: name)
  }
  let apps: [Int32: Terminals.App] = [
    10: .init(bundle: "com.apple.Terminal", name: "Terminal"),
    40: .init(bundle: "com.microsoft.VSCode", name: "Code"),
    50: .init(bundle: "com.googlecode.iterm2", name: "iTerm2"),
  ]
  var rows = [
    row(10, 1, "Terminal"), row(11, 10, "login"), row(12, 11, "zsh"),
    row(13, 12, "claude"), row(14, 13, "zsh"), row(15, 14, "codex"),
    row(16, 12, "codex", foreground: false),
    row(17, 12, "agy"), row(18, 12, "vim"),
    // Rex started from a Terminal tab still reports its own panes.
    row(20, 12, "rex"), row(21, 20, "claude"),
    row(30, 31, "claude"), row(31, 30, "zsh"),
    row(40, 1, "Electron"), row(41, 40, "Code Helper"), row(42, 41, "opencode"),
    row(51, 1, "iTermServer-3.6."), row(52, 51, "opencode.exe"),
    row(60, 1, "tmux"), row(61, 60, "zsh"), row(62, 61, "claude"),
    row(63, 12, "tmux"),
  ]
  let found = Terminals.leaders(rows, apps: apps)
  #expect(found.map(\.row.pid) == [13, 17, 42, 52, 62])
  #expect(found.map(\.app) == ["Terminal", "Terminal", "Code", "iTerm2", "tmux"])
  #expect(Terminals.leaders(rows, apps: [:]).map(\.row.pid) == [62])

  func target(_ tty: Int32) -> [Int32]? {
    Terminals.leaders(rows, apps: apps).first { $0.row.tty == tty }
      .flatMap { Terminals.target($0.row, rows, apps: apps) }.map { [$0.app, $0.row.tty] }
  }
  #expect(target(13) == [10, 13])
  #expect(target(52) == [50, 52])
  #expect(target(62) == [10, 63])
  #expect(target(99) == nil)
  // Two attached tabs are ambiguous.
  rows.append(row(64, 41, "tmux"))
  #expect(target(62) == nil)

  #expect(Terminals.block("ttys001") == "s001")
  #expect(Terminals.block("console") == nil)
  #expect(Terminals.block("ttys0\" & x") == nil)
  #expect(!Rex.validHost(Terminals.host))
}

@Test func tabScripts() {
  func script(_ bundle: String, _ tty: String = "s001") -> String? {
    Terminals.script(.init(app: 1, bundle: bundle, tty: tty))
  }
  for bundle in ["com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty"] {
    #expect(script(bundle)?.contains("is \"/dev/ttys001\" then") == true)
    #expect(script(bundle, "s0\" & x") == nil)
  }
  #expect(script("net.kovidgoyal.kitty") == nil)
}

@Test func terminalActivity() {
  func state(output: Double, input: Double, _ previous: Activity? = nil) -> Activity {
    Terminals.activity(output: 100 - output, input: 100 - input, now: 100, previous: previous)
  }
  #expect(state(output: 0.1, input: 60) == .working)
  #expect(state(output: 9, input: 60) == .idle)
  // The echo of a keystroke, during and just after typing.
  #expect(state(output: 0.1, input: 0.2) == .idle)
  #expect(state(output: 3.1, input: 3.3) == .idle)
  #expect(state(output: 0.1, input: 0.2, .working) == .working)

  func claude(_ json: String) -> Activity? { Terminals.claude(Data(json.utf8)) }
  #expect(claude(#"{"status":"busy"}"#) == .working)
  #expect(claude(#"{"status":"idle","pid":1}"#) == .idle)
  #expect(claude(#"{"status":"waiting","waitingFor":"permission prompt"}"#) == .permission)
  #expect(claude(#"{"status":"waiting","waitingFor":"input needed"}"#) == .blocked)
  #expect(claude(#"{"status":"new"}"#) == nil)
  #expect(claude("{") == nil)
}

@Test func windowVariables() {
  func values(_ items: String...) -> [String: String] {
    Terminals.variables(Array(items.joined(separator: "\0").utf8))
  }
  #expect(values("codex", "SECRET=1", "KITTY_WINDOW_ID=3") == ["KITTY_WINDOW_ID": "3"])
  let socket = "KITTY_LISTEN_ON=unix:/tmp/k"
  #expect(
    Terminals.kitty(values("KITTY_WINDOW_ID=3", socket))
      == ["@", "--to", "unix:/tmp/k", "focus-window", "--match", "id:3"])
  #expect(Terminals.kitty(values("KITTY_WINDOW_ID=3")) == nil)
  #expect(Terminals.kitty(values("KITTY_WINDOW_ID=3 or all", socket)) == nil)
  #expect(Terminals.kitty(values("KITTY_WINDOW_ID=3", "KITTY_LISTEN_ON=tcp:host:1")) == nil)
  let link = "warp://session/" + String(repeating: "a1", count: 16)
  #expect(Terminals.warp(values("WARP_FOCUS_URL=" + link))?.absoluteString == link)
  #expect(Terminals.warp(values("WARP_FOCUS_URL=" + link + "/x")) == nil)
  #expect(Terminals.warp(values("WARP_FOCUS_URL=https://session/x")) == nil)
}
