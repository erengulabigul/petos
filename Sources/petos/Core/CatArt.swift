import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Reçel'in (İran kedisi) kareleri
enum CatFrame: Hashable {
    case stand(Int)     // 0..<2 kuyruk ucu kıpırdar
    case blink
    case walk(Int)      // 0..<CatArt.walkFrames
    case sit(Int)       // 0..<2 kuyruk ucu kıpırdar
    case loaf(Int)      // 0..<2 patiler altında "ekmek" duruşu; 1 = gözler kısık
    case sleep(Int)     // 0..<2 kıvrılmış uyuyor, nefes
    case groom(Int)     // 0..<2 patisini yalıyor
    case hiss           // sırt kambur, tüyler kabarık, tıslıyor
    case swat(Int)      // 0..<2 pati savuruyor
    case stretch        // gerinme
    case yawn           // esneme
    case purr(Int)      // 0..<2 sevilirken gözleri kapalı mırlıyor
    case jump           // havada: bacaklar uzanmış
    case held           // kucakta, kulaklar geride
    case eat(Int)       // 0..<2 çömelmiş, başı aşağıda yiyor
}

struct CatPose {
    enum Eyes { case open, half, closed, wide }
    enum Mouth { case closed, hiss, lick, yawn }
    var origin = V2(30, 35.0)    // gövde merkezi
    var pitch = 0.0              // - = ön kısım yukarı
    var arch = 0.0               // sırt kamburu
    var puff = 0.0               // kabarma (0..1)
    var headOffset = V2(0, 0)
    var headRot = 0.0
    var earsBack = false
    var eyes = Eyes.half
    var mouth = Mouth.closed
    var tailA = -2.35            // kuyruğun kökteki açısı (y aşağı; -π/2 = yukarı)
    var tailCurl = 1.1           // uca doğru toplam kıvrılma
    var tailFront = false        // kuyruk gövdenin önünden dolanıyor (oturma, ekmek)
    var hideLegs = false
    var curled = false
    var breathe = 0.0
    // yakın ön, uzak ön, yakın arka, uzak arka
    var legs: [LegPose] = []
}

enum CatArt {
    static let walkFrames = 8
    static let stride = 6.0
    static let duty = 0.65
    /// Bir yürüme döngüsünde gövdenin aldığı yol (punto)
    static var cycleDistance: CGFloat { CGFloat(stride / duty / Sprites.unit) * Sprites.scale }

    private static var cache: [CatFrame: PetImage] = [:]

    /// Çıngıraklı tasma (nil = tasmasız). Değişince kareler yeniden çizilir.
    static var collar: WearColor? {
        didSet { if collar != oldValue { cache = [:] } }
    }
    /// Tüylerin dağınıklığı (0 bakımlı … 2 keçeleşmiş). Değişince kareler yeniden çizilir.
    static var mess = 0 {
        didSet { if mess != oldValue { cache = [:] } }
    }

    static func image(_ f: CatFrame) -> PetImage {
        if let img = cache[f] { return img }
        var c = Canvas()
        CatRig.draw(CatRig.pose(for: f), on: &c)
        let img = c.makeImage(scale: Sprites.scale)
        cache[f] = img
        return img
    }
}

enum CatRig {
    static let ground = Rig.groundY
    static let rump = V2(-6, -0.6), mid = V2(0, 0), chest = V2(6, 0.6)
    static let shoulder = V2(10.8, 2.5), hip = V2(-11.6, 2.0)
    static let headAnchor = V2(12.5, -5.5), tailRoot = V2(-12.5, -3)
    static let headScale = 1.3
    static let furMats: Set<Mat> = [.catWhite, .catFar, .catGrey, .catCream, .catTan]
    static let frontLen = (5.8, 5.6), hindLen = (6.2, 5.6)

    static let layerFarHind = 1, layerFarFront = 2, layerTail = 3, layerBody = 4,
               layerNearHind = 5, layerNearFront = 6, layerFarEar = 7, layerHead = 8, layerEar = 9

    /// Gövdeye göre nokta (kambur, sırtın ortasını yukarı iter)
    static func body(_ p: CatPose, _ v: V2) -> V2 {
        let k = max(0, 1 - (v.x / 9) * (v.x / 9))
        return p.origin + rotate(v + V2(0, -p.arch * k), p.pitch)
    }

