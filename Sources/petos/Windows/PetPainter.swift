import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

// Karamel, Reçel, oyuncaklar ve eşyalar Windows'ta böyle çizilir. Mac'teki DogView / CatView çizimlerinin karşılığı.
// Win32'ye dokunmaz; yazılar textMask(...) ile gelir (Windows'ta GDI çizer).

enum PetPainter {
    static let ink = RGBA(0.24, 0.13, 0.06)

    /// Ekran noktasının (CG: sol-üst köken, y aşağı) pencere içindeki yeri (y yukarı). c: pencerenin ortasına denk gelen ekran noktası
    static func local(_ p: CGPoint, center c: CGPoint, size: CGSize) -> CGPoint {
        CGPoint(x: size.width / 2 + p.x - c.x, y: size.height / 2 - (p.y - c.y))
    }

    static func local(_ r: CGRect, center c: CGPoint, size: CGSize) -> CGRect {
        let o = local(CGPoint(x: r.minX, y: r.maxY), center: c, size: size)
        return CGRect(x: o.x, y: o.y, width: r.width, height: r.height)
    }

    // MARK: - Karamel

    /// overlay: köpeğin önüne çizilecekler (yatağın ön duvarı, kabın önü), pencere koordinatında. clip: ekranın pencere içindeki kısmı
    static func drawDog(_ dog: Dog, on s: inout Surface, overlay: [(PetImage, CGRect)], clip: CGRect?) {
        let size = s.size
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        func loc(_ p: CGPoint) -> CGPoint { local(p, center: dog.center, size: size) }

        let toyBehind: Bool = { if case .sleep = dog.frame { return dog.cuddling }; return false }()
        if toyBehind { drawCarriedToy(dog, on: &s, loc) }

        let img = Sprites.image(dog.frame, carry: dog.carry, look: dog.drawnLook)
        var t = Affine.identity
        t.translate(c.x + dog.groomShake, c.y)
        let rot = dog.bodyRotation
        if rot != 0 {
            let pivot = dog.rotationPivot
            t.translate(0, pivot)
            t.rotate(degrees: dog.facing < 0 ? rot : -rot)
            t.translate(0, -pivot)
        }
        if dog.state == .climbing {
            if dog.climbSide > 0 { t.scale(-1, 1) }
            t.rotate(degrees: 90)
        } else if dog.facing < 0 {
            t.scale(-1, 1)
        }
        s.draw(img, in: Sprites.rect(for: img), transform: t)
        // saklambaç: örtünün (pencere / ekran kenarı) arkasında kalan kısım görünmez
        if let cover = dog.hideCover {
            let r = local(cover, center: dog.center, size: size)
            erase(r, on: &s)
        }

        if !toyBehind { drawCarriedToy(dog, on: &s, loc) }
        for (img, r) in overlay { s.draw(img, in: r) }

        for h in dog.hearts {
            let a = 1 - max(0, h.age - 0.8) / 0.6
            heart(at: CGPoint(x: c.x + h.dx, y: c.y + 10 + CGFloat(h.age) * 34), alpha: a, on: &s)
        }

        let top = c.y + dog.bodyH / 2
        if dog.state == .dancing {
            for i in 0..<2 {
                let ph = CGFloat((dog.anim / 1.6 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1))
                let side: CGFloat = i == 0 ? 1 : -1
                let x = c.x + side * (18 + ph * 10) + dog.facing * 10
                let y = c.y + 22 + ph * 34
                text(i == 0 ? "♪" : "♫", at: CGPoint(x: x, y: y), size: 13 + (1 - ph) * 2, on: &s)
            }
        }
        let sleeping = dog.state == .sleeping || (dog.state == .inBed && dog.bedMode == .sleep)
        if let say = dog.speech {
            bubble(say, bottom: top + 4, centerX: c.x, side: c.x + dog.bodyW / 2 + 4, otherSide: c.x - dog.bodyW / 2 - 4,
                   area: (clip.map { $0.intersection(s.bounds) } ?? s.bounds).insetBy(dx: 2, dy: 2), on: &s)
        } else if sleeping {
            let phase = CGFloat(dog.anim.truncatingRemainder(dividingBy: 2) / 2)
            text("z", at: CGPoint(x: c.x + 14 + phase * 6, y: top - 6 + phase * 10), size: 11, on: &s)
            text("Z", at: CGPoint(x: c.x + 26 + phase * 8, y: top + 6 + phase * 12), size: 15, on: &s)
        }
    }

