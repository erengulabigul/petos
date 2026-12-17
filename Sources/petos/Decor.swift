import AppKit
import QuartzCore

// Süsler: yatağın yanındaki çam ağacı / kabak / çiçekler / pasta, masaüstüne yağan kar, doğum günü konfetisi.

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

/// Yatağın yanında duran süs
enum DecorKind: Hashable {
    case tree       // yılbaşı
    case pumpkin    // Cadılar Bayramı
    case flowers    // bahar
    case cake       // doğum günü

    /// İki kare: ışıklar / mumlar yanıp söner, çiçekler sallanır
    var frames: [NSImage] {
        switch self {
        case .tree: return TreeArt.frames
        case .pumpkin: return DecorArt.pumpkin
        case .flowers: return DecorArt.flowers
        case .cake: return DecorArt.cake
        }
    }

    var interval: TimeInterval {
        switch self {
        case .tree: return 0.8
        case .pumpkin, .cake: return 0.35
        case .flowers: return 1.1
        }
    }
}

enum DecorArt {
    static let pumpkin: [NSImage] = [renderPumpkin(0), renderPumpkin(1)]
    static let flowers: [NSImage] = [renderFlowers(0), renderFlowers(1)]
    static let cake: [NSImage] = [renderCake(0), renderCake(1)]

    /// Oyulmuş kabak: içindeki mum titrer
    private static func renderPumpkin(_ k: Int) -> NSImage {
        var p = PixelPainter(24, 20)
        // dilimler: ortadaki öndeki, yanlardakiler biraz koyu
        p.ellipse(7, 12.5, 6.5, 6.5) { u, v in u < -0.5 ? 0xB0500E : 0xD86A18 }
        p.ellipse(17, 12.5, 6.5, 6.5) { u, v in u > 0.5 ? 0xB0500E : 0xD86A18 }
        p.ellipse(12, 12.5, 6.5, 7) { u, v in v < -0.6 ? 0xF4A040 : (u < -0.75 || u > 0.75 ? 0xC45E14 : 0xEC8424) }
        // sap ve yaprak
        for y in 3...6 { p.set(11, y, 0x5A7A2A); p.set(12, y, 0x3E5A1C) }
        p.set(13, 3, 0x5A7A2A); p.set(14, 2, 0x5A7A2A)
        for (x, y) in [(14, 5), (15, 5), (16, 4), (15, 4), (17, 4)] { p.set(x, y, 0x6E9A34) }
        // oyulmuş yüz: içi yanan mum ışığı
        let glow: UInt32 = k == 0 ? 0xFFD84A : 0xFFB02E
        let dark: UInt32 = 0x5A2A08
        for (x, y) in [(8, 10), (9, 10), (8, 9), (15, 10), (16, 10), (16, 9)] { p.set(x, y, glow) }
        p.set(9, 9, dark); p.set(15, 9, dark)
        p.set(12, 12, glow)
        for x in 7...17 { p.set(x, 15, glow) }
        for x in stride(from: 8, through: 16, by: 2) { p.set(x, 16, glow) }
        for x in stride(from: 7, through: 17, by: 3) { p.set(x, 14, glow) }
        p.outline()
        return p.image(scale: 2)
    }

    /// Saksıda çiçekler: hafifçe sallanır
    private static func renderFlowers(_ k: Int) -> NSImage {
        var p = PixelPainter(24, 24)
        // saksı
        for y in 15...22 {
            let inset = (y - 15) / 3
            for x in (5 + inset)...(18 - inset) { p.set(x, y, x <= 6 + inset ? 0x9A4A26 : (y == 15 ? 0xE08A5A : 0xC4683A)) }
        }
        for x in 4...19 { p.set(x, 14, 0xD07648); p.set(x, 15, 0xB85E34) }
        // saplar ve yapraklar
        let sway = k == 0 ? 0 : 1
        let stems: [(x: Int, top: Int, lean: Int)] = [(8, 6, -1), (12, 3, 0), (16, 7, 1)]
        for s in stems {
            for y in s.top...13 {
                let dx = (13 - y) * s.lean / 5 + ((13 - y) > 4 ? sway : 0)
                p.set(s.x + dx, y, 0x3E8A3A)
            }
        }
        for (x, y) in [(10, 11), (9, 10), (14, 10), (15, 9), (11, 8)] { p.set(x + (y < 10 ? sway : 0), y, 0x5CB04E) }
        // çiçekler
        let blossoms: [(Int, Int, UInt32, UInt32)] = [(7, 5, 0xE86A9A, 0xFCC4DA), (12 + sway, 2, 0xF2C94E, 0xFFF0A8),
                                                       (17 + sway, 6, 0xA070DC, 0xD8C0F6)]
        for (cx, cy, c, hi) in blossoms {
            for (dx, dy) in [(0, -1), (-1, 0), (1, 0), (0, 1), (-1, -1), (1, -1), (-1, 1), (1, 1)] where abs(dx) + abs(dy) < 2 || (dx + dy) % 2 == 0 {
                p.set(cx + dx, cy + dy, abs(dx) + abs(dy) == 2 ? c : hi)
            }
            p.set(cx, cy, 0xF6A23A)
        }
        p.outline()
        return p.image(scale: 2)
    }

    /// Doğum günü pastası: mumlar titrer
    private static func renderCake(_ k: Int) -> NSImage {
        var p = PixelPainter(24, 24)
        // tabak
        for x in 1...22 { p.set(x, 22, 0xDCE2EA) }
        for x in 3...20 { p.set(x, 23, 0xB8C0CC) }
        // pasta gövdesi: iki kat krem, arada çilek reçeli
        for y in 13...21 {
            for x in 3...20 {
                let c: UInt32 = y == 17 ? 0xE0484A : (x <= 4 ? 0xE8D0A8 : (x >= 19 ? 0xF0DCB8 : 0xFBEBCB))
                p.set(x, y, c)
            }
        }
        // pembe krema ve damlaları
        for x in 3...20 { p.set(x, 12, 0xF496BC); p.set(x, 13, 0xE06A9A) }
        for (x, l) in [(5, 2), (8, 1), (11, 3), (14, 1), (17, 2), (19, 1)] { for y in 14..<(14 + l) { p.set(x, y, 0xE06A9A) } }
        // renkli şekerler
        for (x, y, c) in [(6, 19, 0x4A8FE8), (10, 20, 0x5CC46C), (14, 19, 0xF2C94E), (18, 20, 0xA070DC), (8, 15, 0x4A8FE8),
                          (16, 15, 0x5CC46C)] as [(Int, Int, UInt32)] { p.set(x, y, c) }
        // mumlar
        for (i, x) in [7, 12, 17].enumerated() {
            for y in 7...11 { p.set(x, y, (y + i) % 2 == 0 ? 0xFFFFFF : [0x4A8FE8, 0xE0484A, 0x5CC46C][i]) }
            p.set(x, 6, 0x3A2A1A)
            let lean = (k + i) % 2 == 0 ? 0 : (i == 1 ? -1 : 1)
            p.set(x + lean, 4, 0xFFF2A8); p.set(x, 5, 0xF6A23A); p.set(x + lean, 3, 0xF6A23A)
        }
        p.outline()
        return p.image(scale: 2)
    }
}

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
