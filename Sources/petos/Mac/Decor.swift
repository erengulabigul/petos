import AppKit
import QuartzCore

// Süsler: yatağın yanındaki çam ağacı / kabak / çiçekler / pasta, masaüstüne yağan kar, doğum günü konfetisi.

/// Yatağın yanında duran süs (çam ağacı, kabak, çiçekler, pasta). Tıklamaları geçirir.
final class DecorController {
    let panel: NSPanel
    private let view: DecorView
    private var twinkle: Timer?
    private(set) var kind: DecorKind?
    var shown: Bool { kind != nil }

    init() {
        let size = TreeArt.size
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        view = DecorView(frame: NSRect(origin: .zero, size: size))
        panel.contentView = view
    }

    /// Yatağın soluna (sığmazsa sağına) yerleş
    func place(nextTo bed: NSRect) {
        let s = panel.frame.size
        let screen = NSScreen.screens.first { $0.frame.intersects(bed) }?.frame ?? bed
        var x = bed.minX - s.width + 4
        if x < screen.minX { x = bed.maxX - 4 }
        let o = NSPoint(x: x.rounded(), y: bed.minY.rounded())
        if panel.frame.origin != o { panel.setFrameOrigin(o) }
    }

    func show(_ k: DecorKind?) {
        guard k != kind else { return }
        kind = k
        twinkle?.invalidate()
        twinkle = nil
        guard let k else { panel.orderOut(nil); return }
        let frames = k.frames
        let size = frames[0].size
        panel.setContentSize(size)
        view.frame = NSRect(origin: .zero, size: size)
        view.frames = frames
        view.lit = 0
        view.needsDisplay = true
        panel.orderFrontRegardless()
        let t = Timer(timeInterval: k.interval, repeats: true) { [weak self] _ in
            guard let self else { return }
            view.lit = 1 - view.lit
            view.needsDisplay = true
        }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        twinkle = t
    }
}

final class DecorView: NSView {
    var lit = 0
    var frames: [NSImage] = []
    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.current?.imageInterpolation = .none
        guard frames.indices.contains(lit) else { return }
        frames[lit].draw(in: bounds)
    }
}

/// Doğum günü konfetisi: ekranın üstünden birkaç saniye yağar, pencerelerin önünde, tıklamaları geçirir
final class ConfettiController {
    private var window: NSWindow?

    static let pieces: [CGImage] = [0xE0484A, 0x4A8FE8, 0xF2C94E, 0x5CC46C, 0xE86A9A, 0xA070DC].map { c in
        var p = PixelPainter(3, 2)
        for x in 0..<3 { for y in 0..<2 { p.set(x, y, UInt32(c)) } }
        var rect = NSRect(x: 0, y: 0, width: 3, height: 2)
        return p.image(scale: 1).cgImage(forProposedRect: &rect, context: nil, hints: nil)!
    }

    /// Ekranın üstünden konfeti
    func burst(on screen: NSScreen) {
        window?.orderOut(nil)
        let f = screen.frame
        let w = NSWindow(contentRect: f, styleMask: [.borderless], backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.isReleasedWhenClosed = false
        w.level = .floating
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let v = NSView(frame: NSRect(origin: .zero, size: f.size))
        v.wantsLayer = true
        let e = CAEmitterLayer()
        e.frame = v.bounds
        e.emitterShape = .line
        e.emitterPosition = CGPoint(x: f.width / 2, y: f.height + 10)
        e.emitterSize = CGSize(width: f.width, height: 1)
        e.emitterCells = ConfettiController.pieces.map { img in
            let c = CAEmitterCell()
            c.contents = img
            c.magnificationFilter = CALayerContentsFilter.nearest.rawValue
            c.birthRate = Float(max(4, f.width / 90))
            c.lifetime = 7
            c.velocity = 160
            c.velocityRange = 80
            c.yAcceleration = -120
            c.emissionLongitude = -.pi / 2
            c.emissionRange = .pi / 5
            c.scale = 2.4
            c.scaleRange = 0.8
            c.spin = 3
            c.spinRange = 6
            return c
        }
        v.layer?.addSublayer(e)
        w.contentView = v
        w.orderFrontRegardless()
        window = w
        // 1,5 saniye yağdır, sonra düşenler bitince kapat
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { e.birthRate = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self, weak w] in
            w?.orderOut(nil)
            if self?.window === w { self?.window = nil }
        }
    }
}