    static func neutralLegs(_ p: CatPose) -> [LegPose] {
        let s = body(p, shoulder), h = body(p, hip)
        return [LegPose(paw: V2(s.x + 1, ground)), LegPose(paw: V2(s.x - 2, ground)),
                LegPose(paw: V2(h.x + 0.5, ground)), LegPose(paw: V2(h.x + 3, ground))]
    }

    static func gait(_ ph: Double) -> (Double, Double) {
        let L = CatArt.stride, duty = CatArt.duty
        if ph < duty { return (L / 2 - L * ph / duty, 0) }
        let s = (ph - duty) / (1 - duty)
        let e = s * s * (3 - 2 * s)
        return (-L / 2 + L * e, sin(.pi * s))
    }

    // MARK: Pozlar

    static func pose(for f: CatFrame) -> CatPose {
        var p = CatPose()
        switch f {
        case .stand(let k):
            p.tailCurl = k == 0 ? 1.9 : 2.3
            p.legs = neutralLegs(p)
        case .blink:
            p.eyes = .closed
            p.legs = neutralLegs(p)
        case .walk(let i):
            let t = Double(i) / Double(CatArt.walkFrames)
            p.origin.y += 0.35 * sin(4 * .pi * t)
            p.headOffset = V2(0.5, 1.2 + 0.3 * sin(4 * .pi * t + 1))
            p.tailA = -1.95
            p.tailCurl = 2.0 + 0.3 * sin(2 * .pi * t)
            p.eyes = .open
            let s = body(p, shoulder), h = body(p, hip)
            // yanal sıra: yakın arka, yakın ön, uzak arka, uzak ön
            let phases = [0.25, 0.75, 0.0, 0.5]
            let roots = [s.x + 1, s.x - 2, h.x + 0.5, h.x + 3]
            p.legs = (0..<4).map { k in
                let (dx, lift) = gait((t + phases[k]).truncatingRemainder(dividingBy: 1))
                return LegPose(paw: V2(roots[k] + dx, ground - lift * (k < 2 ? 3.2 : 2.6)))
            }
        case .sit(let k):
            sitBase(&p)
            p.tailCurl = k == 0 ? -0.4 : -0.8
        case .loaf(let k):
            p.origin = V2(30, ground - 6.6)
            p.hideLegs = true
            p.headOffset = V2(-0.5, 1.2)
            p.eyes = k == 0 ? .half : .closed
            p.tailFront = true
            p.tailCurl = -0.4
            p.legs = neutralLegs(p)
        case .sleep(let k):
            p.curled = true
            p.eyes = .closed
            p.breathe = Double(k)
            p.legs = neutralLegs(p)
        case .groom(let k):
            sitBase(&p)
            p.headRot = 0.18
            p.headOffset += V2(0.5, 1.0)
            p.eyes = .closed
            p.mouth = k == 1 ? .lick : .closed
            let m = head(p) + rotate(V2(1.4, 4.4) * headScale, p.headRot)
            p.legs[0] = LegPose(paw: m + V2(0.5, k == 1 ? 1.4 : 2.4))
        case .hiss:
            p.origin.y -= 1.0
            p.arch = 4.5
            p.puff = 1
            p.earsBack = true
            p.eyes = .wide
            p.mouth = .hiss
            p.headOffset = V2(1, 3)
            p.tailA = -1.75; p.tailCurl = 0.3
            p.legs = neutralLegs(p)
        case .swat(let k):
            sitBase(&p)
            p.earsBack = true
            p.eyes = .wide
            p.mouth = k == 0 ? .hiss : .closed
            let s = body(p, shoulder)
            p.legs[0] = LegPose(paw: s + (k == 0 ? V2(8, -6) : V2(11, -1)))
        case .stretch:
            p.pitch = 0.42
            p.origin = V2(27, 35.5)
            p.headOffset = V2(1, 2.5)
            p.eyes = .closed
            p.tailA = -2.2; p.tailCurl = 1.4
            let s = body(p, shoulder), h = body(p, hip)
            p.legs = [LegPose(paw: V2(s.x + 9, ground)), LegPose(paw: V2(s.x + 6, ground)),
                      LegPose(paw: V2(h.x + 0.5, ground)), LegPose(paw: V2(h.x + 3, ground))]
        case .purr(let k):
            sitBase(&p)
            p.eyes = .closed
            p.headRot = k == 0 ? -0.08 : 0.04
            p.tailCurl = k == 0 ? -0.5 : -0.7
        case .jump:
            p.pitch = -0.2
            p.eyes = .wide
            p.tailA = -2.4; p.tailCurl = 0.9
            let s = body(p, shoulder), h = body(p, hip)
            p.legs = [LegPose(paw: s + V2(6, 7)), LegPose(paw: s + V2(4, 7.5)),
                      LegPose(paw: h + V2(-6, 7.5)), LegPose(paw: h + V2(-4, 8))]
        case .held:
            p.eyes = .wide
            p.earsBack = true
            p.tailA = 2.3; p.tailCurl = -0.4
            let s = body(p, shoulder), h = body(p, hip)
            p.legs = [LegPose(paw: s + V2(1, 9.5)), LegPose(paw: s + V2(-1.5, 9.5)),
                      LegPose(paw: h + V2(1.5, 9.5)), LegPose(paw: h + V2(3.5, 9.5))]
        case .eat(let k):
            // çömelmiş: ön ayaklar kırık, popo biraz yukarıda, başı kaba eğik
            p.origin = V2(29, 37.2)
            p.pitch = 0.2
            p.headOffset = V2(1.6, 5.4 + (k == 1 ? 0.5 : 0))
            p.headRot = 0.28
            p.eyes = .closed
            p.mouth = k == 1 ? .lick : .closed
            p.tailA = -2.9; p.tailCurl = 0.6
            let s = body(p, shoulder), h = body(p, hip)
            p.legs = [LegPose(paw: V2(s.x + 2, ground)), LegPose(paw: V2(s.x - 1, ground)),
                      LegPose(paw: V2(h.x + 2.5, ground)), LegPose(paw: V2(h.x + 5, ground))]
        case .yawn:
            sitBase(&p)
            p.headRot = -0.15
            p.eyes = .closed
            p.mouth = .yawn
        }
        return p
    }

