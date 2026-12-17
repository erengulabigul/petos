import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Küçük bir piksel ressamı: şekilleri doldurur, sonra dış kontur çizer (oyuncak çizimleri için)
struct PixelPainter {
    let w: Int, h: Int
    var px: [UInt32]

    init(_ w: Int, _ h: Int) {
        self.w = w; self.h = h
        px = Array(repeating: 0, count: w * h)
    }

    func get(_ x: Int, _ y: Int) -> UInt32 { x < 0 || y < 0 || x >= w || y >= h ? 0 : px[y * w + x] }

    mutating func set(_ x: Int, _ y: Int, _ c: UInt32) {
        guard x >= 0, y >= 0, x < w, y < h else { return }
        px[y * w + x] = c
    }

    /// Elips; color: (piksel merkezinin elips içindeki konumu → renk). onlyOver: yalnızca dolu piksellerin üstüne
    mutating func ellipse(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double, rot: Double = 0,
                          onlyOver: Bool = false, _ color: (Double, Double) -> UInt32) {
        for y in 0..<h {
            for x in 0..<w {
                var dx = Double(x) + 0.5 - cx, dy = Double(y) + 0.5 - cy
                (dx, dy) = (dx * cos(-rot) - dy * sin(-rot), dx * sin(-rot) + dy * cos(-rot))
                let u = dx / rx, v = dy / ry
                guard u * u + v * v <= 1 else { continue }
                if onlyOver && px[y * w + x] == 0 { continue }
                px[y * w + x] = color(u, v)
            }
        }
    }

    mutating func ellipse(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double, rot: Double = 0,
                          onlyOver: Bool = false, _ c: UInt32) {
        ellipse(cx, cy, rx, ry, rot: rot, onlyOver: onlyOver) { _, _ in c }
    }

    /// Üçgen (köşeler)
    mutating func triangle(_ a: (Double, Double), _ b: (Double, Double), _ c: (Double, Double), _ color: UInt32) {
        func side(_ p: (Double, Double), _ q: (Double, Double), _ r: (Double, Double)) -> Double {
            (p.0 - r.0) * (q.1 - r.1) - (q.0 - r.0) * (p.1 - r.1)
        }
        for y in 0..<h {
            for x in 0..<w {
                let p = (Double(x) + 0.5, Double(y) + 0.5)
                let d1 = side(p, a, b), d2 = side(p, b, c), d3 = side(p, c, a)
                let neg = d1 < 0 || d2 < 0 || d3 < 0, pos = d1 > 0 || d2 > 0 || d3 > 0
                if !(neg && pos) { px[y * w + x] = color }
            }
        }
    }

    /// Dış kontur
    mutating func outline(_ c: UInt32 = 0x1E120C) {
        var out = px
        for y in 0..<h {
            for x in 0..<w where px[y * w + x] == 0 {
                if get(x - 1, y) != 0 || get(x + 1, y) != 0 || get(x, y - 1) != 0 || get(x, y + 1) != 0 {
                    out[y * w + x] = c
                }
            }
        }
        px = out
    }

    func image(scale: CGFloat = 2) -> PetImage { makeImage(px, w: w, h: h, scale: scale) }
}

/// Oyuncakların pixel-art çizimleri (hepsi sağa bakar; sola giderken DogView / ToyView aynalar)
enum ToyArt {
    static let scale: CGFloat = 2

    static func image(_ k: ToyKind) -> PetImage {
        if let i = cache[k] { return i }
        let img: PetImage
        switch k {
        case .ball: img = BallArt.image
        case .bone: img = bone(w: 16, h: 8, cream: true)
        case .treat: img = biscuit()
        case .rope: img = rope()
        case .fox: img = fox()
        }
        cache[k] = img
        return img
    }
    private static var cache: [ToyKind: PetImage] = [:]

    /// Ağızda taşınırken oyuncağın merkezinin ağız noktasına göre yeri (sağa bakarken, CG: y aşağı)
    static func grip(_ k: ToyKind) -> CGPoint {
        switch k {
        case .ball, .treat: return .zero
        case .bone: return CGPoint(x: 3, y: 2)
        case .rope: return CGPoint(x: 2, y: 3)
        case .fox: return CGPoint(x: 1, y: 3)    // sırtından tutar, gövdesi aşağı sarkar
        }
    }

    /// Gömülü kemiğin üstündeki toprak tümseği
    static let mound: PetImage = {
        var p = PixelPainter(16, 6)
        p.ellipse(8, 6.2, 7.6, 4.4) { u, v in v < -0.55 ? 0x9A6238 : (u + v < 0 ? 0x7E4C2A : 0x633A20) }
        for (x, y) in [(4, 4), (9, 3), (12, 4), (6, 5), (10, 5)] where p.get(x, y) != 0 { p.set(x, y, 0x4A2A16) }
        p.outline()
        return p.image(scale: scale)
    }()

    // MARK: Kemik ve ödül bisküvisi

