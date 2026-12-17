import AppKit

/// Yeşil top (koddan üretilen pixel art)
enum BallArt {
    static let grid = 11
    static let scale: CGFloat = 2
    static var size: CGFloat { CGFloat(grid) * scale }

    static let image: NSImage = {
        let n = grid
        var px = [UInt32](repeating: 0, count: n * n)
        let c = Double(n) / 2
        let greens: [UInt32] = [0x1F6B2A, 0x34A03C, 0x62CC5A, 0x9AE68A]
        for y in 0..<n {
            for x in 0..<n {
                let dx = Double(x) + 0.5 - c, dy = Double(y) + 0.5 - c
                let d = (dx * dx + dy * dy).squareRoot()
                guard d <= c - 0.1 else { continue }
                if d > c - 1.1 { px[y * n + x] = 0x1E120C; continue }
                // ışık sol üstten
                let l = -(dx * 0.6 + dy * 0.8) / c
                var col = l > 0.45 ? greens[3] : l > 0.0 ? greens[2] : l > -0.45 ? greens[1] : greens[0]
                // iki kıvrık beyaz dikiş
                let s1 = ((dx - 4.6) * (dx - 4.6) + (dy + 4.6) * (dy + 4.6)).squareRoot()
                let s2 = ((dx + 4.6) * (dx + 4.6) + (dy - 4.6) * (dy - 4.6)).squareRoot()
                if abs(s1 - 5.0) < 0.55 || abs(s2 - 5.0) < 0.55 { col = l > -0.3 ? 0xF7F7E6 : 0xCFCFB8 }
                px[y * n + x] = col
            }
        }
        return makeImage(px, w: n, h: n, scale: scale)
    }()
}

/// Piksel dizisinden keskin bir görüntü (0 = saydam)
func makeImage(_ px: [UInt32], w: Int, h: Int, scale: CGFloat) -> NSImage {
    var data = [UInt8](repeating: 0, count: w * h * 4)
    for i in 0..<(w * h) where px[i] != 0 {
        data[i * 4] = UInt8((px[i] >> 16) & 0xFF)
        data[i * 4 + 1] = UInt8((px[i] >> 8) & 0xFF)
        data[i * 4 + 2] = UInt8(px[i] & 0xFF)
        data[i * 4 + 3] = 255
    }
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    return NSImage(cgImage: ctx.makeImage()!, size: NSSize(width: CGFloat(w) * scale, height: CGFloat(h) * scale))
}

/// Topun fiziği. Konum = topun merkezi (CG koordinatları).
final class Ball {
    let world: World
    var x: CGFloat = 0, y: CGFloat = 0
    var vx: CGFloat = 0, vy: CGFloat = 0
    /// Ekranda mı (atılmadıysa yok)
    var exists = false
    /// Karamel ağzında taşıyor
    var carried = false
    /// Fareyle tutuluyor
    var held = false
    /// Üzerinde durduğu platform
    private(set) var platformID: Int?
    private var rideFrame: CGRect?
    /// Yeni atıldı (Karamel kovalasın)
    var onThrown: (() -> Void)?
    var spin: CGFloat = 0

    let r: CGFloat = BallArt.size / 2
    private let gravity: CGFloat = 1700

    init(world: World) { self.world = world }

    var resting: Bool { exists && !carried && !held && platformID != nil }
    /// Havada, yuvarlanıyor ya da fareyle tutuluyor
    var isMoving: Bool { exists && !carried && (held || platformID == nil || vx != 0) }
    /// Durduğu yüzeyin y'si (ayak hizası)
    var floorY: CGFloat { y + r }

    func throwFrom(_ p: CGPoint, velocity v: CGVector) {
        exists = true; carried = false; held = false
        x = p.x; y = p.y
        vx = max(-1800, min(1800, v.dx)); vy = max(-1800, min(1800, v.dy))
        platformID = nil; rideFrame = nil
        onThrown?()
    }

    /// Ekrandan kaldır
    func remove() {
        exists = false; carried = false; held = false
        vx = 0; vy = 0
        platformID = nil; rideFrame = nil
    }

    /// Ağızdan yere bırak
    func drop(at p: CGPoint, vx: CGFloat) {
        exists = true; carried = false; held = false
        x = p.x; y = p.y
        self.vx = vx; vy = -120
        platformID = nil; rideFrame = nil
    }

