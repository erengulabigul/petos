import AppKit

/// Görüntüyü belirleyen her şey: değişmediyse yeniden çizmeye gerek yok (pil tasarrufu)
struct RenderKey: Equatable {
    var frame: Frame
    var carry: Carry
    /// ağızdaki / sarıldığı oyuncak ve yeri
    var toy: ToyKind?
    var toyRect: [Int]
    /// çekiştirmede imlecin yeri (2 pt'lik adımlarla)
    var tug: [Int]
    var facing: CGFloat
    var climbing: Bool
    var climbSide: CGFloat
    var rotation: CGFloat
    var speech: String?
    var clip: NSRect?
    var hearts: [Int]
    var zz: Int
    var look: Look
    /// dans ederken notalar
    var notes: Int
    var overlay: [NSRect]
    /// banyo / tarama efektleri
    var fx: Int
    /// saklanırken örtünün yeri
    var cover: [Int]
    /// kazıp bulduğu hazine (çıkış animasyonu)
    var treasure: Int
}

final class DogView: NSView {
    weak var dog: Dog?
    /// Karamel'in önüne çizilecekler: yatağın ön duvarı, mama kabının önü (görüntü, bu görünümdeki yeri)
    var overlay: (() -> [(NSImage, NSRect)])?
    /// CG ekran koordinatına çevirmek için (y aşağı)
    var toCG: (NSPoint) -> CGPoint = { CGPoint(x: $0.x, y: $0.y) }
    /// Karamel'in bulunduğu ekranın bu görünümdeki kısmı (balon ekran dışına taşmasın)
    var screenClip: NSRect?
    private var drawnKey: RenderKey?

    private var sleepingZ: Bool {
        guard let dog else { return false }
        return dog.state == .sleeping || (dog.state == .inBed && dog.bedMode == .sleep)
    }

    func renderKey() -> RenderKey? {
        guard let dog else { return nil }
        let tr = dog.carriedToyRect()
        let tug = dog.state == .tugging && !dog.tugSolo ? [Int(dog.tugCursor.x / 2), Int(dog.tugCursor.y / 2)] : []
        return RenderKey(frame: dog.frame, carry: dog.carry,
                         toy: dog.carry == .ball ? nil : dog.carriedToy?.kind,
                         toyRect: tr.map { [Int($0.minX * 2), Int($0.minY * 2)] } ?? [],
                         tug: tug,
                         facing: dog.facing,
                         climbing: dog.state == .climbing, climbSide: dog.climbSide,
                         rotation: dog.bodyRotation, speech: dog.speech,
                         clip: dog.speech == nil ? nil : screenClip,
                         hearts: dog.hearts.map { Int($0.age * 30) },
                         zz: dog.speech == nil && sleepingZ ? Int(dog.anim * 8) : 0,
                         look: dog.drawnLook,
                         notes: dog.state == .dancing ? Int(dog.anim * 10) : 0,
                         overlay: overlay?().map { $0.1 } ?? [],
                         fx: dog.state == .grooming ? Int(dog.groomTime * 24) : 0,
                         cover: dog.hideCover.map { [Int($0.minX), Int($0.minY), Int($0.width), Int($0.height)] } ?? [],
                         treasure: treasureAge(dog).map { Int($0 * 20) } ?? -1)
    }

    /// Görüntü değiştiyse yeniden çiz
    func redrawIfNeeded() {
        let k = renderKey()
        if k != drawnKey { needsDisplay = true }
    }

    private var downPoint: NSPoint?
    private(set) var dragging = false
    private var lastDrag: (p: CGPoint, t: TimeInterval)?
    private var dragVel = CGVector.zero

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let dog else { return }
        drawnKey = renderKey()
        NSGraphicsContext.current?.imageInterpolation = .none
        let img = Sprites.image(dog.frame, carry: dog.carry, look: dog.drawnLook)
        let c = NSPoint(x: bounds.midX, y: bounds.midY)
        let grooming = dog.state == .grooming
        if grooming, dog.groom == .bath { drawShower(dog, center: c) }

        // uyurken tilkisine başını yaslar: tilki arkada kalır
        let toyBehind: Bool = { if case .sleep = dog.frame { return dog.cuddling }; return false }()
        if toyBehind { drawToy(dog) }

