import AppKit

/// Reçel'in görüntüsünü belirleyen her şey (değişmediyse yeniden çizilmez)
struct CatRenderKey: Equatable {
    var frame: CatFrame
    var facing: CGFloat
    var speech: String?
    var clip: NSRect?
    var hearts: [Int]
    var zz: Int
    var tufts: [Int]
    var treat: Int
    var overlay: [NSRect]
    var look: Int
}

final class CatView: NSView {
    weak var cat: Cat?
    var toCG: (NSPoint) -> CGPoint = { CGPoint(x: $0.x, y: $0.y) }
    /// Reçel'in bulunduğu ekranın bu görünümdeki kısmı (balon ekran dışına taşmasın)
    var screenClip: NSRect?
    /// Kedinin önüne çizilecekler (minderin ön kenarı, kabın önü): görünüm koordinatlarında
    var overlay: (() -> [(NSImage, NSRect)])?
    private var drawnKey: CatRenderKey?

    private var sleeping: Bool { cat?.asleep == true }

    func renderKey() -> CatRenderKey? {
        guard let cat else { return nil }
        return CatRenderKey(frame: cat.frame, facing: cat.facing, speech: cat.speech,
                            clip: cat.speech == nil ? nil : screenClip,
                            hearts: cat.hearts.map { Int($0.age * 30) },
                            zz: cat.speech == nil && sleeping ? Int(cat.anim * 8) : 0,
                            tufts: cat.tufts.map { Int($0.age * 30) },
                            treat: Int(cat.treatLeft * 3.99),
                            overlay: overlay?().map { $0.1 } ?? [],
                            look: CatArt.mess * 100 + (CatArt.collar.map { WearColor.allCases.firstIndex(of: $0)! + 1 } ?? 0))
    }

    func redrawIfNeeded() {
        if renderKey() != drawnKey { needsDisplay = true }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let cat else { return }
        drawnKey = renderKey()
        NSGraphicsContext.current?.imageInterpolation = .none
        let img = CatArt.image(cat.frame)
        let c = NSPoint(x: bounds.midX, y: bounds.midY)
        NSGraphicsContext.saveGraphicsState()
        let t = NSAffineTransform()
        t.translateX(by: c.x, yBy: c.y)
        if cat.facing < 0 { t.scaleX(by: -1, yBy: 1) }
        t.concat()
        img.draw(in: Sprites.rect(for: img))
        // balık ödülü: ağzının önünde, yedikçe küçülür
        let left = Int(cat.treatLeft * 3.99)
        if left > 0 { CatView.drawFish(left, at: NSPoint(x: 15, y: -(cat.bodyH / 2) + 1)) }
        NSGraphicsContext.restoreGraphicsState()
        for (img, r) in overlay?() ?? [] { img.draw(in: r) }

        // taranırken uçuşan tüyler
        for t in cat.tufts {
            let a = CGFloat(1 - t.age / 1.2)
            let p = NSPoint(x: (c.x + t.dx + CGFloat(t.age) * (t.dx > 0 ? 14 : -14)).rounded(),
                            y: (c.y - 4 + CGFloat(t.age) * 26).rounded())
            NSColor(srgbRed: 0.72, green: 0.71, blue: 0.78, alpha: a).setFill()
            NSRect(x: p.x, y: p.y - 2, width: 6, height: 2).fill()
            NSColor(white: 1, alpha: a).setFill()
            NSRect(x: p.x - 2, y: p.y, width: 10, height: 2).fill()
            NSRect(x: p.x, y: p.y + 2, width: 6, height: 2).fill()
            NSRect(x: p.x + 4, y: p.y + 4, width: 2, height: 2).fill()
        }

        for h in cat.hearts {
            let a = CGFloat(1 - max(0, h.age - 0.8) / 0.6)
            PetPaint.heart(at: NSPoint(x: c.x + h.dx, y: c.y + CGFloat(h.age) * 30), alpha: a)
        }
        let top = c.y + 14
        if let text = cat.speech {
            let area = (screenClip.map { $0.intersection(bounds) } ?? bounds).insetBy(dx: 2, dy: 2)
            PetPaint.bubble(text, bottom: top, centerX: c.x, side: c.x + 36, otherSide: c.x - 36, area: area)
        } else if sleeping {
            let phase = CGFloat(cat.anim.truncatingRemainder(dividingBy: 2.4) / 2.4)
            PetPaint.text("z", at: NSPoint(x: c.x + 10 + phase * 6, y: top - 14 + phase * 10), size: 10)
            PetPaint.text("Z", at: NSPoint(x: c.x + 20 + phase * 8, y: top - 4 + phase * 12), size: 13)
        }
    }

