import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

// Windows kabuğunun çizim katmanı. Bu dosya Win32'ye dokunmaz (Mac'te de derlenip denenebilir).
// Çekirdeğin pixel-art resimleri PetImage olarak burada kalır; pencereler Surface'e çizilip ekrana basılır.

/// Ekran ölçeği: 1 punto kaç piksel (Windows'un %125, %150 gibi ölçekleri için). Başlangıçta ayarlanır.
var uiScale: CGFloat = 1

/// Çekirdeğin çizdiği resim: 0xRRGGBB pikseller (0 = saydam)
final class PetImage {
    let w: Int
    let h: Int
    let px: [UInt32]
    /// Punto cinsinden boyu
    let size: CGSize

    init(px: [UInt32], w: Int, h: Int, size: CGSize) {
        self.px = px; self.w = w; self.h = h; self.size = size
    }
}

/// Piksel dizisinden resim (0xRRGGBB, 0 = saydam)
func makeImage(_ px: [UInt32], w: Int, h: Int, scale: CGFloat) -> PetImage {
    PetImage(px: px, w: w, h: h, size: CGSize(width: CGFloat(w) * scale, height: CGFloat(h) * scale))
}

/// Renk (0…1, önceden çarpılmamış)
struct RGBA: Equatable {
    var r: Double, g: Double, b: Double, a: Double
    init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) { self.r = r; self.g = g; self.b = b; self.a = a }
    init(hex: UInt32, alpha: Double = 1) {
        self.init(Double(hex >> 16 & 0xFF) / 255, Double(hex >> 8 & 0xFF) / 255, Double(hex & 0xFF) / 255, alpha)
    }
    static let white = RGBA(1, 1, 1)
    static let black = RGBA(0, 0, 0)
    func with(alpha f: Double) -> RGBA { RGBA(r, g, b, a * f) }

    /// Önceden çarpılmış BGRA (Windows'un katmanlı pencereleri bunu ister)
    func premultiplied(coverage: Double = 1) -> UInt32 {
        let al = max(0, min(1, a * coverage))
        func ch(_ v: Double) -> UInt32 { UInt32((max(0, min(1, v)) * al * 255).rounded()) }
        return UInt32((al * 255).rounded()) << 24 | ch(r) << 16 | ch(g) << 8 | ch(b)
    }
}

/// 2B dönüşüm (AppKit'in NSAffineTransform'u gibi: her işlem yerel koordinatlara uygulanır)
struct Affine {
    var a: CGFloat = 1, b: CGFloat = 0, c: CGFloat = 0, d: CGFloat = 1, tx: CGFloat = 0, ty: CGFloat = 0
    static let identity = Affine()

    func apply(_ p: CGPoint) -> CGPoint { CGPoint(x: a * p.x + c * p.y + tx, y: b * p.x + d * p.y + ty) }

    mutating func translate(_ x: CGFloat, _ y: CGFloat) {
        tx += a * x + c * y
        ty += b * x + d * y
    }
    mutating func scale(_ sx: CGFloat, _ sy: CGFloat) { a *= sx; b *= sx; c *= sy; d *= sy }
    mutating func rotate(degrees: CGFloat) {
        let r = degrees * .pi / 180, cs = cos(r), sn = sin(r)
        let na = a * cs + c * sn, nb = b * cs + d * sn
        let nc = -a * sn + c * cs, nd = -b * sn + d * cs
        a = na; b = nb; c = nc; d = nd
    }
    var inverted: Affine {
        let det = a * d - b * c
        guard abs(det) > 1e-9 else { return .identity }
        var r = Affine(a: d / det, b: -b / det, c: -c / det, d: a / det, tx: 0, ty: 0)
        r.tx = -(r.a * tx + r.c * ty)
        r.ty = -(r.b * tx + r.d * ty)
        return r
    }
}

/// Yazı maskesi (her piksel için örtme 0…255). Pikselleri ekran ölçeğinde (uiScale) çizilmiştir.
struct TextMask {
    let w: Int
    let h: Int
    let a: [UInt8]
    let scale: CGFloat
    var size: CGSize { CGSize(width: CGFloat(w) / scale, height: CGFloat(h) / scale) }
    static let empty = TextMask(w: 0, h: 0, a: [], scale: 1)
}

/// Bir pencerenin içeriği: önceden çarpılmış BGRA pikseller.
/// Koordinatlar AppKit görünümleri gibi puntodur ve sol-alt kökenlidir (y yukarı): Mac çizim kodu aynen taşınabilsin.
struct Surface {
    let w: Int
    let h: Int
    let scale: CGFloat
    var px: [UInt32]

    init(size: CGSize, scale: CGFloat = uiScale) {
        self.scale = scale
        w = max(1, Int((size.width * scale).rounded()))
        h = max(1, Int((size.height * scale).rounded()))
        px = [UInt32](repeating: 0, count: w * h)
    }

