import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Basit piksel çizici: renk (0 = boş) döndüren bir fonksiyondan, dışına kontur çekerek görüntü üretir
private func pixelArt(w: Int, h: Int, scale: CGFloat, outline: UInt32,
                      skipOutline: (Int, Int) -> Bool = { _, _ in false },
                      _ color: (Int, Int) -> UInt32) -> PetImage {
    var px = [UInt32](repeating: 0, count: w * h)
    for y in 0..<h { for x in 0..<w { px[y * w + x] = color(x, y) } }
    func get(_ x: Int, _ y: Int) -> UInt32 { x < 0 || y < 0 || x >= w || y >= h ? 0 : px[y * w + x] }
    var out = px
    for y in 0..<h {
        for x in 0..<w where px[y * w + x] == 0 && !skipOutline(x, y) {
            if get(x - 1, y) != 0 || get(x + 1, y) != 0 || get(x, y - 1) != 0 || get(x, y + 1) != 0 {
                out[y * w + x] = outline
            }
        }
    }
    return makeImage(out, w: w, h: h, scale: scale)
}

/// Kedi minderi: arka katman (arka kenar + minder) ve ön katman (ön kenar). Reçel içindeyken ön kenar onun önüne çizilir.
enum CatBedArt {
    static let gridW = 52, gridH = 22
    static let scale: CGFloat = 2
    static var size: CGSize { CGSize(width: CGFloat(gridW) * scale, height: CGFloat(gridH) * scale) }
    /// Reçel'in ayaklarının minderin üst kenarına göre konumu (punto)
    static var surfaceY: CGFloat { 17 * scale }

    private static let cx = 26.0, cy = 9.5
    private static let rx = 25.0, ry = 7.5, bottomY = 15.0
    private static let openRX = 17.5, openRY = 4.2, openY = 9.0

    private static let rim: [UInt32] = [0x4E3C6A, 0x7A62A0, 0x9C84C4, 0xBCA8DE, 0xD8CCF0]
    private static let cushion: [UInt32] = [0xC4AE96, 0xDCCAB2, 0xEEE2D0, 0xFBF5EA]
    private static let outline: UInt32 = 0x261A30
    /// ön kenardaki küçük balık
    private static let fish = [".XXX.X", "XXXXXX", ".XXX.X"]

    private static func outer(_ x: Double, _ y: Double) -> Bool {
        let top = pow((x - cx) / rx, 2) + pow((y - cy) / ry, 2) <= 1
        let bottom = y >= cy && pow((x - cx) / (rx - 1), 2) + pow((y - bottomY) / 5.5, 2) <= 1
        let sides = y >= cy && y <= bottomY && abs(x - cx) <= rx - 0.5
        return top || bottom || sides
    }

    private static func opening(_ x: Double, _ y: Double) -> Bool {
        pow((x - cx) / openRX, 2) + pow((y - openY) / openRY, 2) <= 1
    }

    static let back = render(front: false)
    static let front = render(front: true)

    static func render(front wantFront: Bool) -> PetImage {
        func inside(_ x: Int, _ y: Int) -> Bool { outer(Double(x) + 0.5, Double(y) + 0.5) }
        func open(_ x: Int, _ y: Int) -> Bool { opening(Double(x) + 0.5, Double(y) + 0.5) }
        func isFront(_ x: Int, _ y: Int) -> Bool { Double(y) + 0.5 >= openY && !open(x, y) }
        return pixelArt(w: gridW, h: gridH, scale: scale, outline: outline,
                        skipOutline: { x, y in (Double(y) + 0.5 >= openY) != wantFront }) { x, y in
            guard inside(x, y), isFront(x, y) == wantFront else { return 0 }
            let fx = Double(x) + 0.5, fy = Double(y) + 0.5
            if open(x, y) {
                // minder: arka kenarın gölgesi üstte, ortası parlak
                if !open(x, y - 1) || !open(x, y - 2) { return cushion[0] }
                let d = pow((fx - cx) / openRX, 2) + pow((fy - openY - 0.8) / openRY, 2)
                return d < 0.25 ? cushion[3] : d < 0.6 ? cushion[2] : cushion[1]
            }
            if !wantFront {
                // arka kenar: kabarık, üstü parlak
                let top = !inside(x, y - 1) || !inside(x, y - 2)
                return top ? rim[4] : (open(x, y + 1) ? rim[2] : rim[3])
            }
            // ön kenar: dudak parlak, aşağı doğru koyulaşır; yanlar gölgede
            if fish.indices.contains(y - 16) {
                let row = Array(fish[y - 16]), i = x - (Int(cx) - 3)
                if i >= 0, i < row.count, row[i] == "X" { return cushion[3] }
            }
            let lip = open(x, y - 1) || open(x, y - 2)
            let low = !inside(x, y + 1) || !inside(x, y + 2)
            var c = lip ? rim[4] : low ? rim[1] : (fy < bottomY - 1 ? rim[3] : rim[2])
            if abs(fx - cx) > openRX + 2.5 && !lip { c = fy < bottomY ? rim[2] : rim[1] }
            return c
        }
    }
}

