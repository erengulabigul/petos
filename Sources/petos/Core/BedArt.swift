import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Karamel'in yatağı: pixel-art oval sepet + minder.
/// İki katman: arka (arka kenar + minder) ve ön (ön duvar). Karamel yataktayken ön duvar onun önüne çizilir,
/// böylece gerçekten yatağın içinde yatıyormuş gibi görünür.
enum BedArt {
    static let gridW = 74, gridH = 28
    static let scale: CGFloat = 2
    static var size: CGSize { CGSize(width: CGFloat(gridW) * scale, height: CGFloat(gridH) * scale) }
    /// Karamel'in ayaklarının yatak üst kenarına göre konumu (punto)
    static var surfaceY: CGFloat { 20 * scale }

    private static let cx = 37.0, cy = 12.0
    private static let rx = 36.0, openRX = 30.5

    private static func outer(_ x: Double, _ y: Double) -> Bool {
        let top = pow((x - cx) / rx, 2) + pow((y - cy) / 10, 2) <= 1
        let bottom = y >= cy && pow((x - cx) / rx, 2) + pow((y - 21) / 6, 2) <= 1
        let sides = y >= cy && y <= 21 && abs(x - cx) <= rx - 0.4
        return top || bottom || sides
    }

    private static func opening(_ x: Double, _ y: Double) -> Bool {
        pow((x - cx) / openRX, 2) + pow((y - cy) / 6.5, 2) <= 1
    }

    // renkler
    private static let outline: UInt32 = 0x1E120C
    private static let cushion: [UInt32] = [0xC9AF88, 0xDCC6A2, 0xF3E4C8, 0xFFF4DE]

    // ön duvardaki küçük pati izi
    private static let paw = [" X X ", "X X X", " XXX ", " XXX "]
    // minderdeki kemik deseni
    private static let bone = ["X....X", "XXXXXX", "X....X"]

    /// Şu an kullanılan görünüm (uygulama ayarlardan belirler)
    static var style = BedStyle()
    private static var cache: [BedStyle: (back: PetImage, front: PetImage)] = [:]

    static var back: PetImage { images(style).back }
    static var front: PetImage { images(style).front }

    static func images(_ s: BedStyle) -> (back: PetImage, front: PetImage) {
        if let c = cache[s] { return c }
        let r = (render(front: false, s), render(front: true, s))
        cache[s] = r
        return r
    }

    /// Minder deseni bu pikselde mi
    private static func patternAt(_ x: Int, _ y: Int, _ p: CushionPattern) -> Bool {
        switch p {
        case .plain: return false
        case .dots:
            let shift = (y / 4) % 2 == 0 ? 0 : 5
            return y % 4 < 2 && (x + shift) % 10 < 2
        case .stripes:
            return (x + y) % 8 < 2
        case .bones:
            let row = y / 5, ox = (row % 2 == 0 ? 2 : 8)
            let lx = ((x - ox) % 12 + 12) % 12, ly = y - row * 5 - 1
            guard lx < 6, ly >= 0, ly < 3 else { return false }
            let line = Array(bone[ly])
            return line[lx] == "X"
        }
    }

    static func render(front wantFront: Bool, _ style: BedStyle) -> PetImage {
        let rim = style.color.furnitureRamp
        let w = gridW, h = gridH
        var px = [UInt32?](repeating: nil, count: w * h)
        func inside(_ x: Int, _ y: Int) -> Bool { outer(Double(x) + 0.5, Double(y) + 0.5) }
        func open(_ x: Int, _ y: Int) -> Bool { opening(Double(x) + 0.5, Double(y) + 0.5) }
        func isFrontPart(_ x: Int, _ y: Int) -> Bool { Double(y) + 0.5 >= cy && !open(x, y) }

        for y in 0..<h {
            for x in 0..<w {
                if inside(x, y) {
                    let front = isFrontPart(x, y)
                    guard front == wantFront else { continue }
                    var c: UInt32
                    if open(x, y) {
                        // minder: arka kenarın gölgesi üstte, ortası parlak
                        let shadow = !open(x, y - 1) || !open(x, y - 2)
                        let dy = (Double(y) + 0.5 - cy) / 6.5
                        c = shadow ? cushion[0] : (dy < -0.2 ? cushion[1] : (abs(dy) < 0.35 ? cushion[3] : cushion[2]))
                        if !shadow, patternAt(x, y, style.pattern) {
                            c = dy < -0.2 ? rim[2] : rim[3]   // desen yatağın renginde
                        }
                    } else if !front {
                        // arka kenar: üst kısmı parlak
                        let top = !inside(x, y - 1) || !inside(x, y - 2)
                        c = top ? rim[4] : rim[3]
                    } else {
                        // ön duvar: dudak parlak, alt kısım koyu
                        let lip = open(x, y - 1) || open(x, y - 2)
                        let bottom = !inside(x, y + 1) || !inside(x, y + 2) || !inside(x, y + 3)
                        c = lip ? rim[4] : (bottom ? rim[1] : rim[2])
                        if abs(Double(x) + 0.5 - cx) > openRX + 1 && !lip { c = rim[1] }   // yanlar gölgede
                    }
                    px[y * w + x] = c
                } else {
                    // kontur: dış şeklin hemen dışı
                    let near = [(1, 0), (-1, 0), (0, 1), (0, -1)].contains { inside(x + $0.0, y + $0.1) }
                    guard near else { continue }
                    let front = Double(y) + 0.5 >= cy
                    guard front == wantFront else { continue }
                    px[y * w + x] = outline
                }
            }
        }
        if wantFront {
            let name = style.name?.trimmingCharacters(in: .whitespaces) ?? ""
            let text = PixelFont.pixels(name, maxWidth: 56)
            if !text.points.isEmpty {
                // ön duvara adı: açık renk harfler, altlarında koyu gölge
                let ox = Int(cx) - (text.width + 1) / 2, oy = 21
                let set = Set(text.points.map { ($0.0 + ox) * 100 + $0.1 + oy })
                for (tx, ty) in text.points {
                    let x = tx + ox, y = ty + oy + 1
                    if y < h, !set.contains(x * 100 + y), px[y * w + x] != nil, px[y * w + x] != outline {
                        px[y * w + x] = rim[0]
                    }
                }
                for (tx, ty) in text.points {
                    let x = tx + ox, y = ty + oy
                    if x >= 0, x < w, y >= 0, y < h, px[y * w + x] != nil { px[y * w + x] = cushion[3] }
                }
            } else {
                // ön duvarın ortasına pati izi
                for (j, row) in paw.enumerated() {
                    for (i, ch) in row.enumerated() where ch == "X" {
                        let x = Int(cx) - 2 + i, y = 21 + j
                        if px[y * w + x] != nil { px[y * w + x] = cushion[3] }
                    }
                }
            }
        }

        return makeImage(px.map { $0.map { max(1, $0) } ?? 0 }, w: w, h: h, scale: scale)
    }
}