    /// Oturuş: göğüs dik, ön bacaklar düz, popo yerde, kuyruk önden dolanır
    static func sitBase(_ p: inout CatPose) {
        p.origin = V2(29, 37.4)
        p.pitch = -0.85
        p.headOffset = V2(1.0, 2.0)
        p.tailFront = true
        p.tailCurl = -0.4
        let s = body(p, shoulder), h = body(p, hip)
        p.legs = [LegPose(paw: V2(s.x + 0.8, ground)), LegPose(paw: V2(s.x - 1.8, ground)),
                  LegPose(paw: V2(h.x + 10, ground)), LegPose(paw: V2(h.x + 12, ground))]
    }

    static func head(_ p: CatPose) -> V2 { body(p, headAnchor) + p.headOffset }

    // MARK: Çizim

    static func draw(_ p: CatPose, on c: inout Canvas) {
        if p.curled { drawCurled(p, &c); return }
        let fat = 1 + 0.14 * p.puff
        let raised = !p.hideLegs && p.legs[0].paw.y < ground - 3
        // 1) uzak bacaklar
        if !p.hideLegs {
            drawLeg(p, p.legs[3], front: false, .catFar, layerFarHind, &c)
            drawLeg(p, p.legs[1], front: true, .catFar, layerFarFront, &c)
        }
        // 2) kuyruk (arkada)
        if !p.tailFront { drawTail(p, &c) }
        // 3) gövde: tıknaz, yuvarlak; kabarık "pantolon" ve boyun yelesi
        c.ellipse(body(p, rump), V2(7.4, 6.6) * fat, rot: p.pitch, .catWhite, layer: layerBody)
        c.ellipse(body(p, mid), V2(8.0, 6.3) * fat, rot: p.pitch, .catWhite, layer: layerBody)
        c.ellipse(body(p, chest), V2(6.8, 6.6) * fat, rot: p.pitch, .catWhite, layer: layerBody)
        c.ellipse(body(p, V2(-10.4, 1.8)), V2(4.8, 5.6) * fat, rot: p.pitch, .catWhite, layer: layerBody)
        c.ellipse(body(p, V2(8.6, -0.5)), V2(4.8, 6.4) * fat, rot: p.pitch, .catWhite, layer: layerBody)
        c.shadeFur(of: layerBody)
        // 4) yakın bacaklar: gövdenin içinde kalan kısım gövdeye karışır
        if !p.hideLegs {
            let bodyLayer = c.layer, bodyTone = c.tone
            drawLeg(p, p.legs[2], front: false, .catWhite, layerNearHind, &c)
            if !raised { drawLeg(p, p.legs[0], front: true, .catWhite, layerNearFront, &c) }
            for l in [layerFarHind, layerFarFront, layerNearHind, layerNearFront] { c.shadeRows(of: l) }
            for i in 0..<c.layer.count where bodyLayer[i] == layerBody
                && (c.layer[i] == layerNearHind || c.layer[i] == layerNearFront) {
                c.layer[i] = layerBody; c.tone[i] = bodyTone[i]; c.mat[i] = .catWhite
            }
            c.inkEdges(of: layerFarHind, against: [layerNearHind, layerNearFront])
            c.inkEdges(of: layerFarFront, against: [layerNearHind, layerNearFront])
        } else {
            // ekmek duruşu: göğsün altından iki pati ucu görünür
            let pc = body(p, chest) + V2(5.0, 5.6)
            c.ellipse(pc, V2(2.6, 1.5), .catWhite, layer: layerNearFront, bias: 1)
            c.ellipse(pc + V2(-3.0, 0.4), V2(2.4, 1.3), .catFar, layer: layerFarFront)
        }
        // lekeler: sırtta gri eyer, popoda krem, arada açık kahve benekler
        c.paint(layerBody, frame: (body(p, .zero), p.pitch), seed: 3) { v in
            if inside(v, V2(-2.5, -6.2), V2(7.2, 3.2)) { return .catGrey }
            if inside(v, V2(-10, -3.8), V2(4.2, 4.4)) { return inside(v, V2(-10.5, -5.2), V2(1.8, 1.4)) ? .catTan : .catCream }
            return nil
        }
        if p.tailFront { drawTail(p, &c) }
        // 5) kafa
        drawHead(p, &c)
        // kalkık ön pati (yalanma, pati savurma) kafanın ve gövdenin önünde, konturla ayrılır
        if raised {
            drawLeg(p, p.legs[0], front: true, .catWhite, layerNearFront, &c, raised: true)
            c.shadeRows(of: layerNearFront)
            c.darkenEdges(of: layerNearFront)
        }
        // 6) uzun tüy saçağı (siluet)
        c.fringe(c.layer.indices.filter { furMats.contains(c.mat[$0]) }, anchor: Canvas.px(p.origin),
                 groundRow: Canvas.px(V2(0, ground)).1, hangOnly: [layerHead, layerEar, layerFarEar])
        if CatArt.mess > 0 { c.matted(CatArt.mess, anchor: Canvas.px(p.origin), groundRow: Canvas.px(V2(0, ground)).1) }
    }