        NSGraphicsContext.saveGraphicsState()
        // saklambaç: örtünün (pencere / ekran kenarı) arkasında kalan kısım çizilmez
        if let cover = dog.hideCover {
            let o = local(CGPoint(x: cover.minX, y: cover.maxY))
            let path = NSBezierPath(rect: bounds.insetBy(dx: -10, dy: -10))
            path.append(NSBezierPath(rect: NSRect(x: o.x, y: o.y, width: cover.width, height: cover.height)))
            path.windingRule = .evenOdd
            path.addClip()
        }
        let t = NSAffineTransform()
        t.translateX(by: c.x + dog.groomShake, yBy: c.y)
        let rot = dog.bodyRotation
        if rot != 0 {
            // gövdenin ortası etrafında yuvarlan
            let pivot = dog.rotationPivot
            t.translateX(by: 0, yBy: pivot)
            t.rotate(byDegrees: dog.facing < 0 ? rot : -rot)
            t.translateX(by: 0, yBy: -pivot)
        }
        if dog.state == .climbing {
            if dog.climbSide > 0 { t.scaleX(by: -1, yBy: 1) }
            t.rotate(byDegrees: 90)
        } else if dog.facing < 0 {
            t.scaleX(by: -1, yBy: 1)
        }
        t.concat()
        img.draw(in: Sprites.rect(for: img))
        NSGraphicsContext.restoreGraphicsState()

        if !toyBehind { drawToy(dog) }
        if dog.state == .digging || treasureDigging(dog) { drawDirt(dog, center: c) }
        if let age = treasureAge(dog) { drawTreasure(dog, age: age, center: c) }
        if grooming { dog.groom == .bath ? drawBath(dog, center: c) : drawBrush(dog, center: c) }
        for (img, r) in overlay?() ?? [] { img.draw(in: r) }

        // okşanınca kalpler
        for h in dog.hearts {
            let a = CGFloat(1 - max(0, h.age - 0.8) / 0.6)
            drawHeart(at: NSPoint(x: c.x + h.dx, y: c.y + 10 + CGFloat(h.age) * 34), alpha: a)
        }