    func update(_ dt: Double) {
        guard exists, !carried, !held else { return }
        let d = CGFloat(min(dt, 0.05))
        if let pid = platformID {
            // yerde yuvarlanıyor / duruyor
            if !World.isGround(pid) {
                guard let f = world.window(pid) else { fall(); return }
                if let old = rideFrame { x += f.minX - old.minX }
                rideFrame = f
                y = f.minY - r
            } else if let g = world.ground(pid) {
                y = g.y - r
            }
            x += vx * d
            vx *= pow(0.25, d)
            if abs(vx) < 4 { vx = 0 }
            spin = (spin + vx * d / r).truncatingRemainder(dividingBy: 2 * .pi)
            bounceWalls()
            if world.segment(for: pid, at: x, tolerance: 0) == nil { fall() }
            return
        }
        let prevY = y
        vy = min(vy + gravity * d, 1800)
        x += vx * d
        y += vy * d
        spin = (spin + vx * d / r).truncatingRemainder(dividingBy: 2 * .pi)
        bounceWalls()
        let top = world.area(at: x, y: y).topY
        if y - r < top { y = top + r; vy = abs(vy) * 0.5 }
        guard vy > 0 else { return }
        let feet = y + r, prevFeet = prevY + r
        let hit = world.platforms
            .filter { prevFeet <= $0.y + 0.5 && feet >= $0.y && x >= $0.x0 && x <= $0.x1 }
            .min { $0.y < $1.y }
        let ground = world.area(at: x, y: y)
        if let p = hit {
            bounce(on: p.id, y: p.y)
        } else if feet >= ground.groundY {
            bounce(on: ground.groundID, y: ground.groundY)
        }
    }

    private func bounceWalls() {
        let b = world.bounds
        if x < b.minX + r { x = b.minX + r; vx = abs(vx) * 0.6 }
        if x > b.maxX - r { x = b.maxX - r; vx = -abs(vx) * 0.6 }
    }

    private func bounce(on id: Int, y py: CGFloat) {
        y = py - r
        if vy > 220 {
            vy = -vy * 0.55
            vx *= 0.85
        } else {
            vy = 0
            platformID = id
            rideFrame = World.isGround(id) ? nil : world.window(id)
        }
    }

    private func fall() {
        platformID = nil
        rideFrame = nil
    }
}

/// Topun ekrandaki küçük penceresi: tutup fırlatılabilir, tıklanınca zıplar.
final class BallController {
    let ball: Ball
    let panel: NSPanel
    private let view: BallView
    let pad: CGFloat = 6
    var primaryHeight: () -> CGFloat = { 0 }

    init(ball: Ball) {
        self.ball = ball
        let s = BallArt.size + pad * 2
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: s, height: s),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2)
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        view = BallView(frame: NSRect(x: 0, y: 0, width: s, height: s))
        view.controller = self
        panel.contentView = view
    }

    /// Karamel gizlenince top da gizlenir
    var suppressed = false

    func sync() {
        let show = ball.exists && !ball.carried && !suppressed
        if show != panel.isVisible { show ? panel.orderFrontRegardless() : panel.orderOut(nil) }
        guard show else { return }
        let s = panel.frame.width
        let origin = NSPoint(x: (ball.x - s / 2).rounded(), y: (primaryHeight() - ball.y - s / 2).rounded())
        if origin != panel.frame.origin { panel.setFrameOrigin(origin) }
        // yalnızca dönüş adımı değişince yeniden çiz
        let q = BallView.quarter(ball.spin)
        if q != view.drawnQuarter { view.needsDisplay = true }
    }
}

final class BallView: NSView {
    weak var controller: BallController?
    private var down: NSPoint?
    private var dragging = false
    private var last: (p: NSPoint, t: TimeInterval)?
    private var vel = CGVector.zero
    private(set) var drawnQuarter = -1

    /// dönüşü 90°'lik adımlarla göster (pikseller keskin kalsın)
    static func quarter(_ spin: CGFloat) -> Int {
        guard spin.isFinite else { return 0 }
        return (Int((spin / (.pi / 2)).rounded()) % 4 + 4) % 4
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let ball = controller?.ball else { return }
        NSGraphicsContext.current?.imageInterpolation = .none
        let img = BallArt.image
        let q = BallView.quarter(ball.spin)
        drawnQuarter = q
        NSGraphicsContext.saveGraphicsState()
        let t = NSAffineTransform()
        t.translateX(by: bounds.midX, yBy: bounds.midY)
        t.rotate(byDegrees: CGFloat(-90 * q))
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
        guard let c = controller, let s = down else { return }
        let m = NSEvent.mouseLocation
        if !dragging, hypot(m.x - s.x, m.y - s.y) > 3 { dragging = true; c.ball.held = true }
        guard dragging else { return }
        if let l = last, event.timestamp > l.t {
            let dt = event.timestamp - l.t
            let v = CGVector(dx: (m.x - l.p.x) / dt, dy: -(m.y - l.p.y) / dt)
            vel = CGVector(dx: vel.dx * 0.5 + v.dx * 0.5, dy: vel.dy * 0.5 + v.dy * 0.5)
        }
        last = (m, event.timestamp)
        c.ball.x = m.x
        c.ball.y = c.primaryHeight() - m.y
        c.sync()
    }

    override func mouseUp(with event: NSEvent) {
        guard let c = controller else { return }
        let b = c.ball
        if dragging {
            b.throwFrom(CGPoint(x: b.x, y: b.y), velocity: vel)
        } else {
            // tıklama: topa vur, zıplasın
            b.throwFrom(CGPoint(x: b.x, y: b.y - 2), velocity: CGVector(dx: .random(in: -420...420), dy: -720))
        }
        dragging = false
        down = nil
    }
}