    static func inside(_ v: V2, _ c: V2, _ r: V2) -> Bool {
        let d = (v - c) / r
        return d.x * d.x + d.y * d.y <= 1
    }

    /// Bacak: kök → eklem → pati. Hedef erişilemeyecek kadar uzaksa (oturuşta ön bacak) düz çizilir.
    static func drawLeg(_ p: CatPose, _ leg: LegPose, front: Bool, _ m: Mat, _ l: Int, _ c: inout Canvas,
                        raised: Bool = false) {
        let root = body(p, front ? shoulder : hip) + (l == layerFarFront ? V2(-2, 0) : l == layerFarHind ? V2(2.5, 0) : .zero)
        let (l1, l2) = front ? frontLen : hindLen
        let target = leg.paw + V2(0, -1.2)
        var (j, paw) = Rig.ik(root, target, l1, l2, bend: front ? 1 : -1)
        if length(target - root) > l1 + l2 - 0.2 { paw = target; j = root + (target - root) * 0.5 }
        if !raised { c.capsule(root, j, front ? 2.7 : 3.4, m, layer: l) }
        else { c.capsule(j + (root - j) * 0.4, j, 2.4, m, layer: l) }
        c.capsule(j, paw, front ? 2.1 : 2.2, m, layer: l)
        c.ellipse(paw + V2(0.7, 0.2), V2(2.3, 1.5), m, layer: l)
    }