/// Reçel'in mama kabı: turkuaz, önünde beyaz balık. food: 0 boş … 3 dolu (somonlu ezme)
enum CatBowlArt {
    static let gridW = 20, gridH = 11
    static let scale: CGFloat = 2
    static var size: CGSize { CGSize(width: CGFloat(gridW) * scale, height: CGFloat(gridH) * scale) }
    static let rimRow = 4

    private static let cx = 10.0
    private static let teal: [UInt32] = [0x1C5660, 0x287882, 0x3A9CA4, 0x62BEC2, 0x96DADA]
    private static let pate: [UInt32] = [0x8E4434, 0xBA644C, 0xD8866A, 0xEEAA8A]
    private static let outline: UInt32 = 0x14262A
    private static let fish = [".XXX.X", "XXXXXX", ".XXX.X"]

    private static func inBowl(_ x: Double, _ y: Double) -> Bool {
        let r = Double(rimRow)
        if pow((x - cx) / 9.4, 2) + pow((y - r) / 2.3, 2) <= 1 { return true }
        guard y >= r else { return false }
        let half = 9.4 - 1.6 * (y - r) / 5.6
        if y <= 9.6 { return abs(x - cx) <= half }
        return pow((x - cx) / 7.6, 2) + pow((y - 9.6) / 1.1, 2) <= 1
    }

    private static func inOpening(_ x: Double, _ y: Double) -> Bool {
        pow((x - cx) / 7.8, 2) + pow((y - Double(rimRow)) / 1.5, 2) <= 1
    }

    private static func inFood(_ x: Double, _ y: Double, _ food: Int) -> Bool {
        guard food > 0 else { return false }
        let h = [0.0, 0.9, 1.9, 2.9][min(food, 3)]
        let top = Double(rimRow) - h * (1 - pow((x - cx) / 7.6, 2))
        return y >= top && y <= Double(rimRow) + 0.8 && abs(x - cx) <= 7.6
    }

    private static var cache: [Int: PetImage] = [:]

    static func image(_ food: Int) -> PetImage {
        let k = min(3, max(0, food))
        if let img = cache[k] { return img }
        let img = render(food: k, frontOnly: false)
        cache[k] = img
        return img
    }

    /// Kabın ön yüzü (Reçel yerken onun önüne çizilir)
    static let front = render(food: 0, frontOnly: true)

    static func render(food: Int, frontOnly: Bool) -> PetImage {
        let inner = darken(teal[0], 0.35)
        return pixelArt(w: gridW, h: gridH, scale: scale, outline: outline,
                        skipOutline: { _, y in frontOnly && y <= rimRow }) { x, y in
            let fx = Double(x) + 0.5, fy = Double(y) + 0.5
            if frontOnly && y < rimRow { return 0 }
            if !frontOnly, inFood(fx, fy, food) {
                let hsh = (x &* 61 &+ y &* 113 &+ (x * y) % 5) % 7
                return hsh < 1 ? pate[0] : hsh < 4 ? pate[1] : hsh < 6 ? pate[2] : pate[3]
            }
            guard inBowl(fx, fy) else { return 0 }
            if inOpening(fx, fy) { return frontOnly ? 0 : (fy < Double(rimRow) ? teal[0] : inner) }
            if fish.indices.contains(y - 6) {
                let row = Array(fish[y - 6]), i = x - (Int(cx) - 3)
                if i >= 0, i < row.count, row[i] == "X" { return 0xFFF8EE }
            }
            let lx = (fx - cx) / 9.4
            var i = lx < -0.5 ? 3 : lx < 0.35 ? 2 : lx < 0.75 ? 1 : 0
            if fy > 9 { i = max(0, i - 1) }
            if fy < Double(rimRow) { i = min(4, i + 1) }
            return teal[i]
        }
    }
}