/// Masaüstüne yağan şey
enum Precip { case snow, rain }

/// Masaüstüne yağan kar ya da yağmur: her ekranda duvar kağıdının hemen üstünde, pencerelerin arkasında.
/// Animasyonu Core Animation yürütür (uygulamanın işlemcisini kullanmaz).
final class SnowController {
    private var windows: [NSWindow] = []
    private(set) var kind: Precip?
    /// Kar yağıyor mu (fotoğrafın arka planı için)
    var shown: Bool { kind == .snow }

    static let drop: CGImage = {
        var p = PixelPainter(1, 5)
        for y in 0..<5 { p.set(0, y, y < 2 ? 0xC8E2FA : 0x8FBDEB) }
        var rect = NSRect(x: 0, y: 0, width: 1, height: 5)
        return p.image(scale: 1).cgImage(forProposedRect: &rect, context: nil, hints: nil)!
    }()

    static let flake: CGImage = {
        var p = PixelPainter(5, 5)
        for (x, y) in [(2, 0), (2, 1), (0, 2), (1, 2), (2, 2), (3, 2), (4, 2), (2, 3), (2, 4)] { p.set(x, y, 0xFFFFFF) }
        p.set(1, 1, 0xDDEBFF); p.set(3, 3, 0xDDEBFF); p.set(3, 1, 0xDDEBFF); p.set(1, 3, 0xDDEBFF)
        var rect = NSRect(x: 0, y: 0, width: 5, height: 5)
        return p.image(scale: 1).cgImage(forProposedRect: &rect, context: nil, hints: nil)!
    }()

    func show(_ k: Precip?) {
        guard k != kind else { return }
        tearDown()
        kind = k
        if k != nil { build() }
    }

    /// Ekranlar değişince yeniden kur
    func rebuild() {
        guard kind != nil else { return }
        tearDown()
        build()
    }

    private func tearDown() {
        for w in windows { w.orderOut(nil) }
        windows = []
    }

    private func build() {
        for s in NSScreen.screens {
            let w = NSWindow(contentRect: s.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            w.isOpaque = false
            w.backgroundColor = .clear
            w.hasShadow = false
            w.ignoresMouseEvents = true
            w.isReleasedWhenClosed = false
            w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)   // duvar kağıdının üstü
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            w.sharingType = .none
            let v = NSView(frame: NSRect(origin: .zero, size: s.frame.size))
            v.wantsLayer = true
            let e = CAEmitterLayer()
            e.frame = v.bounds
            e.emitterShape = .line
            e.emitterPosition = CGPoint(x: s.frame.width / 2, y: s.frame.height + 10)
            e.emitterSize = CGSize(width: s.frame.width * 1.2, height: 1)
            let c = CAEmitterCell()
            c.magnificationFilter = CALayerContentsFilter.nearest.rawValue
            c.emissionLongitude = -.pi / 2      // aşağı
            if kind == .rain {
                c.contents = SnowController.drop
                c.birthRate = Float(max(6, s.frame.width / 22))
                c.lifetime = Float(s.frame.height / 380) + 1
                c.velocity = 420
                c.velocityRange = 60
                c.emissionRange = .pi / 60
                c.scale = 2
                c.alphaRange = 0.35
                c.alphaSpeed = -0.05
            } else {
                c.contents = SnowController.flake
                c.birthRate = Float(max(2, s.frame.width / 160))
                c.lifetime = Float(s.frame.height / 30) + 4
                c.velocity = 38
                c.velocityRange = 14
                c.emissionRange = .pi / 10
                c.xAcceleration = 3
                c.scale = 1.6
                c.scaleRange = 0.8
                c.alphaRange = 0.4
                c.alphaSpeed = -0.01
                c.spin = 0.3
                c.spinRange = 0.6
            }
            e.emitterCells = [c]
            v.layer?.addSublayer(e)
            w.contentView = v
            w.orderFrontRegardless()
            windows.append(w)
        }
    }
}