    /// Gür, tüylü kuyruk: kökten uca kıvrılan ellips zinciri; kıvrım uca doğru artar (soru işareti).
    /// tailFront: kuyruk yere iner ve patilerin önünden dolanır (oturma, ekmek)
    static func drawTail(_ p: CatPose, _ c: inout Canvas) {
        if p.tailFront {
            let root = body(p, tailRoot)
            var at = V2(root.x + 1.5, ground - 2.6)
            var a = 0.0
            let radii = [2.6, 2.9, 3.0, 3.0, 2.9, 2.7, 2.3]
            let mats: [Mat] = [.catCream, .catGrey, .catGrey, .catGrey, .catGrey, .catGrey, .catGrey]
            for (i, r) in radii.enumerated() {
                c.ellipse(at, V2(r * 1.3, r), rot: a, mats[i], layer: layerTail)
                at = at + V2(cos(a), sin(a)) * 2.9
                a += p.tailCurl / Double(radii.count)
            }
            c.shadeFur(of: layerTail)
            c.darkenEdges(of: layerTail)
            return
        }
        var at = body(p, tailRoot)
        var a = p.tailA + p.pitch
        let radii = [2.4, 2.9, 3.3, 3.5, 3.5, 3.2, 2.6]
        let mats: [Mat] = [.catCream, .catCream, .catGrey, .catGrey, .catGrey, .catGrey, .catGrey]
        let weights = radii.indices.map { Double($0 * $0) }
        let total = weights.reduce(0, +)
        let fat = 1 + 0.4 * p.puff
        for (i, r) in radii.enumerated() {
            c.ellipse(at, V2(r * 1.15, r) * fat, rot: a, mats[i], layer: layerTail)
            at = at + V2(cos(a), sin(a)) * 2.5
            a += p.tailCurl * weights[i] / total
        }
        c.shadeFur(of: layerTail)
    }

    /// Kafa: gövde yandan görünürken kafa hafifçe bize dönük (iki göz, burun, "w" ağız, bıyıklar)
    static func drawHead(_ p: CatPose, _ c: inout Canvas) {
        let a = head(p), r = p.headRot
        func hp(_ x: Double, _ y: Double) -> V2 { a + rotate(V2(x, y) * headScale, r) }
        let fat = 1 + 0.08 * p.puff
        let tx = 1.0       // yüz, baktığı yöne doğru biraz kaymış
        // kulaklar: küçük, yuvarlak uçlu, birbirinden uzak; geriye yatınca yana basıklaşır
        let backL = p.earsBack ? V2(-2.0, 2.4) : .zero, backR = p.earsBack ? V2(2.0, 2.4) : .zero
        c.triangle(hp(-6.4, -2.0), hp(-2.0, -5.4), hp(-5.6, -8.2) + backL, .catGrey, layer: layerEar)
        c.triangle(hp(-5.0, -3.8), hp(-3.2, -5.0), hp(-5.0, -6.8) + backL, .catPink, layer: layerEar)
        c.triangle(hp(2.4 + tx, -5.4), hp(6.4 + tx, -2.0), hp(5.6 + tx, -8.0) + backR, .catCream, layer: layerEar)
        c.triangle(hp(3.6 + tx, -5.0), hp(5.4 + tx, -3.6), hp(5.2 + tx, -6.6) + backR, .catPink, layer: layerEar)
        c.shadeRows(of: layerEar)
        // yuvarlak kafa + geniş, dolgun yanaklar
        c.ellipse(hp(0, 0), V2(6.6, 5.8) * fat * headScale, rot: r, .catWhite, layer: layerHead)
        c.ellipse(hp(0.4, 1.8), V2(7.2, 4.4) * fat * headScale, rot: r, .catWhite, layer: layerHead)
        c.shadeFur(of: layerHead)
        c.darkenEdges(of: layerHead)
        c.paint(layerHead, frame: (a, r), seed: 5) { raw in
            let v = raw / headScale
            if inside(v, V2(-4.4, -4.4), V2(3.8, 2.8)) { return .catGrey }
            if inside(v, V2(4.8, -4.4), V2(2.8, 2.2)) { return inside(v, V2(5.4, -4.8), V2(1.2, 0.9)) ? .catTan : .catCream }
            return nil
        }
        // bıyıklar: yanaklardan dışarı (konturu yok)
        for side in [-1.0, 1.0] {
            let base = side < 0 ? -6.6 : 7.8
            for (k, dy) in [-0.6, 0.9].enumerated() {
                for s in 0..<3 {
                    let x = base + side * Double(s) * 1.0
                    let (wx, wy) = Canvas.px(hp(x, 2.0 + dy + Double(s) * (k == 0 ? -0.35 : 0.35)))
                    if c.at(wx, wy) == .none { c.set(wx, wy, .whisker, tone: side < 0 ? 1 : 0, layer: layerHead) }
                }
            }
        }
        // burun ve ağız
        let (nx, ny) = Canvas.px(hp(0.4 + tx, 1.9))
        c.set(nx, ny, .catPink, tone: 1, layer: layerHead)
        c.set(nx + 1, ny, .catPink, tone: 1, layer: layerHead)
        switch p.mouth {
        case .closed:
            c.set(nx - 1, ny + 1, .mouth, layer: layerHead); c.set(nx + 2, ny + 1, .mouth, layer: layerHead)
            c.set(nx, ny + 2, .mouth, layer: layerHead); c.set(nx + 1, ny + 2, .mouth, layer: layerHead)
        case .lick:
            c.set(nx, ny + 1, .mouth, layer: layerHead); c.set(nx + 1, ny + 1, .mouth, layer: layerHead)
            c.set(nx, ny + 2, .catPink, tone: 2, layer: layerHead); c.set(nx + 1, ny + 2, .catPink, tone: 1, layer: layerHead)
        case .hiss, .yawn:
            let rows = p.mouth == .yawn ? 3 : 2
            for dy in 1...rows { for dx in -1...2 { c.set(nx + dx, ny + dy, .mouth, layer: layerHead) } }
            c.set(nx, ny + rows, .catPink, tone: 1, layer: layerHead)            // dil
            c.set(nx + 1, ny + rows, .catPink, tone: 1, layer: layerHead)
            c.set(nx - 1, ny + 1, .shine, layer: layerHead)                      // dişler
            c.set(nx + 2, ny + 1, .shine, layer: layerHead)
        }
        // gözler: iri, yuvarlak, bakır; dikey göz bebeği
        for ex0 in [-2.6, 2.8] {
            let (ex, ey) = Canvas.px(hp(ex0 + tx, -0.4))
            switch p.eyes {
            case .closed:
                c.set(ex - 1, ey - 1, .mouth, layer: layerHead); c.set(ex, ey, .mouth, layer: layerHead)
                c.set(ex + 1, ey - 1, .mouth, layer: layerHead)
            case .half:
                for dx in -1...1 { c.set(ex + dx, ey - 1, .mouth, layer: layerHead) }
                c.set(ex - 1, ey, .catEye, tone: 2, layer: layerHead)
                c.set(ex, ey, .eye, layer: layerHead)
                c.set(ex + 1, ey, .catEye, tone: 1, layer: layerHead)
            case .open, .wide:
                c.set(ex - 1, ey - 1, .catEye, tone: 3, layer: layerHead)        // parıltı
                c.set(ex, ey - 1, .eye, layer: layerHead)
                c.set(ex + 1, ey - 1, .catEye, tone: 2, layer: layerHead)
                c.set(ex - 1, ey, .catEye, tone: 1, layer: layerHead)
                c.set(ex, ey, .eye, layer: layerHead)
                c.set(ex + 1, ey, .catEye, tone: 1, layer: layerHead)
                if p.eyes == .wide { c.set(ex, ey + 1, .catEye, tone: 0, layer: layerHead) }
            }
        }
        if let col = CatArt.collar { drawCollar(col.mat, a, r, &c) }
    }