    private static func bone(w: Int, h: Int, cream: Bool) -> PetImage {
        var p = PixelPainter(w, h)
        let light: UInt32 = cream ? 0xFFF8E8 : 0xE0A060
        let main: UInt32 = cream ? 0xF2E3C4 : 0xC77E3E
        let dark: UInt32 = cream ? 0xCDB78E : 0x985A28
        let H = Double(h), W = Double(w)
        let r = H * 0.27
        func shade(_ u: Double, _ v: Double) -> UInt32 { v < -0.35 ? light : (v > 0.45 ? dark : main) }
        p.ellipse(W / 2, H / 2, W / 2 - r * 1.2, H * 0.2) { u, v in shade(u, v) }   // gövde
        for (cx, cy) in [(r + 0.6, H / 2 - r * 0.85), (r + 0.6, H / 2 + r * 0.85),
                         (W - r - 0.6, H / 2 - r * 0.85), (W - r - 0.6, H / 2 + r * 0.85)] {
            p.ellipse(cx, cy, r, r) { u, v in shade(u, v) }
        }
        if !cream {
            for x in stride(from: Int(W * 0.35), through: Int(W * 0.65), by: 2) { p.set(x, h / 2, 0x7A4418) }   // çıtır delikler
        }
        p.outline()
        return p.image(scale: scale)
    }

    /// Ödül: yuvarlak, çıtır bisküvi
    private static func biscuit() -> PetImage {
        var p = PixelPainter(8, 7)
        p.ellipse(4, 3.5, 3.6, 3.1) { u, v in u + v < -0.5 ? 0xE6A464 : (u + v > 0.6 ? 0x9A5A26 : 0xC77E3E) }
        for (x, y) in [(3, 2), (5, 3), (3, 4)] { p.set(x, y, 0x7A4418) }
        p.outline()
        return p.image(scale: scale)
    }

    // MARK: Halat (iki ucu düğümlü, çizgili)

    static let ropeColors: [UInt32] = [0xD8483A, 0xF4EEE0, 0x3C72D0]

    private static func rope() -> PetImage {
        var p = PixelPainter(24, 9)
        // çizgili örgü
        for x in 5...18 {
            for y in 3...5 {
                p.set(x, y, ropeColors[((x + y) / 2) % 3])
            }
        }
        // düğümler
        for cx in [4.2, 19.8] {
            p.ellipse(cx, 4.5, 3.0, 3.4) { u, v in u + v < -0.6 ? 0xFFFFFF : (u + v > 0.7 ? 0xB0A890 : 0xE6E0CE) }
        }
        // püsküller
        for (x, y) in [(0, 3), (0, 5), (1, 4), (0, 6), (23, 3), (23, 5), (22, 4), (23, 6)] {
            p.set(x, y, 0xE6E0CE)
        }
        p.outline()
        return p.image(scale: scale)
    }

    // MARK: Peluş tilki (yatarken, sağa bakar)

    private static func fox() -> PetImage {
        var p = PixelPainter(24, 16)
        let orange: UInt32 = 0xE87A2E, orangeDark: UInt32 = 0xBB5620, orangeLight: UInt32 = 0xF6A050
        let white: UInt32 = 0xFFF4E6, whiteShade: UInt32 = 0xE2D2BE
        let black: UInt32 = 0x2A1A14, paw: UInt32 = 0x5A2E1A
        func fur(_ u: Double, _ v: Double) -> UInt32 { v < -0.45 ? orangeLight : (v > 0.5 || u < -0.7 ? orangeDark : orange) }

        // kuyruk: arkada kıvrık, ucu beyaz
        p.ellipse(4.8, 8.6, 4.4, 2.9, rot: -0.55) { u, v in fur(u, v) }
        p.ellipse(1.9, 5.8, 1.9, 1.7) { _, v in v > 0.3 ? whiteShade : white }
        // gövde
        p.ellipse(11.5, 10.8, 6.8, 4.0) { u, v in fur(u, v) }
        p.ellipse(13, 13.2, 4.6, 1.5, onlyOver: true) { _, _ in white }   // karın
        // patiler
        p.ellipse(17.2, 14.2, 1.6, 1.0, paw)
        p.ellipse(7.8, 14.2, 1.6, 1.0, paw)
        // kulaklar
        p.triangle((14.2, 6.0), (16.8, 5.2), (14.9, 1.2), orange)
        p.triangle((18.0, 5.0), (20.6, 5.8), (19.6, 1.0), orange)
        p.triangle((14.7, 3.2), (15.6, 3.0), (14.9, 1.2), black)
        p.triangle((19.1, 2.9), (20.0, 3.1), (19.6, 1.0), black)
        // kafa
        p.ellipse(17.6, 7.4, 4.0, 3.5) { u, v in fur(u, v) }
        p.ellipse(19.0, 9.0, 3.0, 1.6, onlyOver: true) { _, v in v > 0.4 ? whiteShade : white }   // yanaklar
        p.ellipse(21.3, 8.5, 1.9, 1.3) { _, v in v > 0.4 ? whiteShade : white }                  // burun ucu
        p.set(23, 8, black)                                                                     // burun
        p.set(22, 8, black)
        // gözler: mutlu yay
        p.set(18, 6, black); p.set(19, 7, black); p.set(20, 6, black)
        p.set(16, 9, 0xF0A0A0)   // yanak pembesi
        p.outline()
        return p.image(scale: scale)
    }
}
