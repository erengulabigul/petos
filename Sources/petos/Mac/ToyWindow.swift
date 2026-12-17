import AppKit


/// Bir oyuncağın ekrandaki küçük penceresi: tutup fırlatılabilir, tıklanınca zıplar.
final class ToyController {
    let toy: Toy
    let panel: NSPanel
    private let view: ToyView
    let pad: CGFloat = 6
    var primaryHeight: () -> CGFloat = { 0 }
    /// Karamel gizlenince oyuncaklar da gizlenir
    var suppressed = false

    init(toy: Toy) {
        self.toy = toy
        let w = max(toy.size.width, ToyArt.mound.size.width) + pad * 2
        let h = max(toy.size.height, ToyArt.mound.size.height) + pad * 2
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: w, height: h),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2)
        panel.hidesOnDeactivate = false
        view = ToyView(frame: NSRect(x: 0, y: 0, width: w, height: h))
        view.controller = self
        panel.contentView = view
    }

    func sync() {
        let show = toy.exists && !toy.carried && !suppressed
        if show != panel.isVisible { show ? panel.orderFrontRegardless() : panel.orderOut(nil) }
        guard show else { return }
        let s = panel.frame.size
        // gömülüyken tümsek zemine oturur
        let cy = toy.buried ? toy.floorY - ToyArt.mound.size.height / 2 : toy.y
        let origin = NSPoint(x: (toy.x - s.width / 2).rounded(), y: (primaryHeight() - cy - s.height / 2).rounded())
        if origin != panel.frame.origin { panel.setFrameOrigin(origin) }
        if view.drawnState != view.state() { view.needsDisplay = true }
    }
}

final class ToyView: NSView {
    weak var controller: ToyController?
    private var down: NSPoint?
    private var dragging = false
    private var last: (p: NSPoint, t: TimeInterval)?
    private var vel = CGVector.zero
    fileprivate var drawnState: [Int] = []

    /// dönüşü 90°'lik adımlarla göster (pikseller keskin kalsın)
    static func quarter(_ spin: CGFloat) -> Int {
        guard spin.isFinite else { return 0 }
        return (Int((spin / (.pi / 2)).rounded()) % 4 + 4) % 4
    }

    fileprivate func state() -> [Int] {
        guard let t = controller?.toy else { return [] }
        return [ToyView.quarter(t.spin), t.facing > 0 ? 1 : 0, t.buried ? 1 : 0]
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let toy = controller?.toy else { return }
        drawnState = state()
        NSGraphicsContext.current?.imageInterpolation = .none
        let img = toy.buried ? ToyArt.mound : ToyArt.image(toy.kind)
        NSGraphicsContext.saveGraphicsState()
        let t = NSAffineTransform()
        t.translateX(by: bounds.midX, yBy: toy.buried ? img.size.height / 2 + 2 : bounds.midY)
        if toy.kind.rolls && !toy.buried {
            t.rotate(byDegrees: CGFloat(-90 * ToyView.quarter(toy.spin)))
        } else if toy.facing < 0 {
            t.scaleX(by: -1, yBy: 1)
        }
        t.concat()
        img.draw(in: NSRect(x: -img.size.width / 2, y: -img.size.height / 2, width: img.size.width, height: img.size.height))
        NSGraphicsContext.restoreGraphicsState()
    }

    override func mouseDown(with event: NSEvent) {
        down = NSEvent.mouseLocation
        dragging = false
        vel = .zero
        last = nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard let c = controller, let s = down, !c.toy.buried else { return }
        let m = NSEvent.mouseLocation
        if !dragging, hypot(m.x - s.x, m.y - s.y) > 3 { dragging = true; c.toy.held = true }
        guard dragging else { return }
        if let l = last, event.timestamp > l.t {
            let dt = event.timestamp - l.t
            let v = CGVector(dx: (m.x - l.p.x) / dt, dy: -(m.y - l.p.y) / dt)
            vel = CGVector(dx: vel.dx * 0.5 + v.dx * 0.5, dy: vel.dy * 0.5 + v.dy * 0.5)
        }
        last = (m, event.timestamp)
        c.toy.x = m.x
        c.toy.y = c.primaryHeight() - m.y
        c.sync()
    }

    override func mouseUp(with event: NSEvent) {
        guard let c = controller else { return }
        let t = c.toy
        if dragging {
            t.throwFrom(CGPoint(x: t.x, y: t.y), velocity: vel)
        } else if t.buried {
            // tümseğe tıklama: kemiği çıkar, havaya fırlat
            t.throwFrom(CGPoint(x: t.x, y: t.floorY - t.r - 4), velocity: CGVector(dx: .random(in: -120...120), dy: -520))
        } else {
            // tıklama: vur, zıplasın
            let up: CGFloat = t.kind == .ball ? -720 : -480
            t.throwFrom(CGPoint(x: t.x, y: t.y - 2), velocity: CGVector(dx: .random(in: -420...420), dy: up))
        }
        dragging = false
        down = nil
    }
}
