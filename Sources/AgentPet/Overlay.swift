import AppKit
import PetCore

@MainActor
final class PetView: NSView, NSViewToolTipOwner {
    let sprite = CALayer()
    let caption = NSTextField(labelWithString:"")
    var navigate: () -> Void = {}
    var moved: (CGPoint) -> Void = { _ in }
    var options: () -> NSMenu = { NSMenu() }
    var agent: Agent?
    var groupCount = 0
    var atlas: Atlas?
    private var start = CGPoint.zero, origin = CGPoint.zero
    private var dragging = false

    init() {
        super.init(frame:.zero)
        wantsLayer = true
        sprite.magnificationFilter = .nearest
        sprite.minificationFilter = .nearest
        sprite.contentsGravity = .resizeAspect
        layer?.addSublayer(sprite)
        caption.alignment = .center
        caption.font = .systemFont(ofSize:11,weight:.semibold)
        caption.textColor = .white
        caption.wantsLayer = true
        caption.layer?.cornerRadius = 9
        caption.layer?.masksToBounds = true
        addSubview(caption)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }
    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func accessibilityPerformPress() -> Bool { navigate(); return true }
    override func menu(for event:NSEvent) -> NSMenu? { options() }
    override func mouseDown(with event:NSEvent) {
        start = NSEvent.mouseLocation
        origin = window?.frame.origin ?? .zero
        dragging = false
    }
    override func mouseDragged(with event:NSEvent) {
        let point = NSEvent.mouseLocation
        let dx = point.x-start.x, dy = point.y-start.y
        if dragging || abs(dx)+abs(dy)>3 {
            dragging = true
            window?.setFrameOrigin(CGPoint(x:origin.x+dx,y:origin.y+dy))
        }
    }
    override func mouseUp(with event:NSEvent) {
        if dragging { moved(window?.frame.origin ?? origin) }
        else { navigate() }
    }
    @objc func view(_ view:NSView, stringForToolTip tag:NSView.ToolTipTag, point:NSPoint, userData:UnsafeMutableRawPointer?) -> String {
        guard let a = agent else { return "Resting · No agents detected" }
        let p = a.pane
        let seconds = Int(max(0,-a.since.timeIntervalSinceNow))
        let time = seconds < 60 ? "\(seconds)s" : "\(seconds/60)m"
        return [a.species.rawValue + " · " + (p.host.isEmpty ? "Local":p.host),
            a.project, "\(a.activity.label) · \(time)", "\(p.session.suffix(6)) / \(p.block.suffix(6))"].compactMap{$0}.joined(separator:"\n")
    }

    func configure(size: Int, labels: Bool, dim: Bool, position: CGPoint) {
        guard let window else { return }
        let state = agent?.activity ?? .idle
        let label = agent == nil ? "Resting" : state.label
        caption.stringValue = groupCount > 0 ? "\(groupCount) · "+label:label
        caption.layer?.backgroundColor = (state.priority == 5 ? NSColor(red:0.63,green:0.22,blue:0.12,alpha:0.97) :
            state == .failed ? .systemRed : NSColor(white:0.10,alpha:0.88)).cgColor
        setAccessibilityLabel((agent?.species.rawValue ?? "AgentPet")+" · "+caption.stringValue)
        caption.isHidden = !labels
        let offset:CGFloat = labels ? 20:0
        let side = CGFloat(size), width = max(side,labels ? 130:0)
        window.setFrame(CGRect(origin:position,size:CGSize(width:width,height:side+offset)),display:false)
        window.alphaValue = dim ? 0.72:1
        caption.frame = CGRect(x:(width-130)/2,y:0,width:130,height:18)
        sprite.frame = CGRect(x:(width-side)/2,y:offset,width:side,height:side)
        removeAllToolTips()
        addToolTip(bounds,owner:self,userData:nil)
    }

    func drawFrame(_ time: Date, frozen: Bool) {
        let activity = agent?.activity ?? .idle
        let frame = Motion.frame(activity,seconds:frozen ? 0:time.timeIntervalSince(agent?.since ?? .distantPast))
        guard let image = atlas?.frame(activity,frame) else { return }
        if sprite.contents as AnyObject? !== image { sprite.contents = image }
    }
}

