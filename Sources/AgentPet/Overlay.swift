import AppKit
import PetCore

@MainActor
final class PetView: NSView, NSViewToolTipOwner {
  let sprite = CALayer()
  let bubble = CAShapeLayer()
  let identity = CATextLayer()
  let caption = CATextLayer()
  private let font = NSFont.systemFont(ofSize: 11, weight: .semibold)
  private let nameFont = NSFont.systemFont(ofSize: 11, weight: .bold)
  var navigate: () -> Void = {}
  var moved: (CGPoint) -> Void = { _ in }
  var options: () -> NSMenu = { NSMenu() }
  var agent: Agent?
  var groupCount = 0
  var showPane = false
  var atlas: Atlas?
  private var start = CGPoint.zero, origin = CGPoint.zero
  private var dragging = false
  private var pressedPane: Pane?

  init() {
    super.init(frame: .zero)
    wantsLayer = true
    sprite.magnificationFilter = .nearest
    sprite.minificationFilter = .nearest
    sprite.contentsGravity = .resizeAspect
    layer?.addSublayer(sprite)
    let ink = NSColor(srgbRed: 0.14, green: 0.10, blue: 0.21, alpha: 1).cgColor
    bubble.strokeColor = ink
    bubble.lineWidth = 2
    layer?.addSublayer(bubble)
    for (text, face) in [(caption, font), (identity, nameFont)] {
      text.alignmentMode = .center
      text.fontSize = face.pointSize
      text.contentsScale = 2
      text.font = face
      text.foregroundColor = ink
      bubble.addSublayer(text)
    }
    caption.opacity = 0.82
    setAccessibilityElement(true)
    setAccessibilityRole(.button)
  }
  required init?(coder: NSCoder) { nil }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func accessibilityPerformPress() -> Bool {
    navigate()
    return true
  }
  override func menu(for event: NSEvent) -> NSMenu? { options() }
  override func mouseDown(with event: NSEvent) {
    pressedPane = agent?.pane
    start = NSEvent.mouseLocation
    origin = window?.frame.origin ?? .zero
    dragging = false
  }
  override func mouseDragged(with event: NSEvent) {
    let point = NSEvent.mouseLocation
    let dx = point.x - start.x
    let dy = point.y - start.y
    if dragging || abs(dx) + abs(dy) > 3 {
      dragging = true
      window?.setFrameOrigin(CGPoint(x: origin.x + dx, y: origin.y + dy))
    }
  }
  override func mouseUp(with event: NSEvent) {
    defer { pressedPane = nil }
    if dragging {
      moved(window?.frame.origin ?? origin)
    } else if let pressedPane, pressedPane == agent?.pane {
      navigate()
    }
  }
  @objc func view(
    _ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint,
    userData: UnsafeMutableRawPointer?
  ) -> String {
    guard let a = agent else { return "Resting · No agents detected" }
    let p = a.pane
    let seconds = Int(max(0, -a.since.timeIntervalSinceNow))
    let time = seconds < 60 ? "\(seconds)s" : "\(seconds/60)m"
    return [
      a.species.rawValue + " · " + p.source,
      a.project, "\(a.activity.label) · \(time)",
      p.host == Terminals.host
        ? "tty" + p.block : "\(p.session.suffix(6)) / \(p.block.suffix(6))",
    ].compactMap { $0 }.joined(separator: "\n")
  }

  static func extent(size: Int, labels: Bool, grouped: Bool) -> CGSize {
    CGSize(
      width: labels ? max(size, grouped ? 160 : 128) : size,
      height: size + (labels ? 48 : 0))
  }