    /// Ağzındaki ya da sarıldığı oyuncak; çekiştirirken ağızdan imlece uzanır
    private static func drawCarriedToy(_ dog: Dog, on s: inout Surface, _ loc: (CGPoint) -> CGPoint) {
        guard let toy = dog.carriedToy, toy.kind != .ball else { return }
        if dog.state == .tugging && !dog.tugSolo {
            let a = loc(dog.mouth), b0 = loc(dog.tugCursor)
            var dx = b0.x - a.x, dy = b0.y - a.y
            let len = hypot(dx, dy), maxLen = Dog.tugReach + 24
            if len > maxLen { dx *= maxLen / len; dy *= maxLen / len }
            let b = CGPoint(x: a.x + dx, y: a.y + dy)
            if toy.kind == .rope {
                s.line(a, b, width: 6, ink)
                s.line(a, b, width: 4, RGBA(hex: ToyArt.ropeColors[0]))
                s.circle(center: b, radius: 6, ink)
                s.circle(center: b, radius: 4, RGBA(0.9, 0.88, 0.81))
            } else {
                let img = ToyArt.image(toy.kind)
                var t = Affine.identity
                t.translate(((a.x + b.x) / 2).rounded(), ((a.y + b.y) / 2).rounded())
                if dx < 0 { t.scale(-1, 1) }
                s.draw(img, in: CGRect(x: -img.size.width / 2, y: -img.size.height / 2, width: img.size.width, height: img.size.height), transform: t)
            }
            return
        }
        guard let r = dog.carriedToyRect() else { return }
        let img = ToyArt.image(toy.kind)
        let o = loc(CGPoint(x: r.minX, y: r.maxY))
        var shake: CGFloat = 0
        if dog.state == .tugging { shake = Int(dog.anim / 0.14) % 2 == 0 ? 2 : -2 }
        var t = Affine.identity
        t.translate((o.x + r.width / 2).rounded(), (o.y + r.height / 2).rounded() + shake)
        if dog.facing < 0 { t.scale(-1, 1) }
        s.draw(img, in: CGRect(x: -r.width / 2, y: -r.height / 2, width: r.width, height: r.height), transform: t)
    }

    private static func erase(_ r: CGRect, on s: inout Surface) {
        let x0 = max(0, Int((r.minX * s.scale).rounded())), x1 = min(s.w, Int((r.maxX * s.scale).rounded()))
        let y0 = max(0, Int(((s.size.height - r.maxY) * s.scale).rounded())), y1 = min(s.h, Int(((s.size.height - r.minY) * s.scale).rounded()))
        guard x1 > x0, y1 > y0 else { return }
        for y in y0..<y1 { for x in x0..<x1 { s.px[y * s.w + x] = 0 } }
    }

    // MARK: - Reçel