@MainActor
final class Overlay {
    var appearance = Appearance()
    var placements = [String:Placement]()
    var atlases = [Character:Atlas]()
    var hidden = false
    var paused = false
    var save: () -> Void = {}
    var open: (Pane) -> Void = { _ in }
    var menu: (String) -> NSMenu = { _ in NSMenu() }
    private var panels = [String:NSPanel]()
    private var timer: Timer?
    private var current = [Agent]()
    private var views: [PetView] { panels.values.compactMap { $0.contentView as? PetView } }

    func update(_ agents: [Agent]) {
        current = agents
        refresh()
    }

    private func panel(_ key: String) -> NSPanel {
        if let panel = panels[key] { return panel }
        let panel = NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:true)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle,.stationary]
        panel.isReleasedWhenClosed = false
        let view = PetView()
        view.moved = { [weak self] point in
            guard let self else { return }
            self.placements[key,default:Placement()].origin = point
            self.refresh()
            self.save()
        }
        view.navigate = { [weak self,weak view] in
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
            if $0.activity.priority != $1.activity.priority { return $0.activity.priority > $1.activity.priority }
            return $0.pane.key < $1.pane.key
        }
        let compact = appearance.compact || ordered.count > 24
        var selected: [(String,Agent?)] = ordered.map { ($0.pane.key,$0) }
        if ordered.isEmpty { selected = [("rest",nil)] }
        else if compact { selected = [("group",ordered.first)] }
        else { selected.sort { $0.0 < $1.0 } }
        let keys = Set(selected.map(\.0))
        for (key,p) in panels where !keys.contains(key) {
            p.close()
            panels[key] = nil
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        var right = main.visibleFrame.maxX-18, bottom = main.visibleFrame.minY+12
        var line:CGFloat = 0
        for (key,agent) in selected {
            let p = panel(key)
            guard let view = p.contentView as? PetView else { continue }
            view.agent = agent
            view.groupCount = compact ? current.count:0
            let character = agent?.species == .codex ? appearance.codex:appearance.claude
            view.atlas = atlases[character]
            let location = placements[key]
            let size = location?.size ?? appearance.size
            let labels = appearance.captions || compact || (agent?.activity.priority ?? 0) >= 4
            let extent = CGSize(width:max(size,labels ? 130:0),height:size+(labels ? 20:0))
            if right-extent.width < main.visibleFrame.minX {
                right = main.visibleFrame.maxX-18
                bottom += line+6
                line = 0
            }
            right -= extent.width
            line = max(line,extent.height)
            let point = location?.origin ?? CGPoint(x:right,y:bottom)
            right -= 6
            let rect = CGRect(origin:point,size:extent)
            let screen = NSScreen.screens.max {
                $0.frame.intersection(rect).area < $1.frame.intersection(rect).area
            } ?? main
            let target = screen.frame.intersects(rect) ? screen:main
            view.configure(size:size,labels:labels,dim:appearance.dim,
                position:Placement.clamp(point,size:extent,screen:target.visibleFrame,snap:appearance.snap))
            if !p.isVisible { p.orderFrontRegardless() }
        }
        CATransaction.commit()
        let frozen = paused || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        render(frozen)
        if let seconds = Motion.interval(for:views.map{$0.agent?.activity ?? .idle},suspended:frozen) {
            let clock = Timer(timeInterval:seconds,repeats:true) { [weak self] _ in
                MainActor.assumeIsolated { self?.render(false) }
            }
            clock.tolerance = seconds*0.1
            RunLoop.main.add(clock,forMode:.common)
            timer = clock
        }
    }

    private func render(_ frozen: Bool) {
        let now = Date()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for view in views { view.drawFrame(now,frozen:frozen) }
        CATransaction.commit()
    }
}
private extension CGRect {
    var area: CGFloat { isNull ? 0 : width*height }
}
