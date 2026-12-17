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

/// Oyuncak türleri
enum ToyKind: String, CaseIterable {
    case ball, bone, rope, fox, treat

    var name: String {
        switch self {
        case .ball: return "Top"
        case .bone: return "Kemik"
        case .rope: return "Halat"
        case .fox: return "Tilki"
        case .treat: return "Ödül"
        }
    }
    /// Menüden atılabilen oyuncaklar (ödül ayrı)
    static let throwable: [ToyKind] = [.ball, .bone, .rope, .fox]
    /// Ağızdan tutup çekiştirilebilir mi
    var tuggable: Bool { self == .rope || self == .fox }
    var rolls: Bool { self == .ball }
    /// Zıplama: (en az bu hızla çarparsa sekmeye devam eder, sekme oranı)
    var bounce: (min: CGFloat, factor: CGFloat) {
        switch self {
        case .ball: return (220, 0.55)
        case .bone: return (420, 0.3)
        case .treat: return (520, 0.2)
        case .rope, .fox: return (480, 0.22)
        }
    }
}

/// Bir oyuncağın fiziği. Konum = oyuncağın merkezi (CG koordinatları).
final class Toy {
    let kind: ToyKind
    let world: World
    var x: CGFloat = 0, y: CGFloat = 0
    var vx: CGFloat = 0, vy: CGFloat = 0
    /// Ekranda mı (atılmadıysa yok)
    var exists = false
    /// Karamel ağzında taşıyor (ya da sarılıp yatıyor)
    var carried = false
    /// Fareyle tutuluyor
    var held = false
    /// Toprağa gömülü (kemik): yerinde bir tümsek görünür
    var buried = false
    /// Sağa mı bakıyor (çizim için)
    var facing: CGFloat = 1
    /// Üzerinde durduğu platform
    private(set) var platformID: Int?
    private var rideFrame: CGRect?
    /// Yeni atıldı (Karamel kovalasın)
    var onThrown: ((Toy) -> Void)?
    var spin: CGFloat = 0

    let size: NSSize
    var r: CGFloat { size.height / 2 }
    var halfW: CGFloat { size.width / 2 }
    private let gravity: CGFloat = 1700

    init(_ kind: ToyKind, world: World) {
        self.kind = kind
        self.world = world
        size = ToyArt.image(kind).size
    }

    var resting: Bool { exists && !carried && !held && !buried && platformID != nil }
    /// Havada, yuvarlanıyor ya da fareyle tutuluyor
    var isMoving: Bool { exists && !carried && !buried && (held || platformID == nil || vx != 0) }
    /// Görünür ve alınabilir
    var available: Bool { exists && !carried && !held && !buried }
    /// Durduğu yüzeyin y'si (ayak hizası)
    var floorY: CGFloat { y + r }
    var onWindow: Bool { exists && !carried && (platformID.map { !World.isGround($0) } ?? true) }

    func throwFrom(_ p: CGPoint, velocity v: CGVector) {
        exists = true; carried = false; held = false; buried = false
        x = p.x; y = p.y
        vx = max(-1800, min(1800, v.dx)); vy = max(-1800, min(1800, v.dy))
        if abs(vx) > 20 { facing = vx > 0 ? 1 : -1 }
        platformID = nil; rideFrame = nil
        onThrown?(self)
    }

    /// Ekrandan kaldır
    func remove() {
        exists = false; carried = false; held = false; buried = false
        vx = 0; vy = 0
        platformID = nil; rideFrame = nil
    }

    /// Ağızdan yere bırak
    func drop(at p: CGPoint, vx: CGFloat) {
        exists = true; carried = false; held = false; buried = false
        x = p.x; y = p.y
        self.vx = vx; vy = -120
        if abs(vx) > 1 { facing = vx > 0 ? 1 : -1 }
        platformID = nil; rideFrame = nil
    }

    /// Yere göm: px hizasında, zemini fy olan platformda
    func bury(at px: CGFloat, floor fy: CGFloat, platform pid: Int) {
        exists = true; carried = false; held = false; buried = true
        x = px; y = fy - r
        vx = 0; vy = 0
        platformID = pid; rideFrame = nil
    }

    /// Yerden çıkar
    func unbury() { buried = false }

    func update(_ dt: Double) {
        guard exists, !carried, !held, !buried else { return }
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
            vx *= pow(kind.rolls ? 0.25 : 0.01, d)
            if abs(vx) < 4 { vx = 0 }
            if kind.rolls { spin = (spin + vx * d / r).truncatingRemainder(dividingBy: 2 * .pi) }
            bounceWalls()
            if world.segment(for: pid, at: x, tolerance: 0) == nil { fall() }
            return
        }
        let prevY = y
        vy = min(vy + gravity * d, 1800)
        x += vx * d
        y += vy * d
        if kind.rolls { spin = (spin + vx * d / r).truncatingRemainder(dividingBy: 2 * .pi) }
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
        if x < b.minX + halfW { x = b.minX + halfW; vx = abs(vx) * 0.6 }
        if x > b.maxX - halfW { x = b.maxX - halfW; vx = -abs(vx) * 0.6 }
    }

    private func bounce(on id: Int, y py: CGFloat) {
        y = py - r
        let b = kind.bounce
        if vy > b.min {
            vy = -vy * b.factor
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