    static func drawCat(_ cat: Cat, on s: inout Surface, overlay: [(PetImage, CGRect)], clip: CGRect?) {
        let size = s.size
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let img = CatArt.image(cat.frame)
        var t = Affine.identity
        t.translate(c.x, c.y)
        if cat.facing < 0 { t.scale(-1, 1) }
        s.draw(img, in: Sprites.rect(for: img), transform: t)
        // balık ödülü: ağzının önünde, yedikçe küçülür
        let left = Int(cat.treatLeft * 3.99)
        if left > 0 { fish(left, at: CGPoint(x: 15, y: -(cat.bodyH / 2) + 1), transform: t, on: &s) }
        for (img, r) in overlay { s.draw(img, in: r) }

        // taranırken uçuşan tüyler
        for tf in cat.tufts {
            let a = 1 - tf.age / 1.2
            let p = CGPoint(x: (c.x + tf.dx + CGFloat(tf.age) * (tf.dx > 0 ? 14 : -14)).rounded(),
                            y: (c.y - 4 + CGFloat(tf.age) * 26).rounded())
            s.fill(CGRect(x: p.x, y: p.y - 2, width: 6, height: 2), RGBA(0.72, 0.71, 0.78, a))
            s.fill(CGRect(x: p.x - 2, y: p.y, width: 10, height: 2), RGBA(1, 1, 1, a))
            s.fill(CGRect(x: p.x, y: p.y + 2, width: 6, height: 2), RGBA(1, 1, 1, a))
            s.fill(CGRect(x: p.x + 4, y: p.y + 4, width: 2, height: 2), RGBA(1, 1, 1, a))
        }
        for h in cat.hearts {
            let a = 1 - max(0, h.age - 0.8) / 0.6
            heart(at: CGPoint(x: c.x + h.dx, y: c.y + CGFloat(h.age) * 30), alpha: a, on: &s)
        }
        let top = c.y + 14
        if let say = cat.speech {
            bubble(say, bottom: top, centerX: c.x, side: c.x + 36, otherSide: c.x - 36,
                   area: (clip.map { $0.intersection(s.bounds) } ?? s.bounds).insetBy(dx: 2, dy: 2), on: &s)
        } else if cat.asleep {
            let phase = CGFloat(cat.anim.truncatingRemainder(dividingBy: 2.4) / 2.4)
            text("z", at: CGPoint(x: c.x + 10 + phase * 6, y: top - 14 + phase * 10), size: 10, on: &s)
            text("Z", at: CGPoint(x: c.x + 20 + phase * 8, y: top - 4 + phase * 12), size: 13, on: &s)
        }
    }

    /// Küçük balık ödülü. p: balığın sol alt köşesi (kedinin yerel koordinatında)
    private static func fish(_ left: Int, at p: CGPoint, transform t: Affine, on s: inout Surface) {
        let rows = ["X.XXX..", "XXXXXX.", "X.XXXoX"]
        let cut = 7 - [0, 3, 5, 7][min(3, left)]
        let body: UInt32 = 0xFA9E5C, light: UInt32 = 0xFCBB8D, dark: UInt32 = 0x8C451F
        var px = [UInt32](repeating: 0, count: 7 * 3)
        for (j, row) in rows.enumerated() {
            for (i, ch) in row.enumerated() where ch != "." && i >= cut {
                px[j * 7 + i] = ch == "o" ? dark : (j == 0 ? light : body)
            }
        }
        let img = makeImage(px, w: 7, h: 3, scale: 2)
        s.draw(img, in: CGRect(x: p.x, y: p.y, width: 14, height: 6), transform: t)
    }

    // MARK: - Oyuncak, yatak, kap

    /// Oyuncak penceresi: yuvarlanan oyuncak 90°'lik adımlarla döner, gömülüyse toprak tümseği
    static func drawToy(_ toy: Toy, on s: inout Surface) {
        let b = s.bounds
        let img = toy.buried ? ToyArt.mound : ToyArt.image(toy.kind)
        var t = Affine.identity
        t.translate(b.midX, toy.buried ? img.size.height / 2 + 2 : b.midY)
        if toy.kind.rolls && !toy.buried {
            t.rotate(degrees: CGFloat(-90 * quarter(toy.spin)))
        } else if toy.facing < 0 {
            t.scale(-1, 1)
        }
        s.draw(img, in: CGRect(x: -img.size.width / 2, y: -img.size.height / 2, width: img.size.width, height: img.size.height), transform: t)
    }

    static func quarter(_ spin: CGFloat) -> Int {
        guard spin.isFinite else { return 0 }
        return (Int((spin / (.pi / 2)).rounded()) % 4 + 4) % 4
    }

