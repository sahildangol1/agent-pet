// Run through scripts/preview.sh so the very same NSView can be exercised offscreen.
import ImageIO

let application = NSApplication.shared
let width = 1200
let height = 400
let bitmap = CGContext(
  data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
bitmap.interpolationQuality = .none
bitmap.scaleBy(x: 2, y: 2)
let atlases = try Species.allCases.map {
  try Atlas(
    data: Data(contentsOf: URL(fileURLWithPath: "Art/" + Appearance()[$0].rawValue + ".png")))!
}
for (i, state) in [Activity.working, .permission, .completed, .idle].enumerated() {
  let panel = NSPanel(
    contentRect: .zero,
    styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
  panel.backgroundColor = .clear
  panel.isOpaque = false
  let view = PetView()
  panel.contentView = view
  view.agent = Agent(
    Pane(host: "", session: "session:test", block: i == 0 ? "block:52a3" : "block:8ec1"),
    Species.allCases[i],
    state)
  view.atlas = atlases[i]
  CATransaction.begin()
  CATransaction.setDisableActions(true)
  view.configure(size: 192, labels: false, dim: false, position: .zero)
  precondition(panel.frame.width == 192 && view.bubble.isHidden)
  for count in [0, 10, 2048] {
    view.groupCount = count
    view.showPane = true
    for size in Appearance.sizes {
      view.configure(size: size, labels: true, dim: false, position: .zero)
      precondition(view.bounds.contains(view.bubble.frame))
      precondition(view.bubble.frame.minY >= view.sprite.frame.maxY)
      precondition(view.bubble.frame.midX == view.sprite.frame.midX)
    }
  }
  view.groupCount = 0
  view.showPane = view.agent?.species == .claude
  view.configure(size: 128, labels: true, dim: false, position: .zero)
  precondition(
    (view.identity.string as? String)?.hasPrefix(view.agent!.species.displayName) == true)
  var clicks = 0
  view.navigate = { clicks += 1 }
  let point = CGPoint(x: 64, y: 64)
  func mouse(_ type: NSEvent.EventType) -> NSEvent {
    NSEvent.mouseEvent(
      with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: 0,
      context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
  }
  view.mouseDown(with: mouse(.leftMouseDown))
  view.mouseUp(with: mouse(.leftMouseUp))
  precondition(clicks == 1)
  precondition(panel.frame.size == CGSize(width: 128, height: 176) && !panel.canBecomeKey)
  view.drawFrame(view.agent!.since.addingTimeInterval(0.35), frozen: false)
  view.layoutSubtreeIfNeeded()
  view.layer?.displayIfNeeded()
  view.caption.displayIfNeeded()
  view.identity.displayIfNeeded()
  CATransaction.commit()
  bitmap.saveGState()
  bitmap.translateBy(x: CGFloat(11 + i * 150), y: 12)
  view.layer!.render(in: bitmap)
  bitmap.restoreGState()
}
let dest = CGImageDestinationCreateWithURL(
  URL(fileURLWithPath: "docs/panels.png") as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(dest, bitmap.makeImage()!, nil)
precondition(CGImageDestinationFinalize(dest))