        let top = c.y + dog.bodyH / 2
        if dog.state == .dancing { drawNotes(dog, center: c) }
        if let text = dog.speech {
            drawBubble(text, bottom: top + 4, centerX: c.x, side: c.x + dog.bodyW / 2 + 4, otherSide: c.x - dog.bodyW / 2 - 4)
        } else if sleepingZ {
            let phase = CGFloat(dog.anim.truncatingRemainder(dividingBy: 2) / 2)
            drawText("z", at: NSPoint(x: c.x + 14 + phase * 6, y: top - 6 + phase * 10), size: 11)
            drawText("Z", at: NSPoint(x: c.x + 26 + phase * 8, y: top + 6 + phase * 12), size: 15)
        }
    }

    /// CG ekran noktasının bu görünümdeki yeri
    func local(_ p: CGPoint) -> NSPoint {
        guard let dog else { return p }
        let c = dog.center
        return NSPoint(x: bounds.midX + p.x - c.x, y: bounds.midY - (p.y - c.y))
    }

    /// Ağızdaki ya da sarıldığı oyuncak; çekiştirirken ağızdan imlece uzanır
    private func drawToy(_ dog: Dog) {
        guard let t = dog.carriedToy, t.kind != .ball else { return }
        if dog.state == .tugging && !dog.tugSolo {
            drawTug(t.kind, from: local(dog.mouth), to: local(dog.tugCursor))
            return
        }
        guard let r = dog.carriedToyRect() else { return }
        let img = ToyArt.image(t.kind)
        let o = local(CGPoint(x: r.minX, y: r.maxY))
        var shake: CGFloat = 0
        if dog.state == .tugging { shake = Int(dog.anim / 0.14) % 2 == 0 ? 2 : -2 }   // kendi kendine sallıyor
        NSGraphicsContext.saveGraphicsState()
        let tr = NSAffineTransform()
        tr.translateX(by: (o.x + r.width / 2).rounded(), yBy: (o.y + r.height / 2).rounded() + shake)
        if dog.facing < 0 { tr.scaleX(by: -1, yBy: 1) }
        tr.concat()
        img.draw(in: NSRect(x: -r.width / 2, y: -r.height / 2, width: r.width, height: r.height))
        NSGraphicsContext.restoreGraphicsState()
    }

    /// Dans ederken başın üstünden yükselen notalar
    private func drawNotes(_ dog: Dog, center c: NSPoint) {
        for i in 0..<2 {
            let ph = CGFloat((dog.anim / 1.6 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1))
            let side: CGFloat = i == 0 ? 1 : -1
            let x = c.x + side * (18 + ph * 10) + dog.facing * 10
            let y = c.y + 22 + ph * 34
            drawText(i == 0 ? "♪" : "♫", at: NSPoint(x: x, y: y), size: 13 + (1 - ph) * 2)
        }
    }

    // MARK: Banyo ve tarama

    private static let foamSpots: [(CGFloat, CGFloat, CGFloat)] = [
        (-6, 8, 7), (8, 12, 6), (-20, 4, 6), (20, 20, 7), (-2, 18, 5), (14, 2, 5), (-14, 14, 6),
        (26, 30, 6), (2, 0, 5), (-26, 10, 5), (10, 24, 5), (-10, -4, 4), (30, 22, 4), (18, 34, 5),
    ]

    private func px2(_ v: CGFloat) -> CGFloat { (v / 2).rounded() * 2 }

    /// Banyo başında yukarıdan su
    private func drawShower(_ dog: Dog, center c: NSPoint) {
        let t = dog.groomTime
        guard t > 0.3, t < Dog.bathFoam - 0.2 else { return }
        let water = NSColor(srgbRed: 0.45, green: 0.72, blue: 0.95, alpha: 0.9)
        water.setFill()
        let top = c.y + 95, bottom = c.y + 14
        for i in 0..<9 {
            let ph = CGFloat((t * 2.2 + Double((i * 5) % 9) / 9).truncatingRemainder(dividingBy: 1))
            let x = c.x + dog.facing * 6 + CGFloat(i - 4) * 5
            let y = top - (top - bottom) * ph
            NSRect(x: px2(x), y: px2(y), width: 2, height: 6).fill()
        }
    }

    /// Köpük baloncukları, silkelenince sıçrayan damlalar, sonunda parıltı
    private func drawBath(_ dog: Dog, center c: NSPoint) {
        let t = dog.groomTime
        if t < Dog.bathShake {
            // köpük: zamanla çoğalır, silkelenince söner
            var n = min(DogView.foamSpots.count, Int(t * 4))
            if t > Dog.bathFoam { n = Int(CGFloat(n) * CGFloat(1 - (t - Dog.bathFoam) / (Dog.bathShake - Dog.bathFoam))) }
            for (i, s) in DogView.foamSpots.prefix(n).enumerated() {
                let wob = CGFloat(sin(t * 5 + Double(i))) * 1.2
                let r = s.2 + wob
                let p = NSPoint(x: c.x + dog.facing * (s.0 - 6) + dog.groomShake, y: c.y - 10 + s.1)
                let rect = NSRect(x: px2(p.x - r), y: px2(p.y - r), width: px2(r * 2), height: px2(r * 2))
                NSColor(srgbRed: 0.78, green: 0.86, blue: 0.95, alpha: 1).setFill()
                NSBezierPath(ovalIn: rect.insetBy(dx: -1, dy: -1)).fill()
                NSColor.white.setFill()
                NSBezierPath(ovalIn: rect).fill()
                NSColor(srgbRed: 0.86, green: 0.93, blue: 1, alpha: 1).setFill()
                NSRect(x: rect.minX + 2, y: rect.maxY - 4, width: 2, height: 2).fill()
            }
        }
        if t > Dog.bathFoam, t < Dog.bathShake + 0.6 {
            // silkelenme: damlalar her yöne
            NSColor(srgbRed: 0.42, green: 0.7, blue: 0.96, alpha: 1).setFill()
            for i in 0..<14 {
                let ang = Double(i) / 14 * 2 * .pi + 0.3
                let ph = CGFloat(((t - Dog.bathFoam) * 1.6 + Double(i % 3) * 0.33).truncatingRemainder(dividingBy: 1))
                let d = 24 + ph * 46
                let x = c.x + CGFloat(cos(ang)) * d * 1.3
                let y = c.y + 4 + CGFloat(sin(ang)) * d * 0.8 - ph * ph * 16
                NSRect(x: px2(x), y: px2(y), width: 4, height: 4).fill()
            }
        }
        if t > Dog.bathShake {
            // parıltı
            let ph = CGFloat((t - Dog.bathShake) / (Dog.bathEnd - Dog.bathShake))
            for (i, s) in [(-24.0, 22.0), (22.0, 30.0), (30.0, 6.0), (-30.0, -2.0), (4.0, 36.0)].enumerated() {
                let blink = Int((t * 6) + Double(i)) % 3 != 0
                guard blink else { continue }
                drawSparkle(at: NSPoint(x: c.x + CGFloat(s.0), y: c.y + CGFloat(s.1) + ph * 6))
            }
        }
    }

    private func drawSparkle(at p: NSPoint) {
        let x = px2(p.x), y = px2(p.y)
        NSColor(srgbRed: 1, green: 0.93, blue: 0.55, alpha: 1).setFill()
        NSRect(x: x - 2, y: y - 6, width: 4, height: 12).fill()
        NSRect(x: x - 6, y: y - 2, width: 12, height: 4).fill()
        NSColor.white.setFill()
        NSRect(x: x - 2, y: y - 2, width: 4, height: 4).fill()
    }

    /// Tarama: sırtında gidip gelen fırça, uçuşan tüyler
    private func drawBrush(_ dog: Dog, center c: NSPoint) {
        let t = dog.groomTime
        guard t < Dog.brushEnd - 1 else { return }
        let bx = c.x - dog.facing * 4 + CGFloat(sin(t * 5)) * 18
        let by = c.y - 4
        // sap (kahverengi) ve kıllar (koyu)
        NSColor(srgbRed: 0.24, green: 0.13, blue: 0.06, alpha: 1).setFill()
        NSRect(x: px2(bx - 12), y: px2(by + 2), width: 26, height: 10).fill()
        NSColor(srgbRed: 0.62, green: 0.38, blue: 0.2, alpha: 1).setFill()
        NSRect(x: px2(bx - 10), y: px2(by + 4), width: 22, height: 6).fill()
        NSColor(srgbRed: 0.78, green: 0.52, blue: 0.3, alpha: 1).setFill()
        NSRect(x: px2(bx - 10), y: px2(by + 8), width: 22, height: 2).fill()
        NSColor(srgbRed: 0.24, green: 0.13, blue: 0.06, alpha: 1).setFill()
        for k in 0..<6 { NSRect(x: px2(bx - 10 + CGFloat(k) * 4), y: px2(by - 2), width: 2, height: 4).fill() }
        // uçuşan tüyler
        NSColor(srgbRed: 0.94, green: 0.67, blue: 0.34, alpha: 1).setFill()
        for i in 0..<4 {
            let ph = CGFloat((t * 1.3 + Double(i) * 0.25).truncatingRemainder(dividingBy: 1))
            let x = c.x + CGFloat(i * 9 - 14) + ph * 10 * (i % 2 == 0 ? 1 : -1)
            let y = by + 12 + ph * 30
            NSRect(x: px2(x), y: px2(y), width: 2, height: 2).fill()
        }
    }

    /// Kazarken ön patilerin arasından geriye toprak sıçrar
    private func drawDirt(_ dog: Dog, center c: NSPoint) {
        let ground = c.y - dog.bodyH / 2
        let colors = [NSColor(srgbRed: 0.48, green: 0.29, blue: 0.16, alpha: 1), NSColor(srgbRed: 0.6, green: 0.38, blue: 0.22, alpha: 1)]
        for i in 0..<4 {
            let ph = (dog.anim / 0.5 + Double(i) * 0.25).truncatingRemainder(dividingBy: 1)
            let fx = CGFloat(22 - ph * 80 - Double(i) * 2)       // ön patilerden karnın altından geriye
            let fy = CGFloat(2 + 10 * ph * (1 - ph) * 4 * (0.6 + Double(i % 2) * 0.4))
            let x = (c.x + dog.facing * fx) / 2, y = (ground + fy) / 2
            colors[i % 2].setFill()
            NSRect(x: x.rounded() * 2, y: y.rounded() * 2, width: 4, height: 4).fill()
        }
    }

    // MARK: Hazine

    static let treasureShown = 2.8

    private func treasureDigging(_ dog: Dog) -> Bool {
        dog.state == .trick && dog.trick == .treasure && dog.trickTime >= Dog.sniffTime && dog.trickTime < Dog.digEnd
    }

    /// Hazine bulunalı kaç saniye oldu (gösterilmiyorsa nil)
    private func treasureAge(_ dog: Dog) -> Double? {
        guard let f = dog.foundTreasure else { return nil }
        let age = dog.clock - f.at
        return age >= 0 && age < DogView.treasureShown ? age : nil
    }

    /// Patilerin önünde küçük bir toprak tümseği; hazine içinden fırlayıp havada parlar
    private func drawTreasure(_ dog: Dog, age: Double, center c: NSPoint) {
        guard let t = dog.foundTreasure?.item else { return }
        let ground = px2(c.y - dog.bodyH / 2)
        let x = px2(c.x + dog.facing * 56)
        // tümsek
        let dark = NSColor(srgbRed: 0.42, green: 0.26, blue: 0.14, alpha: 1)
        let light = NSColor(srgbRed: 0.58, green: 0.38, blue: 0.22, alpha: 1)
        dark.setFill()
        NSRect(x: x - 10, y: ground, width: 20, height: 2).fill()
        NSRect(x: x - 6, y: ground + 2, width: 12, height: 2).fill()
        light.setFill()
        NSRect(x: x - 4, y: ground + 4, width: 6, height: 2).fill()
        // hazine: önce yukarı fırlar, sonra süzülür, sonunda solar
        let rise = min(1, age / 0.35)
        let y = ground + 4 + CGFloat(rise * (2 - rise)) * 18 + CGFloat(sin(age * 5)) * 1.5
        let alpha = CGFloat(min(1, max(0, (DogView.treasureShown - age) / 0.5)))
        let font = NSFont.systemFont(ofSize: 22)
        let str = NSAttributedString(string: t.emoji, attributes: [.font: font])
        let sz = str.size()
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.cgContext.setAlpha(alpha)
        str.draw(at: NSPoint(x: x - sz.width / 2, y: y))
        // parıltı (nadirlerde daha çok)
        let n = t.rarity == .rare ? 4 : 2
        for i in 0..<n {
            let a = age * 3 + Double(i) * 2 * .pi / Double(n)
            let r: CGFloat = 18 + CGFloat(i % 2) * 4
            drawSparkle(at: NSPoint(x: x + CGFloat(cos(a)) * r, y: y + sz.height / 2 + CGFloat(sin(a)) * r))
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    /// Çekiştirme: ağızdan imlece gergin bir halat ya da uzayan bir tilki
    private func drawTug(_ kind: ToyKind, from a: NSPoint, to b0: NSPoint) {
        var dx = b0.x - a.x, dy = b0.y - a.y
        var len = hypot(dx, dy)
        let maxLen = Dog.tugReach + 24
        if len > maxLen { dx *= maxLen / len; dy *= maxLen / len; len = maxLen }
        let b = NSPoint(x: a.x + dx, y: a.y + dy)
        if kind == .rope {
            // 2 pt'lik pikseller: önce koyu kenar, sonra renkli örgü
            let n = max(1, Int(len / 2))
            func pts() -> [NSPoint] {
                (0...n).map { i in
                    let f = CGFloat(i) / CGFloat(n)
                    return NSPoint(x: ((a.x + dx * f) / 2).rounded() * 2, y: ((a.y + dy * f) / 2).rounded() * 2)
                }
            }
            let p = pts()
            NSColor(srgbRed: 0.24, green: 0.13, blue: 0.06, alpha: 1).setFill()
            for q in p { NSRect(x: q.x - 3, y: q.y - 3, width: 6, height: 6).fill() }
            for (i, q) in p.enumerated() {
                let c = ToyArt.ropeColors[(i / 2) % 3]
                NSColor(srgbRed: CGFloat((c >> 16) & 0xFF) / 255, green: CGFloat((c >> 8) & 0xFF) / 255,
                        blue: CGFloat(c & 0xFF) / 255, alpha: 1).setFill()
                NSRect(x: q.x - 2, y: q.y - 2, width: 4, height: 4).fill()
            }
            // imlecin tuttuğu uçtaki düğüm
            drawKnot(at: b)
            return
        }
        // tilki: ortada, ağızla imleç arasında gerilir (en çok %40 uzar)
        let img = ToyArt.image(kind)
        let stretch = min(1.4, max(1, len / (img.size.width * 0.8)))
        var ang = atan2(dy, dx)
        let flip = dx < 0
        if flip { ang -= .pi }
        ang = (ang / (.pi / 12)).rounded() * (.pi / 12)   // 15°'lik adımlar: pikseller keskin kalsın
        NSGraphicsContext.saveGraphicsState()
        let tr = NSAffineTransform()
        tr.translateX(by: ((a.x + b.x) / 2).rounded(), yBy: ((a.y + b.y) / 2).rounded())
        tr.rotate(byRadians: ang)
        // tilkinin başı imlece doğru (kuyruğundan çekiştiriyor)
        tr.scaleX(by: (flip ? -1 : 1) * stretch, yBy: 1 / stretch.squareRoot())
        tr.concat()
        img.draw(in: NSRect(x: -img.size.width / 2, y: -img.size.height / 2, width: img.size.width, height: img.size.height))
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawKnot(at p: NSPoint) {
        let x = (p.x / 2).rounded() * 2, y = (p.y / 2).rounded() * 2
        NSColor(srgbRed: 0.24, green: 0.13, blue: 0.06, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: x - 6, y: y - 6, width: 12, height: 12)).fill()
        NSColor(srgbRed: 0.9, green: 0.88, blue: 0.81, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: x - 4, y: y - 4, width: 8, height: 8)).fill()
    }

    /// Konuşma balonu: normalde başın üstünde. Üstte yer yoksa (menü çubuğunun hemen altı) yana geçer.
    /// side / otherSide: yana geçerken balonun yaslanacağı x (önce sağ, sığmazsa sol)
    private func drawBubble(_ s: String, bottom: CGFloat, centerX: CGFloat, side: CGFloat, otherSide: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .bold),
            .foregroundColor: NSColor(srgbRed: 0.24, green: 0.13, blue: 0.06, alpha: 1),
        ]
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.lineBreakMode = .byWordWrapping
        var at = attrs
        at[.paragraphStyle] = para
        let str = NSAttributedString(string: s, attributes: at)
        // balonun kalabileceği alan: panel ∩ ekran
        let area = (screenClip.map { $0.intersection(bounds) } ?? bounds).insetBy(dx: 2, dy: 2)
        // uzun sözler alt satıra geçer: balon hiçbir zaman alandan geniş olmaz
        let maxText = max(60, min(220, area.width - 14))
        let fit = str.boundingRect(with: NSSize(width: maxText, height: 400), options: [.usesLineFragmentOrigin])
        let sz = NSSize(width: ceil(min(fit.width, maxText)), height: ceil(fit.height))
        var box = NSRect(x: centerX - sz.width / 2 - 7, y: bottom + 5, width: sz.width + 14, height: sz.height + 8)
        var tail = true
        if box.maxY > area.maxY, !area.isEmpty {
            // üstte yer yok: başın yanına
            tail = false
            box.origin.y = min(area.maxY, bottom) - box.height
            box.origin.x = side + box.width <= area.maxX ? side : otherSide - box.width
        }
        box.origin.x = min(max(box.minX, area.minX), area.maxX - box.width)
        box.origin.y = min(max(box.minY, area.minY), area.maxY - box.height)
        box = box.integral
        let path = NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6)
        let tx = min(max(centerX, box.minX + 10), box.maxX - 10)
        if tail {
            // kuyruk (köpeğe doğru küçük üçgen)
            path.move(to: NSPoint(x: tx - 5, y: box.minY + 1))
            path.line(to: NSPoint(x: tx, y: box.minY - 5))
            path.line(to: NSPoint(x: tx + 5, y: box.minY + 1))
        }
        NSColor.white.setFill()
        path.fill()
        NSColor(srgbRed: 0.24, green: 0.13, blue: 0.06, alpha: 1).setStroke()
        path.lineWidth = 2
        path.stroke()
        if tail {
            NSColor.white.setFill()
            NSRect(x: tx - 4, y: box.minY - 0.5, width: 8, height: 2.5).fill()
        }
        str.draw(with: NSRect(x: box.minX + 7, y: box.minY + 4, width: sz.width, height: sz.height),
                 options: [.usesLineFragmentOrigin])
    }

    private static let heartRows = [".XX.XX.", "XXXXXXX", "XXXXXXX", ".XXXXX.", "..XXX..", "...X..."]

    private func drawHeart(at p: NSPoint, alpha: CGFloat) {
        let u: CGFloat = 2
        let rows = DogView.heartRows
        let ox = (p.x - 3.5 * u).rounded(), oy = (p.y).rounded()
        NSColor(srgbRed: 0.12, green: 0.07, blue: 0.05, alpha: alpha).setFill()
        for (j, row) in rows.enumerated() {
            for (i, ch) in row.enumerated() where ch == "X" {
                NSRect(x: ox + CGFloat(i) * u - 1, y: oy - CGFloat(j) * u - 1, width: u + 2, height: u + 2).fill()
            }
        }
        for (j, row) in rows.enumerated() {
            for (i, ch) in row.enumerated() where ch == "X" {
                let hi = j == 1 && i == 1
                (hi ? NSColor(srgbRed: 1, green: 0.75, blue: 0.75, alpha: alpha)
                    : NSColor(srgbRed: 0.9, green: 0.2, blue: 0.27, alpha: alpha)).setFill()
                NSRect(x: ox + CGFloat(i) * u, y: oy - CGFloat(j) * u, width: u, height: u).fill()
            }
        }
    }

    private func drawText(_ s: String, at p: NSPoint, size: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: size, weight: .heavy),
            .foregroundColor: NSColor.white,
            .strokeColor: NSColor.black,
            .strokeWidth: -4.0,
        ]
        let str = NSAttributedString(string: s, attributes: attrs)
        let sz = str.size()
        str.draw(at: NSPoint(x: p.x - sz.width / 2, y: p.y))
    }

    // MARK: - Fare: tıkla = havla, sürükle = kucakla ve fırlat, oyuncağından tut = çekiştir

    /// Ağzındaki oyuncaktan tutulup sürükleniyor
    private(set) var tugDrag = false
    private var downOnToy = false

    override func mouseDown(with event: NSEvent) {
        downPoint = NSEvent.mouseLocation
        dragging = false
        tugDrag = false
        dragVel = .zero
        lastDrag = nil
        downOnToy = false
        if let dog, let r = dog.carriedToyRect(), dog.carriedToy?.kind.tuggable == true {
            downOnToy = r.insetBy(dx: -4, dy: -4).contains(toCG(NSEvent.mouseLocation))
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dog, let start = downPoint else { return }
        let m = NSEvent.mouseLocation
        let p = toCG(m)
        if !dragging && !tugDrag, hypot(m.x - start.x, m.y - start.y) > 4 {
            if downOnToy, dog.startTug(cursor: p) {
                tugDrag = true
            } else {
                dragging = true
                dog.grab()
            }
        }
        guard dragging || tugDrag else { return }
        let now = event.timestamp
        if let last = lastDrag, now > last.t {
            let dt = now - last.t
            let v = CGVector(dx: (p.x - last.p.x) / dt, dy: (p.y - last.p.y) / dt)
            dragVel = CGVector(dx: dragVel.dx * 0.5 + v.dx * 0.5, dy: dragVel.dy * 0.5 + v.dy * 0.5)
        }
        lastDrag = (p, now)
        if tugDrag {
            dog.tugMove(to: p)
            // kullanıcı kazandıysa oyuncak artık imleçte
            if dog.tugUserWon, let t = dog.toys.first(where: { $0.held }) {
                t.x = p.x; t.y = p.y
            }
        } else {
            dog.hold(at: p)
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard let dog else { return }
        if tugDrag {
            if dog.tugUserWon, let t = dog.toys.first(where: { $0.held }) {
                dog.tugUserWon = false
                t.throwFrom(CGPoint(x: t.x, y: t.y), velocity: dragVel)
            } else {
                dog.endTug(dogKeeps: true)
            }
        } else if dragging {
            dog.release(velocity: dragVel)
        } else {
            dog.poke()
        }
        dragging = false
        tugDrag = false
        downPoint = nil
    }
}
