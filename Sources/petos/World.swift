import AppKit
import CoreGraphics

/// Köpeğin üzerinde durabileceği yatay bir kenar (CG koordinatları: sol-üst köken, y aşağı doğru artar).
struct Platform {
    let id: Int          // pencere numarası; zeminler negatif (her ekranın kendi zemini var)
    var x0: CGFloat
    var x1: CGFloat
    var y: CGFloat
}

/// Bir ekranın köpek için önemli kısımları (CG koordinatları)
struct ScreenArea {
    let groundID: Int
    let frame: CGRect
    let groundY: CGFloat     // Dock'un üstü
    let topY: CGFloat        // menü çubuğunun altı
}

/// Ekrandaki pencereleri okur ve onlardan platformlar üretir.
final class World {
    static let groundID = -1
    static func isGround(_ id: Int) -> Bool { id < 0 }

    private(set) var windows: [Int: CGRect] = [:]
    private(set) var platforms: [Platform] = []
    private(set) var screens: [ScreenArea] = []
    /// Ana ekran
    private(set) var screen = CGRect.zero
    /// Bütün ekranları kapsayan dikdörtgen
    private(set) var bounds = CGRect.zero
    private(set) var groundY: CGFloat = 0
    private(set) var topLimit: CGFloat = 0
    private(set) var primaryHeight: CGFloat = 0
    /// Ekranda bir bildirim görünüyor mu
    private(set) var notificationVisible = false

    /// Bir kenarın üstünde köpeğin sığması için gereken boşluk.
    var clearance: CGFloat = 50
    private let myPID = Int(ProcessInfo.processInfo.processIdentifier)

    func window(_ id: Int) -> CGRect? { windows[id] }

    func segment(for id: Int, at x: CGFloat, tolerance: CGFloat = 6) -> Platform? {
        platforms.first { $0.id == id && x >= $0.x0 - tolerance && x <= $0.x1 + tolerance }
    }

    func ground(_ id: Int) -> Platform? {
        guard let s = screens.first(where: { $0.groundID == id }) else { return nil }
        return Platform(id: id, x0: s.frame.minX, x1: s.frame.maxX, y: s.groundY)
    }

    /// x'in bulunduğu (yoksa en yakın) ekran
    func area(at x: CGFloat, y: CGFloat? = nil) -> ScreenArea {
        let cands = screens.filter { x >= $0.frame.minX && x < $0.frame.maxX }
        if let y, let s = cands.first(where: { y >= $0.frame.minY - 60 && y <= $0.frame.maxY + 60 }) { return s }
        if let s = cands.first { return s }
        return screens.min { dist(x, $0.frame) < dist(x, $1.frame) }
            ?? ScreenArea(groundID: World.groundID, frame: screen, groundY: groundY, topY: topLimit)
    }

    private func dist(_ x: CGFloat, _ r: CGRect) -> CGFloat { x < r.minX ? r.minX - x : (x > r.maxX ? x - r.maxX : 0) }

    /// Bir noktanın altındaki (ya da üstünde durduğu) ilk platform
    func platformBelow(_ p: CGPoint) -> Platform? {
        platforms.filter { p.x >= $0.x0 && p.x <= $0.x1 && $0.y >= p.y - 3 }.min { $0.y < $1.y }
    }

    /// Tam bu noktada duran platform
    func platform(at p: CGPoint) -> Platform? {
        platforms.first { abs($0.y - p.y) < 4 && p.x >= $0.x0 - 4 && p.x <= $0.x1 + 4 }
    }

    private var ncPID: pid_t?

    func refresh() {
        guard let main = NSScreen.screens.first else { return }
        primaryHeight = main.frame.height
        screen = CGRect(x: 0, y: 0, width: main.frame.width, height: main.frame.height)
        groundY = primaryHeight - main.visibleFrame.minY
        topLimit = primaryHeight - main.visibleFrame.maxY

        screens = NSScreen.screens.enumerated().map { i, s in
            ScreenArea(groundID: -1 - i,
                       frame: CGRect(x: s.frame.minX, y: primaryHeight - s.frame.maxY, width: s.frame.width, height: s.frame.height),
                       groundY: primaryHeight - s.visibleFrame.minY,
                       topY: primaryHeight - s.visibleFrame.maxY)
        }
        bounds = screens.reduce(screens[0].frame) { $0.union($1.frame) }

        if ncPID == nil {
            ncPID = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first?.processIdentifier
        }

        var list: [(id: Int, frame: CGRect)] = []
        var notif = false
        let opts: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        if let info = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] {
            for w in info {
                let layer = w[kCGWindowLayer as String] as? Int ?? -1
                let pid = w[kCGWindowOwnerPID as String] as? Int ?? 0
                if let nc = ncPID, pid == Int(nc), layer >= 0 { notif = true }
                guard layer == 0, pid != myPID,
                      let num = w[kCGWindowNumber as String] as? Int,
                      let b = w[kCGWindowBounds as String],
                      let r = CGRect(dictionaryRepresentation: b as! CFDictionary) else { continue }
                if let a = w[kCGWindowAlpha as String] as? Double, a < 0.05 { continue }
                if r.width < 100 || r.height < 60 || !r.intersects(bounds) { continue }
                list.append((num, r))
            }
        }
        notificationVisible = notif
        windows = Dictionary(list.map { ($0.id, $0.frame) }, uniquingKeysWith: { a, _ in a })

        var plats = screens.map { Platform(id: $0.groundID, x0: $0.frame.minX, x1: $0.frame.maxX, y: $0.groundY) }
        for (i, w) in list.enumerated() {
            let y = w.frame.minY
            let a = area(at: w.frame.midX, y: y)
            guard y > a.topY + clearance, y < a.groundY - 20 else { continue }
            var segs: [(CGFloat, CGFloat)] = [(max(w.frame.minX, bounds.minX), min(w.frame.maxX, bounds.maxX))]
            // Öndeki pencerelerin kapattığı kısımları çıkar
            for j in 0..<i {
                let f = list[j].frame
                guard f.minY < y + 2, f.maxY > y - clearance else { continue }
                segs = segs.flatMap { s -> [(CGFloat, CGFloat)] in
                    if f.maxX <= s.0 || f.minX >= s.1 { return [s] }
                    var out: [(CGFloat, CGFloat)] = []
                    if f.minX > s.0 { out.append((s.0, f.minX)) }
                    if f.maxX < s.1 { out.append((f.maxX, s.1)) }
                    return out
                }
            }
            for s in segs where s.1 - s.0 >= 40 {
                plats.append(Platform(id: w.id, x0: s.0, x1: s.1, y: y))
            }
        }
        platforms = plats
    }
}