    /// Küçük balık ödülü (yedikçe Reçel'e yakın ucundan kısalır). p: balığın sol alt köşesi
    static func drawFish(_ left: Int, at p: NSPoint) {
        let rows = ["X.XXX..", "XXXXXX.", "X.XXXoX"]
        let cut = 7 - [0, 3, 5, 7][min(3, left)]
        let body = NSColor(srgbRed: 0.98, green: 0.62, blue: 0.36, alpha: 1)
        let dark = NSColor(srgbRed: 0.55, green: 0.27, blue: 0.12, alpha: 1)
        for (j, row) in rows.enumerated() {
            for (i, ch) in row.enumerated() where ch != "." && i >= cut {
                (ch == "o" ? dark : (j == 0 ? body.blended(withFraction: 0.3, of: .white)! : body)).setFill()
                NSRect(x: p.x + CGFloat(i) * 2, y: p.y + CGFloat(2 - j) * 2, width: 2, height: 2).fill()
            }
        }
    }

    // MARK: - Fare: tıkla = miyav, sürükle = kucağa al

    private var downPoint: NSPoint?
    private(set) var dragging = false
    private var lastDrag: (p: CGPoint, t: TimeInterval)?
    private var dragVel = CGVector.zero

    override func mouseDown(with event: NSEvent) {
        downPoint = NSEvent.mouseLocation
        dragging = false
        dragVel = .zero
        lastDrag = nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard let cat, let start = downPoint else { return }
        let m = NSEvent.mouseLocation
        let p = toCG(m)
        if !dragging, hypot(m.x - start.x, m.y - start.y) > 4 {
            dragging = true
            cat.grab()
        }
        guard dragging else { return }
        let now = event.timestamp
        if let last = lastDrag, now > last.t {
            let dt = now - last.t
            let v = CGVector(dx: (p.x - last.p.x) / dt, dy: (p.y - last.p.y) / dt)
            dragVel = CGVector(dx: dragVel.dx * 0.5 + v.dx * 0.5, dy: dragVel.dy * 0.5 + v.dy * 0.5)
        }
        lastDrag = (p, now)
        cat.hold(at: p)
    }

    override func mouseUp(with event: NSEvent) {
        guard let cat else { return }
        if dragging { cat.release(velocity: dragVel) } else { cat.poke() }
        dragging = false
        downPoint = nil
    }
}

/// Reçel'in penceresi: Karamel'inki gibi saydam, fareyi yalnızca kedinin üstündeyken yakalar
final class CatController {
    let cat: Cat
    let panel: NSPanel
    let view: CatView
    static let size = NSSize(width: 240, height: 170)
    private let primaryHeight: () -> CGFloat
    private(set) var shown = false

    init(cat: Cat, primaryHeight: @escaping () -> CGFloat) {
        self.cat = cat
        self.primaryHeight = primaryHeight
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: CatController.size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        view = CatView(frame: NSRect(origin: .zero, size: CatController.size))
        view.cat = cat
        let ph = primaryHeight
        view.toCG = { p in CGPoint(x: p.x, y: ph() - p.y) }
        panel.contentView = view
    }

    func show() {
        guard !shown else { return }
        shown = true
        sync(mouse: .zero)
        panel.orderFrontRegardless()
    }

    func hide() {
        guard shown else { return }
        shown = false
        panel.orderOut(nil)
    }

    /// Paneli kedinin yerine taşı, fareyi yakalayıp yakalamayacağına karar ver, gerekirse yeniden çiz
    func sync(mouse: CGPoint) {
        guard shown else { return }
        let c = cat.center
        let sz = CatController.size
        func half(_ v: CGFloat) -> CGFloat { (v * 2).rounded() / 2 }
        let origin = NSPoint(x: half(c.x - sz.width / 2), y: half(primaryHeight() - c.y - sz.height / 2))
        if origin != panel.frame.origin {
            panel.setFrameOrigin(origin)
            let p = NSPoint(x: c.x, y: primaryHeight() - c.y)
            if let s = NSScreen.screens.first(where: { $0.frame.contains(p) }) ?? NSScreen.screens.first {
                view.screenClip = NSRect(x: s.frame.minX - origin.x, y: s.frame.minY - origin.y,
                                         width: s.frame.width, height: s.visibleFrame.maxY - s.frame.minY)
            }
        }
        let hit = cat.hitBox.contains(mouse) && !NSEvent.modifierFlags.contains(.command)
        let ignore = !(hit || cat.state == .held)
        if panel.ignoresMouseEvents != ignore { panel.ignoresMouseEvents = ignore }
        view.redrawIfNeeded()
    }
}