    /// Lazer noktası: parlak kırmızı, çevresinde hafif ışık
    static func drawLaser(on s: inout Surface) {
        let c = CGPoint(x: s.size.width / 2, y: s.size.height / 2)
        s.circle(center: c, radius: 7, RGBA(1, 0.1, 0.1, 0.25))
        s.circle(center: c, radius: 4, RGBA(1, 0.12, 0.1))
        s.circle(center: CGPoint(x: c.x - 1, y: c.y + 1), radius: 1.5, RGBA(1, 0.75, 0.7))
    }

    // MARK: - Ortak parçalar

    static let heartRows = [".XX.XX.", "XXXXXXX", "XXXXXXX", ".XXXXX.", "..XXX..", "...X..."]

    static func heart(at p: CGPoint, alpha: Double, on s: inout Surface) {
        let u: CGFloat = 2
        let ox = (p.x - 3.5 * u).rounded(), oy = p.y.rounded()
        for (j, row) in heartRows.enumerated() {
            for (i, ch) in row.enumerated() where ch == "X" {
                s.fill(CGRect(x: ox + CGFloat(i) * u - 1, y: oy - CGFloat(j) * u - 1, width: u + 2, height: u + 2), RGBA(0.12, 0.07, 0.05, alpha))
            }
        }
        for (j, row) in heartRows.enumerated() {
            for (i, ch) in row.enumerated() where ch == "X" {
                let hi = j == 1 && i == 1
                s.fill(CGRect(x: ox + CGFloat(i) * u, y: oy - CGFloat(j) * u, width: u, height: u),
                       hi ? RGBA(1, 0.75, 0.75, alpha) : RGBA(0.9, 0.2, 0.27, alpha))
            }
        }
    }

    /// Kenarlı yazı (z Z, notalar): p yazının alt ortası
    static func text(_ str: String, at p: CGPoint, size: CGFloat, on s: inout Surface) {
        let m = textMask(str, size: (size * 2).rounded() / 2, bold: true, maxWidth: nil)
        s.drawOutlined(m, at: CGPoint(x: p.x - m.size.width / 2, y: p.y), fill: .white, outline: RGBA(0.1, 0.06, 0.04))
    }

    /// Konuşma balonu: normalde başın üstünde; üstte yer yoksa yana geçer (Mac'tekiyle aynı yerleşim)
    static func bubble(_ str: String, bottom: CGFloat, centerX: CGFloat, side: CGFloat, otherSide: CGFloat,
                       area: CGRect, on s: inout Surface) {
        let maxText = max(60, min(220, area.width - 14))
        let m = textMask(str, size: 12, bold: true, maxWidth: maxText)
        let sz = m.size
        var box = CGRect(x: centerX - sz.width / 2 - 7, y: bottom + 5, width: sz.width + 14, height: sz.height + 8)
        var tail = true
        if box.maxY > area.maxY, !area.isEmpty {
            tail = false
            box.origin.y = min(area.maxY, bottom) - box.height
            box.origin.x = side + box.width <= area.maxX ? side : otherSide - box.width
        }
        box.origin.x = min(max(box.minX, area.minX), area.maxX - box.width)
        box.origin.y = min(max(box.minY, area.minY), area.maxY - box.height)
        box = box.integral
        let tx = min(max(centerX, box.minX + 10), box.maxX - 10)
        if tail {
            s.line(CGPoint(x: tx - 5, y: box.minY + 1), CGPoint(x: tx, y: box.minY - 5), width: 2, ink)
            s.line(CGPoint(x: tx, y: box.minY - 5), CGPoint(x: tx + 5, y: box.minY + 1), width: 2, ink)
        }
        s.roundedRect(box, radius: 6, fill: .white, stroke: ink, lineWidth: 2)
        if tail {
            s.triangle(CGPoint(x: tx - 4, y: box.minY + 1), CGPoint(x: tx, y: box.minY - 4), CGPoint(x: tx + 4, y: box.minY + 1), .white)
        }
        s.draw(m, at: CGPoint(x: box.minX + 7, y: box.minY + 4), color: ink)
    }
}