  private func setBubble(
    _ name: String, _ title: String, state: Activity, above side: CGFloat,
    centeredAt center: CGFloat
  ) {
    let textWidth = max(
      (title as NSString).size(withAttributes: [.font: font]).width,
      (name as NSString).size(withAttributes: [.font: nameFont]).width)
    let width = max(52, ceil(textWidth / 2) * 2 + 26)
    let mid = width / 2
    bubble.frame = CGRect(x: center - mid, y: side, width: width, height: 48)
    let path = CGMutablePath()
    // Stepped cloud edges and a short tail stay on the same pixel grid as the sprite.
    let points: [(CGFloat, CGFloat)] = [
      (mid - 6, 8), (mid - 6, 5), (mid - 3, 5), (mid - 3, 2), (mid + 1, 2), (mid + 1, 5),
      (mid + 4, 5), (mid + 4, 8),
      (width - 8, 8), (width - 8, 10), (width - 4, 10), (width - 4, 14), (width - 2, 14),
      (width - 2, 36), (width - 4, 36), (width - 4, 40), (width - 8, 40), (width - 8, 42),
      (width - 16, 42), (width - 16, 44), (mid + 9, 44), (mid + 9, 46), (mid - 9, 46),
      (mid - 9, 44), (16, 44), (16, 42), (8, 42), (8, 40), (4, 40), (4, 36),
      (2, 36), (2, 14), (4, 14), (4, 10), (8, 10), (8, 8),
    ]
    path.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
    path.closeSubpath()
    bubble.path = path
    let tint: (CGFloat, CGFloat, CGFloat)
    switch state {
    case .failed: tint = (1, 0.78, 0.80)
    case .permission, .blocked, .question, .auth: tint = (1, 0.90, 0.62)
    case .completed: tint = (0.71, 1, 0.87)
    case .idle, .unknown, .disconnected: tint = (0.92, 0.90, 1)
    default: tint = (0.94, 0.99, 1)
    }
    bubble.fillColor = NSColor(srgbRed: tint.0, green: tint.1, blue: tint.2, alpha: 1).cgColor
    identity.frame = CGRect(x: 6, y: 25, width: width - 12, height: 16)
    identity.string = name
    caption.frame = CGRect(x: 6, y: 11, width: width - 12, height: 15)
    caption.string = title
  }

  func configure(size: Int, labels: Bool, dim: Bool, position: CGPoint) {
    guard let window else { return }
    let state = agent?.activity ?? .idle
    let label = agent == nil ? "Resting" : state.label
    var name = agent?.species.displayName ?? "AgentPet"
    if groupCount > 0 {
      name += " · \(groupCount) total"
    } else if showPane, let pane = agent?.pane {
      name += " · " + pane.block.suffix(4)
    }
    setAccessibilityLabel(name + " · " + label)
    let side = CGFloat(size)
    let extent = Self.extent(size: size, labels: labels, grouped: groupCount > 0)
    window.setFrame(CGRect(origin: position, size: extent), display: false)
    window.alphaValue = dim ? 0.72 : 1
    sprite.frame = CGRect(x: (extent.width - side) / 2, y: 0, width: side, height: side)
    bubble.isHidden = !labels
    if labels { setBubble(name, label, state: state, above: side, centeredAt: extent.width / 2) }
    removeAllToolTips()
    addToolTip(bounds, owner: self, userData: nil)
  }

  func drawFrame(_ time: Date, frozen: Bool) {
    let activity = agent?.activity ?? .idle
    let frame = Motion.frame(
      activity, seconds: frozen ? 0 : time.timeIntervalSince(agent?.since ?? .distantPast))
    guard let image = atlas?.frame(activity, frame) else { return }
    if sprite.contents as AnyObject? !== image { sprite.contents = image }
  }
}

@MainActor
final class Overlay {
  var appearance = Appearance()
  var placements = [String: Placement]()
  var atlases = [Character: Atlas]()
  // Decoded art is large, so load a sheet when a pet first needs it.
  var load: (Character) -> Atlas? = { _ in nil }
  var hidden = false
  var paused = false
  var save: () -> Void = {}
  var open: (Pane) -> Void = { _ in }
  var menu: (String) -> NSMenu = { _ in NSMenu() }
  private var panels = [String: NSPanel]()
  private var timer: Timer?
  private var current = [Agent]()
  private var views: [PetView] { panels.values.compactMap { $0.contentView as? PetView } }

  func update(_ agents: [Agent]) {
    current = agents
    refresh()
  }