    /// Çıngıraklı tasma: çenenin hemen altında gövde tüyünün üstüne bir bant, ortasında altın çıngırak
    static func drawCollar(_ m: Mat, _ a: V2, _ r: Double, _ c: inout Canvas) {
        func chin(_ x: Double) -> Double {
            let d = (x - 0.4) / 7.2
            return 1.8 + 4.4 * (max(0, 1 - d * d)).squareRoot()
        }
        let (cx, cy) = Canvas.px(a)
        let span = Int((10 * headScale / Canvas.u).rounded(.up))
        let groundRow = Canvas.px(V2(0, ground)).1
        var painted: [(Int, Int)] = []
        var tones: [Int] = []
        for y in stride(from: max(0, cy - span), through: min(groundRow - 3, cy + span), by: 1) {
            for x in max(0, cx - span)...min(c.w - 1, cx + span) {
                guard c.layerAt(x, y) == layerBody, furMats.contains(c.at(x, y)) else { continue }
                let v = rotate(Canvas.center(x, y) - a, -r) / headScale
                guard abs(v.x - 0.6) < 5.6 else { continue }
                let d = v.y - chin(v.x)
                guard d > -0.3, d < 1.9 else { continue }
                painted.append((x, y))
                tones.append(d < 0.8 ? 2 : 1)
            }
        }
        // bant ancak boyun görünüyorsa (birkaç pikselden fazlası) çizilir
        guard painted.count >= 4 else { return }
        for (i, q) in painted.enumerated() { c.set(q.0, q.1, m, tone: tones[i], layer: layerHead) }
        // çıngırak: bandın en alt ucunda asılı
        let (bx0, _) = Canvas.px(a + rotate(V2(1.2, chin(1.2)) * headScale, r))
        let low = painted.max { ($0.1, -abs($0.0 - bx0)) < ($1.1, -abs($1.0 - bx0)) }!
        guard low.1 + 2 < groundRow - 1 else { return }
        let bx = low.0, by = low.1 + 1
        c.set(bx, by, .gold, tone: 3, layer: layerHead); c.set(bx + 1, by, .gold, tone: 2, layer: layerHead)
        c.set(bx, by + 1, .gold, tone: 1, layer: layerHead); c.set(bx + 1, by + 1, .gold, tone: 0, layer: layerHead)
    }

