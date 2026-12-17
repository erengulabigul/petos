import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Köpeğin üzerinde durabileceği yatay bir kenar (CG koordinatları: sol-üst köken, y aşağı doğru artar).
struct Platform: Equatable {
    let id: Int          // pencere numarası; zeminler negatif (her ekranın kendi zemini var)
    var x0: CGFloat
    var x1: CGFloat
    var y: CGFloat
}

/// Bir ekranın köpek için önemli kısımları (CG koordinatları)
struct ScreenArea: Equatable {
    let groundID: Int
    let frame: CGRect
    let groundY: CGFloat     // Dock'un üstü
    let topY: CGFloat        // menü çubuğunun altı
}

/// Ekrandaki bir pencere (öndekiler önce gelir)
struct WindowInfo: Equatable {
    let id: Int
    let frame: CGRect
}

/// Ekrandaki pencereleri okur ve onlardan platformlar üretir.
final class World {
    static let groundID = -1
    static func isGround(_ id: Int) -> Bool { id < 0 }

    internal(set) var windows: [Int: CGRect] = [:]
    internal(set) var platforms: [Platform] = []
    internal(set) var screens: [ScreenArea] = []
    /// Ana ekran
    internal(set) var screen = CGRect.zero
    /// Bütün ekranları kapsayan dikdörtgen
    internal(set) var bounds = CGRect.zero
    internal(set) var groundY: CGFloat = 0
    internal(set) var topLimit: CGFloat = 0
    internal(set) var primaryHeight: CGFloat = 0
    /// Ekranda bir bildirim görünüyor mu
    internal(set) var notificationVisible = false

    /// Bir kenarın üstünde köpeğin sığması için gereken boşluk.
    var clearance: CGFloat = 50
    let myPID = Int(ProcessInfo.processInfo.processIdentifier)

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
        World.area(in: screens, x: x, y: y)
            ?? ScreenArea(groundID: World.groundID, frame: screen, groundY: groundY, topY: topLimit)
    }

    static func area(in screens: [ScreenArea], x: CGFloat, y: CGFloat? = nil) -> ScreenArea? {
        let cands = screens.filter { x >= $0.frame.minX && x < $0.frame.maxX }
        if let y, let s = cands.first(where: { y >= $0.frame.minY - 60 && y <= $0.frame.maxY + 60 }) { return s }
        if let s = cands.first { return s }
        func dist(_ r: CGRect) -> CGFloat { x < r.minX ? r.minX - x : (x > r.maxX ? x - r.maxX : 0) }
        return screens.min { dist($0.frame) < dist($1.frame) }
    }

    /// Bir noktanın altındaki (ya da üstünde durduğu) ilk platform
    func platformBelow(_ p: CGPoint) -> Platform? {
        platforms.filter { p.x >= $0.x0 && p.x <= $0.x1 && $0.y >= p.y - 3 }.min { $0.y < $1.y }
    }

    /// Tam bu noktada duran platform
    func platform(at p: CGPoint) -> Platform? {
        platforms.first { abs($0.y - p.y) < 4 && p.x >= $0.x0 - 4 && p.x <= $0.x1 + 4 }
    }

    /// Pencere hâlâ var mı (başka masaüstünde, simge durumunda ya da gizli olsa bile)
    func windowExists(_ id: Int) -> Bool { id >= 0 && World.platformWindowExists(id) }

    // MARK: - Hesap (sistemden bağımsız, test edilebilir)

    /// Ekranları ve pencereleri yükleyip platformları hesaplar. Pencereler öndeki önce olacak şekilde sıralı.
    func load(screens areas: [ScreenArea], windows list: [WindowInfo], primaryHeight ph: CGFloat) {
        guard let first = areas.first else { return }
        primaryHeight = ph
        screens = areas
        screen = first.frame
        groundY = first.groundY
        topLimit = first.topY
        bounds = areas.reduce(first.frame) { $0.union($1.frame) }
        windows = Dictionary(list.map { ($0.id, $0.frame) }, uniquingKeysWith: { a, _ in a })
        platforms = World.makePlatforms(screens: areas, windows: list, bounds: bounds, clearance: clearance)
    }

    static func makePlatforms(screens: [ScreenArea], windows list: [WindowInfo],
                              bounds: CGRect, clearance: CGFloat) -> [Platform] {
        var plats = screens.map { Platform(id: $0.groundID, x0: $0.frame.minX, x1: $0.frame.maxX, y: $0.groundY) }
        for (i, w) in list.enumerated() {
            let y = w.frame.minY
            guard let a = area(in: screens, x: w.frame.midX, y: y),
                  y > a.topY + clearance, y < a.groundY - 20 else { continue }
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
        return plats
    }
}