  private func panel(_ key: String) -> NSPanel {
    if let panel = panels[key] { return panel }
    let panel = NSPanel(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: true)
    panel.backgroundColor = .clear
    panel.isOpaque = false
    panel.hasShadow = false
    panel.hidesOnDeactivate = false
    panel.level = .floating
    panel.collectionBehavior = [
      .canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary,
    ]
    panel.isReleasedWhenClosed = false
    let view = PetView()
    view.moved = { [weak self] point in
      guard let self else { return }
      self.placements[key, default: Placement()].origin = point
      self.refresh()
      self.save()
    }
    view.navigate = { [weak self, weak view] in
      if let pane = view?.agent?.pane { self?.open(pane) }
    }
    view.options = { [weak self] in self?.menu(key) ?? NSMenu() }
    panel.contentView = view
    panels[key] = panel
    return panel
  }

  func refresh() {
    timer?.invalidate()
    timer = nil
    guard !hidden, let main = NSScreen.screens.first else {
      for panel in panels.values { panel.orderOut(nil) }
      return
    }
    let ordered = current.sorted {
      if $0.activity.priority != $1.activity.priority {
        return $0.activity.priority > $1.activity.priority
      }
      return $0.pane.key < $1.pane.key
    }
    let side = CGFloat(
      ordered.map { placements[$0.pane.key]?.size ?? appearance.size }.max() ?? appearance.size)
    let cell = PetView.extent(size: Int(side), labels: true, grouped: false)
    let columns = max(1, Int((main.visibleFrame.width - 18) / (cell.width + 6)))
    let rows = max(1, Int((main.visibleFrame.height - 12) / (cell.height + 6)))
    let compact = appearance.compact || ordered.count > min(24, columns * rows)
    var selected: [(String, Agent?)] = ordered.map { ($0.pane.key, $0) }
    if ordered.isEmpty {
      selected = [("rest", nil)]
    } else if compact {
      selected = [("group", ordered.first)]
    } else {
      selected.sort { $0.0 < $1.0 }
    }
    let keys = Set(selected.map(\.0))
    let bySpecies = Dictionary(grouping: ordered, by: \.species)
    for (key, p) in panels where !keys.contains(key) {
      p.close()
      panels[key] = nil
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    var right = main.visibleFrame.maxX - 18
    var bottom = main.visibleFrame.minY + 12
    var line: CGFloat = 0
    for (key, agent) in selected {
      let p = panel(key)
      guard let view = p.contentView as? PetView else { continue }
      view.agent = agent
      view.showPane = agent.map { (bySpecies[$0.species]?.count ?? 0) > 1 } ?? false
      view.groupCount = compact ? current.count : 0
      let character = appearance[agent?.species ?? .claude]
      if atlases[character] == nil { atlases[character] = load(character) }
      view.atlas = atlases[character]
      let location = placements[key]
      let size = location?.size ?? appearance.size
      let labels = appearance.captions || compact || (agent?.activity.priority ?? 0) >= 4
      let extent = PetView.extent(size: size, labels: labels, grouped: view.groupCount > 0)
      if right - extent.width < main.visibleFrame.minX {
        right = main.visibleFrame.maxX - 18
        bottom += line + 6
        line = 0
      }
      right -= extent.width
      line = max(line, extent.height)
      let point = location?.origin ?? CGPoint(x: right, y: bottom)
      right -= 6
      let rect = CGRect(origin: point, size: extent)
      let screen =
        NSScreen.screens.max {
          $0.frame.intersection(rect).area < $1.frame.intersection(rect).area
        } ?? main
      let target = screen.frame.intersects(rect) ? screen : main
      view.configure(
        size: size, labels: labels, dim: appearance.dim,
        position: Placement.clamp(
          point, size: extent, screen: target.visibleFrame, snap: appearance.snap))
      if !p.isVisible { p.orderFrontRegardless() }
    }
    CATransaction.commit()
    let frozen = paused || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    render(frozen)
    if let seconds = Motion.interval(
      for: views.map { $0.agent?.activity ?? .idle }, suspended: frozen)
    {
      let clock = Timer(timeInterval: seconds, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated { self?.render(false) }
      }
      clock.tolerance = seconds * 0.1
      RunLoop.main.add(clock, forMode: .common)
      timer = clock
    }
  }

  private func render(_ frozen: Bool) {
    let now = Date()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for view in views { view.drawFrame(now, frozen: frozen) }
    CATransaction.commit()
  }
}
extension CGRect {
  fileprivate var area: CGFloat { isNull ? 0 : width * height }
}
