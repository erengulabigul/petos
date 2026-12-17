import AppKit

// Lazer noktası: imlecin ucunda kırmızı bir nokta. Karamel kovalar, üstüne atlar, ama hiç yakalayamaz:
// atladığı anda nokta kaçar.

extension Dog {
    /// Bu kadar oynayınca yorulur
    static let laserPlayTime = 45.0

    /// Lazerin ekrandaki yeri (CG): imleç + kaçarken kayma
    var laserPoint: CGPoint {
        let c = cursor()
        return CGPoint(x: c.x + laserOffset.dx, y: c.y + laserOffset.dy)
    }

    /// Menüden: lazer açıldı
    func startLaser() {
        lastAttention = clock
        if state == .inBed {
            leaveBed()
            vx = facing * 140; vy = -480
            state = .airborne
        }
        switch state {
        case .held, .eating, .snacking, .digging:
            say("Biraz sonra!", for: 1.4)
            return
        case .tugging:
            endTug(dogKeeps: true)
        default:
            break
        }
        if carriedToy != nil { dropToy() }
        stayUntil = -1
        laserOn = true
        laserOffset = .zero
        laserPounces = 0
        diary.add(\.plays)
        say(["Kırmızı nokta!!", "O ne?! Yakalayacağım!", "Hav! Nokta!"].randomElement()!, for: 1.6)
        onBark?(.double)
        setGoal(.laser)
    }

    /// Menüden kapatıldı
    func stopLaser() {
        guard laserOn else { return }
        laserOn = false
        if goal == .laser { endGoal() }
        say(["Nereye gitti?", "Kayboldu!"].randomElement()!, for: 1.6)
    }

    /// Her karede: kaçan nokta yavaşça imlece geri döner; başka bir şeye geçtiyse lazer kapanır
    func updateLaser(_ dt: Double) {
        guard laserOn else { return }
        let f = CGFloat(exp(-dt * 2.2))
        laserOffset = CGVector(dx: laserOffset.dx * f, dy: laserOffset.dy * f)
        if goal != .laser, state != .airborne { laserOn = false }
    }

    /// Noktanın yanına vardı: üstüne atlar, nokta kaçar
    func pounceLaser() {
        let p = laserPoint
        let dir: CGFloat = p.x >= x ? 1 : -1
        facing = dir
        laserPounces += 1
        needs.cheer(0.02)
        lastAttention = clock
        // nokta Karamel'in atladığı yönde ileri ya da geriye kaçar
        let away: CGFloat = Bool.random() ? dir : -dir
        laserOffset = CGVector(dx: away * .random(in: 110...190), dy: .random(in: -50...10))
        if laserPounces % 3 == 1 {
            say(["Hap!", "Kaçtı!", "Neredee?!", "Bu sefer!"].randomElement()!, for: 1.1)
            onBark?(.small)
        }
        let height = max(0, y - p.y)
        plan = nil; running = false
        vx = dir * 150
        vy = -min(720, max(380, (2 * gravity * (height + 20)).squareRoot()))
        state = .airborne
        platformID = nil
        rideFrame = nil
    }

    /// Oynamaktan yoruldu
    func laserTired() {
        laserOn = false
        needs.cheer(0.1)
        say(["Yoruldum! Hiç yakalayamadım 😅", "Hah hah... çok hızlıydı!", "Bir dahakine yakalarım!"].randomElement()!, for: 2.6)
        onBark?(.small)
    }
}

/// İmlecin ucundaki kırmızı nokta (her şeyin önünde, tıklamaları geçirir)
final class LaserController {
    let panel: NSPanel
    private let size = NSSize(width: 22, height: 22)
    private(set) var shown = false

    init() {
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.contentView = LaserView(frame: NSRect(origin: .zero, size: size))
    }

    /// p: noktanın yeri (Cocoa ekran koordinatı)
    func show(at p: NSPoint) {
        let o = NSPoint(x: (p.x - size.width / 2).rounded(), y: (p.y - size.height / 2).rounded())
        if panel.frame.origin != o { panel.setFrameOrigin(o) }
        if !shown { shown = true; panel.orderFrontRegardless() }
    }

    func hide() {
        guard shown else { return }
        shown = false
        panel.orderOut(nil)
    }
}

final class LaserView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let c = NSPoint(x: bounds.midX, y: bounds.midY)
        for (r, a) in [(10.0, 0.12), (7.0, 0.25), (5.0, 0.5)] as [(CGFloat, CGFloat)] {
            NSColor(srgbRed: 1, green: 0.1, blue: 0.1, alpha: a).setFill()
            NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)).fill()
        }
        NSColor(srgbRed: 1, green: 0.15, blue: 0.12, alpha: 1).setFill()
        NSRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6).fill()
        NSColor(srgbRed: 1, green: 0.75, blue: 0.7, alpha: 1).setFill()
        NSRect(x: c.x - 1, y: c.y - 1, width: 2, height: 2).fill()
    }
}
