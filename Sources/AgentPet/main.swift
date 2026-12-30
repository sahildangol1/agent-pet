import AppKit
import PetCore
import ServiceManagement
import UniformTypeIdentifiers

@MainActor
private final class Action: NSObject {
  let perform: () -> Void
  init(_ perform: @escaping () -> Void) { self.perform = perform }
  @objc func invoke() { perform() }
}

@MainActor
extension NSMenu {
  @discardableResult
  fileprivate func entry(_ title: String, checked: Bool = false, run: (() -> Void)? = nil)
    -> NSMenuItem
  {
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    if let run {
      let action = Action(run)
      item.representedObject = action
      item.target = action
      item.action = #selector(Action.invoke)
    }
    item.state = checked ? .on : .off
    addItem(item)
    return item
  }
  fileprivate func section(_ title: String) -> NSMenu {
    let sub = NSMenu(title: title)
    entry(title).submenu = sub
    return sub
  }
}

@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
  private let monitor = Monitor()
  private let overlay = Overlay()
  private let defaults = UserDefaults.standard
  private var hosts: [String] = []
  private var item: NSStatusItem!
  private let folder = URL.applicationSupportDirectory.appending(
    path: "AgentPet", directoryHint: .isDirectory)
  private var lock: Int32 = -1
  private var settings: URL { folder.appending(path: "appearance.json") }

  func applicationDidFinishLaunching(_ notification: Notification) {
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      lock = Darwin.open(
        folder.appending(path: "instance").path, O_CREAT | O_RDWR | O_NOFOLLOW, 0o600)
      guard lock >= 0, flock(lock, LOCK_EX | LOCK_NB) == 0 else {
        NSApp.terminate(nil)
        return
      }
    } catch {
      warn("Unable to open AgentPet’s Application Support directory.")
      NSApp.terminate(nil)
      return
    }
    if let saved = try? Data(contentsOf: settings), let appearance = Appearance.load(saved) {
      overlay.appearance = appearance
    }
    hosts = Array((defaults.stringArray(forKey: "hosts") ?? []).filter(Rex.validHost).prefix(8))
    if let data = defaults.data(forKey: "placements"),
      let layout = try? JSONDecoder().decode([String: Placement].self, from: data)
    {
      overlay.placements = layout.filter { Appearance.sizes.contains($0.value.size ?? 128) }
    }
    overlay.hidden = defaults.bool(forKey: "hidden")
    overlay.load = { [weak self] name in
      if name == .custom { return self?.overlay.appearance.pack.flatMap(Atlas.init(data:)) }
      return Bundle.main.url(forResource: name.rawValue, withExtension: "png")
        .flatMap { try? Data(contentsOf: $0) }.flatMap(Atlas.init(data:))
    }
    // The signature covers the sheets, so checking that they exist is enough here.
    guard
      Character.allCases.allSatisfy({
        $0 == .custom || Bundle.main.url(forResource: $0.rawValue, withExtension: "png") != nil
      })
    else {
      warn("Missing art. Reinstall AgentPet.app.")
      NSApp.terminate(nil)
      return
    }
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = NSImage(
      systemSymbolName: "pawprint.fill", accessibilityDescription: "AgentPet")
    item.button?.toolTip = "AgentPet"
    let menu = NSMenu()
    menu.delegate = self
    item.menu = menu
    overlay.open = { [weak self] pane in self?.navigate(pane) }
    overlay.menu = { [weak self] key in self?.petMenu(key) ?? NSMenu() }
    overlay.save = { [weak self] in self?.saveLayout() }
    monitor.changed = { [weak self] in
      guard let self else { return }
      self.overlay.update(self.monitor.agents)
    }
    let workspace = NSWorkspace.shared.notificationCenter
    workspace.addObserver(
      self, selector: #selector(sleep), name: NSWorkspace.willSleepNotification, object: nil)
    workspace.addObserver(
      self, selector: #selector(restart), name: NSWorkspace.didWakeNotification, object: nil)
    // Nobody sees the pets on a sleeping display, so stop drawing but keep tracking.
    workspace.addObserver(
      self, selector: #selector(screensSlept), name: NSWorkspace.screensDidSleepNotification,
      object: nil)
    workspace.addObserver(
      self, selector: #selector(screensWoke), name: NSWorkspace.screensDidWakeNotification,
      object: nil)
    workspace.addObserver(
      self, selector: #selector(display),
      name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(display), name: NSApplication.didChangeScreenParametersNotification,
      object: nil)
    restart()
  }

  func applicationWillTerminate(_ notification: Notification) {
    overlay.hidden = true
    monitor.stop()
  }
  @objc private func sleep() {
    overlay.hidden = true
    monitor.stop()
  }
  @objc private func restart() {
    overlay.hidden = defaults.bool(forKey: "hidden")
    monitor.start(hosts)
  }
  @objc private func display() { overlay.refresh() }
  @objc private func screensSlept() {
    overlay.hidden = true
    overlay.refresh()
  }
  @objc private func screensWoke() {
    overlay.hidden = defaults.bool(forKey: "hidden")
    overlay.refresh()
  }

  private func navigate(_ pane: Pane) {
    monitor.navigate(pane) { [weak self] reason in self?.warn("Couldn’t open the agent. \(reason)")
    }
  }
  private func warn(_ message: String) {
    let alert = NSAlert()
    alert.messageText = message
    alert.runModal()
  }
  private func saveLayout() {
    if overlay.placements.count > 256 {
      let active = Set(monitor.agents.map(\.pane.key) + ["rest", "group"])
      overlay.placements = overlay.placements.filter { active.contains($0.key) }
    }
    defaults.set(try? JSONEncoder().encode(overlay.placements), forKey: "placements")
  }
  private func edit(_ change: (inout Appearance) -> Void) {
    var next = overlay.appearance
    change(&next)
    do {
      try JSONEncoder().encode(next).write(to: settings, options: .atomic)
      if next.pack != overlay.appearance.pack {
        overlay.atlases[.custom] = nil
      }
      overlay.appearance = next
      overlay.refresh()
    } catch { warn("Couldn’t save appearance.") }
  }

  private func petMenu(_ key: String) -> NSMenu {
    let menu = NSMenu()
    let size = overlay.placements[key]?.size
    menu.entry("Use global size", checked: size == nil) { [self] in
      overlay.placements[key]?.size = nil
      saveLayout()
      overlay.refresh()
    }
    for value in Appearance.sizes {
      menu.entry("\(value) pt", checked: size == value) { [self] in
        overlay.placements[key, default: Placement()].size = value
        saveLayout()
        overlay.refresh()
      }
    }
    return menu
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    let a = overlay.appearance
    for (host, state) in monitor.statuses.sorted(by: { $0.key < $1.key }) {
      menu.entry((host.isEmpty ? "Local" : host) + " · " + state)
    }
    if !monitor.agents.isEmpty {
      let list = menu.section("Agents (\(monitor.agents.count))")
      for agent in monitor.agents.sorted(by: { $0.activity.priority > $1.activity.priority }) {
        let p = agent.pane
        let title = [
          agent.species.rawValue, agent.project, p.host.isEmpty ? nil : p.source,
          String(p.block.suffix(6)), agent.activity.label,
        ].compactMap { $0 }.joined(separator: " · ")
        list.entry(title) { [self] in navigate(p) }
      }
    }
    menu.addItem(.separator())
    menu.entry(overlay.hidden ? "Show pets" : "Hide pets") { [self] in
      overlay.hidden.toggle()
      defaults.set(overlay.hidden, forKey: "hidden")
      overlay.refresh()
    }
    menu.entry(overlay.paused ? "Resume motion" : "Pause motion") { [self] in
      overlay.paused.toggle()
      overlay.refresh()
    }
    menu.entry("Compact summary", checked: a.compact) { [self] in edit { $0.compact.toggle() } }
    let size = menu.section("Global size")
    for value in Appearance.sizes {
      size.entry("\(value) pt", checked: value == a.size) { [self] in edit { $0.size = value } }
    }
    let looks = menu.section("Appearance")
    looks.entry("Activity labels", checked: a.captions) { [self] in edit { $0.captions.toggle() } }
    looks.entry("Translucent", checked: a.dim) { [self] in edit { $0.dim.toggle() } }
    looks.entry("Snap to edges", checked: a.snap) { [self] in edit { $0.snap.toggle() } }
    for species in Species.allCases {
      let pets = looks.section(species.rawValue)
      for character in Character.allCases where character != .custom || a.pack != nil {
        pets.entry(
          character.rawValue, checked: a[species] == character
        ) { [self] in
          edit { $0[species] = character }
        }
      }
    }
    looks.entry("Load custom atlas…") { [self] in load(true) }
    if a.pack != nil {
      looks.entry("Remove custom atlas") { [self] in
        edit {
          $0.pack = nil
          for species in Species.allCases where $0[species] == .custom {
            $0[species] = Appearance()[species]
          }
        }
      }
    }
    looks.entry("Export appearance…") { [self] in
      let panel = NSSavePanel()
      panel.nameFieldStringValue = "AgentPet.json"
      panel.allowedContentTypes = [.json]
      if panel.runModal() == .OK, let url = panel.url {
        do { try JSONEncoder().encode(a).write(to: url, options: .atomic) } catch {
          warn("Export failed.")
        }
      }
    }
    looks.entry("Import appearance…") { [self] in load(false) }
    menu.entry("Reset layout") { [self] in
      overlay.placements.removeAll()
      saveLayout()
      overlay.refresh()
    }
    let servers = menu.section("Rex hosts")
    servers.entry("Local · always monitored")
    for host in hosts {
      servers.entry("Stop monitoring " + host) { [self] in
        hosts.removeAll { $0 == host }
        defaults.set(hosts, forKey: "hosts")
        restart()
      }
    }
    if hosts.count < 8 { servers.entry("Add remote host…") { [self] in addHost() } }
    servers.entry("Reconnect") { [self] in restart() }
    menu.addItem(.separator())
    let login = SMAppService.mainApp
    menu.entry("Launch at login", checked: login.status == .enabled) { [self] in
      do {
        switch login.status {
        case .enabled: try login.unregister()
        case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
        default:
          try login.register()
          if login.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        }
      } catch {
        warn("Couldn’t update login items. Install in Applications and check System Settings.")
      }
    }
    menu.entry("Quit AgentPet") { NSApp.terminate(nil) }
  }

  private func load(_ atlas: Bool) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = atlas ? [.png, .webP] : [.json]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    guard let length = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
      length <= 6_000_000,
      let data = try? Data(contentsOf: url)
    else {
      warn("File unavailable or too large.")
      return
    }
    if atlas, Atlas(data: data) != nil {
      edit { $0.pack = data }
    } else if !atlas, let next = Appearance.load(data) {
      edit { $0 = next }
    } else {
      warn("Unsupported file. Check the atlas dimensions or appearance format.")
    }
  }

  private func addHost() {
    let alert = NSAlert()
    alert.messageText = "Monitor a configured Rex host"
    alert.informativeText =
      "Enter a trusted label from rex hosts. This enables outbound connections through Rex."
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
    alert.accessoryView = field
    alert.addButton(withTitle: "Connect")
    alert.addButton(withTitle: "Cancel")
    alert.window.initialFirstResponder = field
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    let host = field.stringValue
    guard Rex.validHost(host), !hosts.contains(host) else {
      warn("Invalid or duplicate host label.")
      return
    }
    hosts.append(host)
    defaults.set(hosts, forKey: "hosts")
    restart()
  }
}

if CommandLine.arguments.dropFirst().first == "--unregister-login" {
  let service = SMAppService.mainApp
  if service.status == .enabled || service.status == .requiresApproval { try service.unregister() }
  exit(0)
}

let application = NSApplication.shared
let delegate = App()
application.setActivationPolicy(.accessory)
application.delegate = delegate
application.run()