    /// Punto cinsinden boyu
    var size: CGSize { CGSize(width: CGFloat(w) / scale, height: CGFloat(h) / scale) }
    var bounds: CGRect { CGRect(origin: .zero, size: size) }

    mutating func clear() {
        for i in px.indices { px[i] = 0 }
    }

    /// Önceden çarpılmış rengi üstüne bindir
    @inline(__always)
    mutating func blend(_ i: Int, _ src: UInt32) {
        let sa = src >> 24
        if sa == 255 { px[i] = src; return }
        if sa == 0 { return }
        let dst = px[i]
        let k = 255 - sa
        func mix(_ s: UInt32, _ d: UInt32) -> UInt32 { s + (d * k + 127) / 255 }
        let a = mix(sa, dst >> 24)
        let r = mix(src >> 16 & 0xFF, dst >> 16 & 0xFF)
        let g = mix(src >> 8 & 0xFF, dst >> 8 & 0xFF)
        let b = mix(src & 0xFF, dst & 0xFF)
        px[i] = min(a, 255) << 24 | min(r, 255) << 16 | min(g, 255) << 8 | min(b, 255)
    }

    /// Punto dikdörtgenin kapladığı piksel aralığı (sütunlar, satırlar; satır 0 en üstte)
    private func pixelRange(_ r: CGRect) -> (ClosedRange<Int>, ClosedRange<Int>)? {
        let x0 = max(0, Int((r.minX * scale).rounded()))
        let x1 = min(w, Int((r.maxX * scale).rounded()))
        let y0 = max(0, Int(((size.height - r.maxY) * scale).rounded()))
        let y1 = min(h, Int(((size.height - r.minY) * scale).rounded()))
        guard x1 > x0, y1 > y0 else { return nil }
        return (x0...(x1 - 1), y0...(y1 - 1))
    }

    mutating func fill(_ r: CGRect, _ color: RGBA) {
        guard color.a > 0, let (xs, ys) = pixelRange(r) else { return }
        let c = color.premultiplied()
        for y in ys { for x in xs { blend(y * w + x, c) } }
    }

    /// Bir pikselin ortasının punto koordinatı (y yukarı)
    @inline(__always)
    private func point(_ x: Int, _ y: Int) -> CGPoint {
        CGPoint(x: (CGFloat(x) + 0.5) / scale, y: size.height - (CGFloat(y) + 0.5) / scale)
    }