    /// Kıvrılıp uyuyan kedi: yuvarlak top, kafa önde aşağıda, kuyruk önden dolanır
    static func drawCurled(_ p: CatPose, _ c: inout Canvas) {
        let o = V2(29, ground - 8.4 - 0.3 * p.breathe)
        c.ellipse(o, V2(10.5, 8.6 + 0.3 * p.breathe), .catWhite, layer: layerBody)
        c.ellipse(o + V2(-5, 2), V2(6.5, 6.5), .catWhite, layer: layerBody)
        c.shadeFur(of: layerBody)
        c.paint(layerBody, frame: (o, 0), seed: 3) { v in
            if inside(v, V2(-3, -6.5), V2(8.5, 3.8)) { return .catGrey }
            if inside(v, V2(-10.5, -2.5), V2(4, 4.4)) { return .catCream }
            return nil
        }
        // kafa: gövdenin önünde, aşağıda; kuyruk altından öne dolanıp çeneyi örter
        var h = p
        h.origin = o + V2(9.0, 1.4) - headAnchor
        h.pitch = 0; h.arch = 0
        h.headOffset = .zero
        h.headRot = 0.15
        drawHead(h, &c)
        var at = o + V2(-9, 5.8), a = 0.04
        let radii = [2.4, 2.8, 3.0, 3.0, 2.8, 2.6, 2.3]
        let mats: [Mat] = [.catCream, .catGrey, .catGrey, .catGrey, .catGrey, .catGrey, .catGrey]
        for (i, r) in radii.enumerated() {
            c.ellipse(at, V2(r * 1.3, r), rot: a, mats[i], layer: layerTail)
            at = at + V2(cos(a), sin(a)) * 3.2
            a -= 0.03
        }
        c.shadeFur(of: layerTail)
        c.darkenEdges(of: layerTail)
        c.fringe(c.layer.indices.filter { furMats.contains(c.mat[$0]) }, anchor: Canvas.px(o),
                 groundRow: Canvas.px(V2(0, ground)).1, hangOnly: [layerHead, layerEar, layerFarEar, layerTail])
        if CatArt.mess > 0 { c.matted(CatArt.mess, anchor: Canvas.px(o), groundRow: Canvas.px(V2(0, ground)).1) }
    }
}

// MARK: - Kedi için tuval yardımcıları

extension Canvas {
    /// Tüy gölgesi: her sütunda üst kenar açık, alt kenar koyu
    mutating func shadeFur(of l: Int) {
        for x in 0..<w {
            var y = 0
            while y < h {
                guard layerAt(x, y) == l, CatRig.furMats.contains(at(x, y)) else { y += 1; continue }
                let start = y
                while y < h, layerAt(x, y) == l, CatRig.furMats.contains(at(x, y)) { y += 1 }
                let n = y - start
                for k in 0..<n {
                    tone[(start + k) * w + x] = k == 0 ? 3 : (k <= max(1, n / 5) ? 2 : (k >= n - max(1, n / 4) ? 0 : 1))
                }
            }
        }
    }

    /// Beyaz tüyü bölgelere göre boya (tonu korur). frame: parçanın merkezi ve dönüşü; kenarlar hafif tırtıklı.
    mutating func paint(_ l: Int, frame: (V2, Double), seed: Int, _ region: (V2) -> Mat?) {
        for y in 0..<h {
            for x in 0..<w where layerAt(x, y) == l && at(x, y) == .catWhite {
                let local = rotate(Canvas.center(x, y) - frame.0, -frame.1)
                let hv = Canvas.furHash(Int((local.x / Canvas.u).rounded()), Int((local.y / Canvas.u).rounded()), seed)
                let jitter = V2(Double(hv & 3) - 1.5, Double((hv >> 2) & 3) - 1.5) * 0.45
                if let m = region(local + jitter) { mat[y * w + x] = m }
            }
        }
    }

