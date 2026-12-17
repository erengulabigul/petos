import AppKit
import QuartzCore

// Yılbaşı süsleri: yatağın yanındaki çam ağacı ve masaüstüne yağan kar.

enum TreeArt {
    static let scale: CGFloat = 2
    static let gridW = 26, gridH = 38

    /// İki görüntü: ışıklar sırayla yanar
    static let frames: [NSImage] = [render(lit: 0), render(lit: 1)]
    static var size: NSSize { frames[0].size }

    private static func render(lit: Int) -> NSImage {
        var p = PixelPainter(gridW, gridH)
        let dark: UInt32 = 0x1F5A32, mid: UInt32 = 0x2E7D45, light: UInt32 = 0x47A45E
        // gövde
        for y in 32...35 { for x in 11...14 { p.set(x, y, x == 11 ? 0x5A331C : 0x7A4A28) } }
        // üç kat dal: alttan üste (üstteki alttakinin üstüne biner)
        let tiers: [(apex: Double, base: Double, half: Double)] = [(15, 33, 12.4), (9.5, 25, 9.8), (4.5, 17, 7.2)]
        for t in tiers {
            p.triangle((13, t.apex), (13 - t.half, t.base), (13 + t.half, t.base), mid)
            // sol kenar koyu, sağ üst açık
            for y in Int(t.apex)..<Int(t.base) {
                let f = (Double(y) + 0.5 - t.apex) / (t.base - t.apex)
                let x0 = Int((13 - t.half * f).rounded(.up)), x1 = Int((13 + t.half * f).rounded(.down)) - 1
                guard x0 <= x1 else { continue }
                p.set(x0, y, dark)
                if x1 - 1 > x0 { p.set(x1 - 1, y, light) }
                if y == Int(t.base) - 1 { for x in x0...x1 { p.set(x, y, dark) } }   // dal altı gölgesi
            }
        }
        // süs topları
        let balls: [(Int, Int, UInt32)] = [(10, 14, 0xE0484A), (16, 12, 0xF2C14E), (8, 21, 0x4A8FE8), (15, 20, 0xE0484A),
                                           (19, 23, 0xF2C14E), (6, 29, 0xF2C14E), (12, 27, 0x4A8FE8), (18, 30, 0xE0484A)]
        for (x, y, c) in balls { p.set(x, y, c) }
        // ışıklar: iki grup sırayla yanar
        let lights: [(Int, Int)] = [(13, 9), (11, 18), (17, 16), (9, 25), (14, 23), (20, 27), (7, 31), (16, 32), (11, 30)]
        for (i, (x, y)) in lights.enumerated() {
            let on = i % 2 == lit
            p.set(x, y, on ? 0xFFF2A8 : 0x8A7A3A)
        }
        // yıldız
        for (x, y) in [(13, 1), (12, 2), (13, 2), (14, 2), (13, 3), (11, 2), (15, 2), (12, 3), (14, 3)] {
            p.set(x, y, (x == 13 && y == 2) ? 0xFFFBE0 : 0xF5C843)
        }
        // altında küçük bir hediye paketi
        for y in 32...36 { for x in 17...22 { p.set(x, y, y == 32 ? 0xF07A80 : 0xC8323A) } }
        for y in 32...36 { p.set(19, y, 0xF6F8FB) }
        for x in 17...22 { p.set(x, 34, 0xF6F8FB) }
        p.set(18, 31, 0xF6F8FB); p.set(20, 31, 0xF6F8FB)
        p.outline()
        return p.image(scale: scale)
    }
}

/// Yatağın yanında duran çam ağacı. Tıklamaları geçirir.
final class TreeController {
    let panel: NSPanel
    private let view: TreeView
    private var twinkle: Timer?
    var shown = false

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
        view = TreeView(frame: NSRect(origin: .zero, size: size))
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

    func setShown(_ on: Bool) {
        guard on != shown else { return }
        shown = on
        if on {
            panel.orderFrontRegardless()
            let t = Timer(timeInterval: 0.8, repeats: true) { [weak self] _ in
                guard let self else { return }
                view.lit = 1 - view.lit
                view.needsDisplay = true
            }
            t.tolerance = 0.2
            RunLoop.main.add(t, forMode: .common)
            twinkle = t
        } else {
            panel.orderOut(nil)
            twinkle?.invalidate()
            twinkle = nil
        }
    }
}

final class TreeView: NSView {
    var lit = 0
    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.current?.imageInterpolation = .none
        TreeArt.frames[lit].draw(in: bounds)
    }
}

/// Masaüstüne yağan kar: her ekranda duvar kağıdının hemen üstünde, pencerelerin arkasında.
/// Animasyonu Core Animation yürütür (uygulamanın işlemcisini kullanmaz).
final class SnowController {
    private var windows: [NSWindow] = []
    private(set) var shown = false

    static let flake: CGImage = {
        var p = PixelPainter(5, 5)
        for (x, y) in [(2, 0), (2, 1), (0, 2), (1, 2), (2, 2), (3, 2), (4, 2), (2, 3), (2, 4)] { p.set(x, y, 0xFFFFFF) }
        p.set(1, 1, 0xDDEBFF); p.set(3, 3, 0xDDEBFF); p.set(3, 1, 0xDDEBFF); p.set(1, 3, 0xDDEBFF)
        var rect = NSRect(x: 0, y: 0, width: 5, height: 5)
        return p.image(scale: 1).cgImage(forProposedRect: &rect, context: nil, hints: nil)!
    }()

    func setShown(_ on: Bool) {
        guard on != shown else { return }
        shown = on
        on ? build() : tearDown()
    }

    /// Ekranlar değişince yeniden kur
    func rebuild() {
        guard shown else { return }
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
            c.contents = SnowController.flake
            c.magnificationFilter = CALayerContentsFilter.nearest.rawValue
            c.birthRate = Float(max(2, s.frame.width / 160))
            c.lifetime = Float(s.frame.height / 30) + 4
            c.velocity = 38
            c.velocityRange = 14
            c.emissionLongitude = -.pi / 2      // aşağı
            c.emissionRange = .pi / 10
            c.xAcceleration = 3
            c.scale = 1.6
            c.scaleRange = 0.8
            c.alphaRange = 0.4
            c.alphaSpeed = -0.01
            c.spin = 0.3
            c.spinRange = 0.6
            e.emitterCells = [c]
            v.layer?.addSublayer(e)
            w.contentView = v
            w.orderFrontRegardless()
            windows.append(w)
        }
    }
}