    /// Pixel-art resmi r'ye (yerel koordinat) keskin çiz; transform yereli bu yüzeye taşır.
    mutating func draw(_ img: PetImage, in r: CGRect, transform t: Affine = .identity, alpha: Double = 1) {
        guard img.w > 0, img.h > 0, r.width > 0, r.height > 0 else { return }
        let corners = [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                       CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.maxX, y: r.maxY)].map(t.apply)
        let box = CGRect(x: corners.map(\.x).min()!, y: corners.map(\.y).min()!,
                         width: corners.map(\.x).max()! - corners.map(\.x).min()!,
                         height: corners.map(\.y).max()! - corners.map(\.y).min()!)
        guard let (xs, ys) = pixelRange(box.insetBy(dx: -1, dy: -1)) else { return }
        let inv = t.inverted
        let sx = CGFloat(img.w) / r.width, sy = CGFloat(img.h) / r.height
        let ia = UInt32((max(0, min(1, alpha)) * 255).rounded())
        for y in ys {
            for x in xs {
                let q = inv.apply(point(x, y))
                let u = Int(floor((q.x - r.minX) * sx))
                let v = Int(floor((r.maxY - q.y) * sy))
                guard u >= 0, v >= 0, u < img.w, v < img.h else { continue }
                let c = img.px[v * img.w + u]
                guard c != 0 else { continue }
                if ia == 255 {
                    px[y * w + x] = 0xFF00_0000 | c
                } else {
                    func ch(_ s: UInt32) -> UInt32 { (s * ia + 127) / 255 }
                    blend(y * w + x, ia << 24 | ch(c >> 16 & 0xFF) << 16 | ch(c >> 8 & 0xFF) << 8 | ch(c & 0xFF))
                }
            }
        }
    }

    /// Yazı maskesini renkle bas. origin: maskenin sol-alt köşesi (punto)
    mutating func draw(_ m: TextMask, at origin: CGPoint, color: RGBA) {
        guard m.w > 0, m.h > 0 else { return }
        let ox = Int((origin.x * scale).rounded())
        let oy = Int(((size.height - origin.y) * scale).rounded()) - m.h   // maskenin üst satırı
        for j in 0..<m.h {
            let y = oy + j
            guard y >= 0, y < h else { continue }
            for i in 0..<m.w {
                let x = ox + i
                guard x >= 0, x < w else { continue }
                let cov = m.a[j * m.w + i]
                guard cov > 0 else { continue }
                blend(y * w + x, color.premultiplied(coverage: Double(cov) / 255))
            }
        }
    }

    /// Kenarlı yazı (beyaz gövde, koyu kontur): "z Z" gibi
    mutating func drawOutlined(_ m: TextMask, at origin: CGPoint, fill: RGBA, outline: RGBA) {
        let d = max(1, scale.rounded()) / scale
        for (dx, dy) in [(-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, 1), (-1, 1), (1, -1)] {
            draw(m, at: CGPoint(x: origin.x + CGFloat(dx) * d, y: origin.y + CGFloat(dy) * d), color: outline)
        }
        draw(m, at: origin, color: fill)
    }

    /// Yuvarlak köşeli kutu: iç dolgu ve kenar çizgisi (kenar çizginin ortası yolun üstünde, AppKit gibi)
    mutating func roundedRect(_ r: CGRect, radius: CGFloat, fill: RGBA, stroke: RGBA?, lineWidth: CGFloat = 2) {
        let half = stroke == nil ? 0 : lineWidth / 2
        guard let (xs, ys) = pixelRange(r.insetBy(dx: -half - 1, dy: -half - 1)) else { return }
        let cx = r.midX, cy = r.midY
        let hx = r.width / 2 - radius, hy = r.height / 2 - radius
        let aa = 0.5 / scale
        for y in ys {
            for x in xs {
                let p = point(x, y)
                // yuvarlak kutunun işaretli uzaklığı (içeride eksi)
                let qx = abs(p.x - cx) - hx, qy = abs(p.y - cy) - hy
                let outside = hypot(max(qx, 0), max(qy, 0))
                let dist = outside + min(max(qx, qy), 0) - radius
                let i = y * w + x
                let fillCov = Double(max(0, min(1, (-dist + aa) / (2 * aa))))
                if fillCov > 0 { blend(i, fill.premultiplied(coverage: fillCov)) }
                if let stroke {
                    let sc = Double(max(0, min(1, (half - abs(dist) + aa) / (2 * aa))))
                    if sc > 0 { blend(i, stroke.premultiplied(coverage: sc)) }
                }
            }
        }
    }

    /// Dolu üçgen (balon kuyruğu)
    mutating func triangle(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ color: RGBA) {
        let box = CGRect(x: min(a.x, b.x, c.x), y: min(a.y, b.y, c.y),
                         width: max(a.x, b.x, c.x) - min(a.x, b.x, c.x), height: max(a.y, b.y, c.y) - min(a.y, b.y, c.y))
        guard let (xs, ys) = pixelRange(box.insetBy(dx: -1, dy: -1)) else { return }
        func side(_ p: CGPoint, _ u: CGPoint, _ v: CGPoint) -> CGFloat { (v.x - u.x) * (p.y - u.y) - (v.y - u.y) * (p.x - u.x) }
        let col = color.premultiplied()
        for y in ys {
            for x in xs {
                let p = point(x, y)
                let s1 = side(p, a, b), s2 = side(p, b, c), s3 = side(p, c, a)
                if (s1 >= 0 && s2 >= 0 && s3 >= 0) || (s1 <= 0 && s2 <= 0 && s3 <= 0) { blend(y * w + x, col) }
            }
        }
    }

    /// Kalın çizgi (balon kuyruğunun kenarı)
    mutating func line(_ a: CGPoint, _ b: CGPoint, width lw: CGFloat, _ color: RGBA) {
        let box = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
        guard let (xs, ys) = pixelRange(box.insetBy(dx: -lw - 1, dy: -lw - 1)) else { return }
        let dx = b.x - a.x, dy = b.y - a.y
        let len2 = max(dx * dx + dy * dy, 1e-6)
        let aa = 0.5 / scale
        for y in ys {
            for x in xs {
                let p = point(x, y)
                let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2))
                let d = hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
                let cov = Double(max(0, min(1, (lw / 2 - d + aa) / (2 * aa))))
                if cov > 0 { blend(y * w + x, color.premultiplied(coverage: cov)) }
            }
        }
    }

    /// Dolu daire (yumuşak kenarlı)
    mutating func circle(center c: CGPoint, radius r: CGFloat, _ color: RGBA) {
        guard let (xs, ys) = pixelRange(CGRect(x: c.x - r - 1, y: c.y - r - 1, width: 2 * r + 2, height: 2 * r + 2)) else { return }
        let aa = 0.5 / scale
        for y in ys {
            for x in xs {
                let p = point(x, y)
                let d = hypot(p.x - c.x, p.y - c.y) - r
                let cov = Double(max(0, min(1, (-d + aa) / (2 * aa))))
                if cov > 0 { blend(y * w + x, color.premultiplied(coverage: cov)) }
            }
        }
    }
}