    mutating func triangle(_ a: V2, _ b: V2, _ c: V2, _ m: Mat, layer l: Int) {
        let lo = V2(min(a.x, b.x, c.x), min(a.y, b.y, c.y)), hi = V2(max(a.x, b.x, c.x), max(a.y, b.y, c.y))
        func side(_ p: V2, _ q: V2, _ r: V2) -> Double { (q.x - p.x) * (r.y - p.y) - (q.y - p.y) * (r.x - p.x) }
        for y in Int(floor(lo.y / Canvas.u))...Int(ceil(hi.y / Canvas.u)) {
            for x in Int(floor(lo.x / Canvas.u))...Int(ceil(hi.x / Canvas.u)) {
                let p = Canvas.center(x, y)
                let s1 = side(a, b, p), s2 = side(b, c, p), s3 = side(c, a, p)
                guard (s1 >= 0 && s2 >= 0 && s3 >= 0) || (s1 <= 0 && s2 <= 0 && s3 <= 0) else { continue }
                set(x, y, m, tone: 1, layer: l)
            }
        }
    }

    /// Keçeleşmiş tüy: gövdede koyu düğümler, dışarı taşan dağınık tutamlar (yüz temiz kalır)
    mutating func matted(_ level: Int, anchor: (Int, Int), groundRow: Int) {
        let knot: UInt32 = level >= 2 ? 6 : 11, stray: UInt32 = level >= 2 ? 4 : 8
        let face: Set<Int> = [CatRig.layerHead, CatRig.layerEar, CatRig.layerFarEar]
        var adds: [(Int, Mat, Int)] = []
        for y in 0..<h {
            for x in 0..<w {
                let i = y * w + x
                let hv = Canvas.furHash(x - anchor.0, y - anchor.1, 21)
                if CatRig.furMats.contains(mat[i]), !face.contains(layer[i]) {
                    if hv % knot == 0 {
                        tone[i] = 0
                        if mat[i] == .catWhite { mat[i] = .catFar }
                    }
                } else if mat[i] == .none, y + 1 < h, y < groundRow - 1, hv % stray == 0 {
                    // altındaki tüyden yukarı / yana fırlayan tutam
                    for j in [(y + 1) * w + x, i - 1, i + 1] where j >= 0 && j < mat.count && j != i
                        && CatRig.furMats.contains(mat[j]) && !face.contains(layer[j]) {
                        adds.append((i, mat[j], layer[j]))
                        break
                    }
                }
            }
        }
        for (i, m, l) in adds { mat[i] = m; tone[i] = 1; layer[i] = l }
    }

    static func furHash(_ x: Int, _ y: Int, _ seed: Int) -> UInt32 {
        var v = UInt32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ seed &* 1442695041)
        v = (v ^ (v >> 13)) &* 1274126177
        return v ^ (v >> 16)
    }

    /// Uzun tüy saçağı: dolu piksellerin çevresindeki boşluklara seyrek tutamlar (altta daha sık, sarkar)
    /// hangOnly: bu katmanlarda yalnızca alttan sarkan tutam (yüzün çevresi düzgün kalsın)
    mutating func fringe(_ cells: [Int], anchor: (Int, Int), groundRow: Int, hangOnly: Set<Int> = []) {
        let all = Set(cells)
        let filled = all.filter { !hangOnly.contains(layer[$0]) }
        var adds: [(Int, Mat, Int, Int)] = []
        for y in 0..<h {
            for x in 0..<w where at(x, y) == .none && y < groundRow {
                let hv = Canvas.furHash(x - anchor.0, y - anchor.1, 9)
                let roll = Int(hv % 100)
                if all.contains((y - 1) * w + x), y >= 1, roll < 45 {          // alttan sarkan tutam
                    let i = (y - 1) * w + x
                    adds.append((y * w + x, mat[i], 0, layer[i]))
                } else if filled.contains(y * w + x - 1), x >= 1, roll < 20 {
                    let i = y * w + x - 1
                    adds.append((y * w + x, mat[i], tone[i], layer[i]))
                } else if filled.contains(y * w + x + 1), x + 1 < w, roll < 20 {
                    let i = y * w + x + 1
                    adds.append((y * w + x, mat[i], tone[i], layer[i]))
                } else if filled.contains((y + 1) * w + x), y + 1 < h, roll < 10 { // üstte kabarık tüy
                    let i = (y + 1) * w + x
                    adds.append((y * w + x, mat[i], 3, layer[i]))
                }
            }
        }
        for (i, m, t, l) in adds { mat[i] = m; tone[i] = t; layer[i] = l }
    }
}
