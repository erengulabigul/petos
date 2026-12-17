import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

// Karamel'in üstündekiler: mevsim / doğum günü şapkaları ve dolaptan seçilen aksesuarlar.

/// Şapka (başın üstü)
enum HatStyle: Hashable {
    case santa      // yılbaşı
    case witch      // Cadılar Bayramı
    case party      // doğum günü
    case flower     // bahar: kulağın dibinde çiçek
}

/// Boyun aksesuarı
enum NeckItem: String, CaseIterable, Identifiable {
    case none, collar, bandana, bowtie
    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: return "Hiçbiri"
        case .collar: return "Tasma"
        case .bandana: return "Bandana"
        case .bowtie: return "Papyon"
        }
    }
}

/// Aksesuar rengi
enum WearColor: String, CaseIterable, Identifiable {
    case red, blue, green, pink, purple, yellow
    var id: String { rawValue }
    var label: String {
        switch self {
        case .red: return "Kırmızı"
        case .blue: return "Mavi"
        case .green: return "Yeşil"
        case .pink: return "Pembe"
        case .purple: return "Mor"
        case .yellow: return "Sarı"
        }
    }
    var swatch: String {
        switch self {
        case .red: return "🟥"
        case .blue: return "🟦"
        case .green: return "🟩"
        case .pink: return "🌸"
        case .purple: return "🟪"
        case .yellow: return "🟨"
        }
    }
    var mat: Mat {
        switch self {
        case .red: return .hatRed
        case .blue: return .blue
        case .green: return .green
        case .pink: return .pink
        case .purple: return .purple
        case .yellow: return .yellow
        }
    }
}

/// Kıyafet (gövde)
enum Cloth: String, CaseIterable, Identifiable {
    case none, sweater, tshirt, raincoat, cape
    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: return "Hiçbiri"
        case .sweater: return "Kazak"
        case .tshirt: return "Çizgili tişört"
        case .raincoat: return "Yağmurluk"
        case .cape: return "Süper kahraman pelerini"
        }
    }
    /// Rengi seçilebilir mi
    var colorable: Bool { self != .none }
}

/// Gözlük
enum Eyewear: String, CaseIterable, Identifiable {
    case none, round, sun
    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: return "Yok"
        case .round: return "Yuvarlak gözlük"
        case .sun: return "Güneş gözlüğü"
        }
    }
}

/// Görünüm: çizimi belirleyen her şey (önbellek anahtarı)
struct Look: Hashable {
    var hat: HatStyle?
    var neck: NeckItem = .none
    var color: WearColor = .red
    var eyes: Eyewear = .none
    var cloth: Cloth = .none
    var clothColor: WearColor = .blue
    /// Kir: 0 temiz … 3 çok kirli (banyo yapınca temizlenir)
    var dirt = 0

    static let plain = Look()
}

extension Rig {

    // MARK: Kir

    /// Gövdedeki leke yerleri (gövde koordinatı) ve yarıçapları; kir arttıkça çoğalır
    static let dirtSpots: [(V2, V2)] = [
        (V2(-5, 2.5), V2(2.4, 1.7)), (V2(5, -2.5), V2(1.9, 1.5)), (V2(-14, -1), V2(1.8, 1.6)),
        (V2(11, 4), V2(2.0, 1.6)), (V2(-1, 5.5), V2(1.6, 1.3)), (V2(-10, 5.5), V2(1.7, 1.4)), (V2(-1, -5), V2(1.5, 1.3)),
    ]

    static func drawDirt(_ level: Int, _ p: RigPose, _ c: inout Canvas) {
        let coatLayers: Set<Int> = [layerBody, layerTail, layerNearHind, layerNearFront, layerFarHind, layerFarFront]
        let legLayers: Set<Int> = [layerNearHind, layerNearFront, layerFarHind, layerFarFront]
        var mask = Canvas()
        let n = [0, 2, 4, 7][min(max(level, 0), 3)]
        for (v, r) in dirtSpots.prefix(n) { mask.ellipse(body(p, v), r, rot: p.pitch, .mud, layer: 1) }
        // patiler: bacakların en alt iki sırası (kir arttıkça daha yukarı)
        let pawRows = level >= 2 ? 3 : 2
        var lowest: [Int: Int] = [:]   // katman → en alt satır
        for y in 0..<c.h {
            for x in 0..<c.w where legLayers.contains(c.layerAt(x, y)) && c.at(x, y) != .none {
                lowest[c.layerAt(x, y)] = max(lowest[c.layerAt(x, y)] ?? 0, y)
            }
        }
        for y in 0..<c.h {
            for x in 0..<c.w {
                let i = y * c.w + x, l = c.layer[i]
                guard coatLayers.contains(l), c.mat[i] == .coat || c.mat[i] == .coatFar else { continue }
                let onPaw = legLayers.contains(l) && y > (lowest[l] ?? .max) - pawRows
                if onPaw || (y < mask.h && mask.at(x, y) != .none) {
                    c.mat[i] = .mud
                    if c.tone[i] == 3 { c.tone[i] = 2 }
                }
            }
        }
    }

    // MARK: Şapkalar

    static func drawHat(_ style: HatStyle, _ p: RigPose, shiftRows: Int, _ c: inout Canvas) {
        switch style {
        case .santa: drawSantaHat(p, shiftRows: shiftRows, &c)
        case .witch: drawWitchHat(p, shiftRows: shiftRows, &c)
        case .party: drawPartyHat(p, shiftRows: shiftRows, &c)
        case .flower: drawFlower(p, shiftRows: shiftRows, &c)
        }
    }

    /// Kafa koordinatından (x ileri, y aşağı; kafa ölçeğinde) tuvale
    private static func headSpace(_ p: RigPose, shiftRows: Int) -> (V2) -> V2 {
        let k = headScale, r = p.headRot
        let a0 = body(p, headAnchor) + p.headOffset + V2(0, Double(shiftRows) * Canvas.u)
        return { v in a0 + rotate(v * k, r) }
    }

    /// Kafa koordinatındaki üçgeni doldur. paint: (kafa koordinatındaki nokta) → (malzeme, ton), nil = boş bırak
    private static func fillTriangle(_ p: RigPose, shiftRows: Int, _ a: V2, _ b: V2, _ tip: V2, layer: Int,
                                     _ c: inout Canvas, paint: (V2) -> (Mat, Int)?) {
        let hp = headSpace(p, shiftRows: shiftRows)
        let k = headScale, r = p.headRot
        func side(_ p1: V2, _ p2: V2, _ q: V2) -> Double { (p2.x - p1.x) * (q.y - p1.y) - (p2.y - p1.y) * (q.x - p1.x) }
        func inside(_ q: V2) -> Bool {
            let d1 = side(a, b, q), d2 = side(b, tip, q), d3 = side(tip, a, q)
            return !((d1 < 0 || d2 < 0 || d3 < 0) && (d1 > 0 || d2 > 0 || d3 > 0))
        }
        let corners = [a, b, tip].map(hp)
        let lo = V2(corners.map(\.x).min()! - 1, corners.map(\.y).min()! - 1)
        let hi = V2(corners.map(\.x).max()! + 1, corners.map(\.y).max()! + 1)
        let u = Canvas.u
        let origin = hp(V2(0, 0))
        for y in Int(floor(lo.y / u))...Int(ceil(hi.y / u)) {
            for x in Int(floor(lo.x / u))...Int(ceil(hi.x / u)) {
                let q = rotate(Canvas.center(x, y) - origin, -r) / k
                guard inside(q), let (m, t) = paint(q) else { continue }
                c.set(x, y, m, tone: t, layer: layer)
            }
        }
    }

    /// Cadı şapkası: geniş kenar, arkaya yatık sivri külah, turuncu bant
    static func drawWitchHat(_ p: RigPose, shiftRows: Int, _ c: inout Canvas) {
        let hp = headSpace(p, shiftRows: shiftRows)
        let k = headScale, r = p.headRot, L = layerHat
        fillTriangle(p, shiftRows: shiftRows, V2(-4.4, -4.8), V2(2.9, -5.3), V2(-5.2, -13.6), layer: L, &c) { q in
            (.witch, q.x > 0.4 ? 2 : (q.x < -4.4 ? 0 : 1))
        }
        // kıvrık uç
        c.capsule(hp(V2(-5.0, -13.0)), hp(V2(-7.6, -12.0)), 0.6 * k, .witch, layer: L)
        // bant ve tokası
        c.capsule(hp(V2(-4.2, -6.2)), hp(V2(2.7, -6.6)), 0.75 * k, .orange, layer: L)
        c.dot(hp(V2(0.6, -6.5)), .gold, tone: 2, layer: L)
        // geniş kenar
        c.ellipse(hp(V2(-0.8, -4.7)), V2(8.6, 1.15) * k, rot: r, .witch, layer: L, bias: -1)
        c.darkenEdges(of: L)
    }

    /// Doğum günü şapkası: çizgili külah, tepesinde ponpon
    static func drawPartyHat(_ p: RigPose, shiftRows: Int, _ c: inout Canvas) {
        let hp = headSpace(p, shiftRows: shiftRows)
        let k = headScale, L = layerHat
        fillTriangle(p, shiftRows: shiftRows, V2(-4.3, -4.4), V2(4.0, -5.4), V2(1.0, -13.6), layer: L, &c) { q in
            // eğik şeritler
            let band = Int(floor((q.y * 0.9 - q.x * 0.5) / 2.2))
            let m: Mat = band % 2 == 0 ? .blue : .yellow
            return (m, q.x > 1.2 ? 2 : (q.x < -2.0 ? 0 : 1))
        }
        c.ellipse(hp(V2(1.0, -14.0)), V2(1.8, 1.8) * k, .pink, layer: L)
        c.darkenEdges(of: L)
    }

    /// Bahar: kulağın dibinde pembe bir çiçek ve yaprağı
    static func drawFlower(_ p: RigPose, shiftRows: Int, _ c: inout Canvas) {
        let hp = headSpace(p, shiftRows: shiftRows)
        let k = headScale, L = layerHat
        let ctr = V2(-1.4, -5.4)
        c.ellipse(hp(ctr + V2(-2.6, 1.3)), V2(1.6, 0.8) * k, rot: p.headRot - 0.5, .green, layer: L)
        for i in 0..<5 {
            let a = Double(i) * 2 * .pi / 5 - .pi / 2
            c.ellipse(hp(ctr + V2(cos(a), sin(a)) * 1.55), V2(1.15, 1.15) * k, .pink, layer: L)
        }
        c.ellipse(hp(ctr), V2(0.75, 0.75) * k, .yellow, layer: L, bias: 1)
        c.darkenEdges(of: L)
    }

    // MARK: Kıyafet

    /// Gövdeyi kaplayan kıyafet: gövdenin kendi gölgesini korur, kenarı koyu bir dikişle ayrılır.
    /// Karnın altındaki saçaklı tüyler ve arka bacaklar açıkta kalır.
    static func drawCloth(_ cloth: Cloth, _ m: Mat, _ p: RigPose, _ ha: V2, _ c: inout Canvas) {
        let nb = body(p, neckBase), ne = ha + V2(-2, 4)
        let axis = ne - nb
        let len2 = max(1e-6, vdot(axis, axis))
        func neckT(_ q: V2) -> Double { vdot(q - nb, axis) / len2 }
        func local(_ q: V2) -> V2 { rotate(q - p.origin, -p.pitch) }
        let L = layerBody
        var cloth_: Set<Int> = []

        if cloth == .cape {
            // sırttan sarkan pelerin: alt kenarı dalgalı, kalçanın arkasında savrulur
            let ph = 2 * Double.pi * p.furPhase
            func hem(_ lx: Double) -> Double { 2.2 + 1.3 * sin(lx * 0.55 + ph) + (lx > 4 ? -(lx - 4) * 0.5 : 0) }
            let flare = body(p, V2(-25.5, 1.5 + 2.0 * sin(ph)))
            let before = c
            fillWorldTriangle(body(p, V2(-13, -8.6)), flare, body(p, V2(-14, hem(-14) + 0.8)), layer: L, &c) { x, y in
                (m, (x + y) % 5 == 0 ? 0 : 1)
            }
            for i in 0..<c.mat.count where c.mat[i] != before.mat[i] || c.layer[i] != before.layer[i] { cloth_.insert(i) }
            for y in 0..<c.h {
                for x in 0..<c.w {
                    let i = y * c.w + x
                    guard c.layer[i] == L, c.mat[i] == .coat else { continue }
                    let q = Canvas.center(x, y), l = local(q)
                    guard l.x >= -18, l.x <= 10.5, neckT(q) < 0.2, l.y < hem(l.x) else { continue }
                    c.mat[i] = m
                    // kumaş: üstte parlak, eteğe doğru koyulaşır
                    c.tone[i] = l.y < -6 ? 2 : (l.y > hem(l.x) - 1.3 ? 0 : 1)
                    cloth_.insert(i)
                }
            }
        } else {
            let back: Double = cloth == .tshirt ? -5 : (cloth == .raincoat ? -14 : -9)
            let neckEnd: Double = cloth == .tshirt ? 0.12 : (cloth == .sweater ? 0.5 : 0.32)
            let main: Mat = m
            for y in 0..<c.h {
                for x in 0..<c.w {
                    let i = y * c.w + x
                    guard c.layer[i] == L, c.mat[i] == .coat else { continue }
                    let q = Canvas.center(x, y), l = local(q)
                    // karnın altındaki saçaklar açıkta kalır
                    guard l.x >= back, neckT(q) <= neckEnd, l.y < 7.4 || neckT(q) > -0.2 else { continue }
                    var t = c.tone[i], mat = main
                    switch cloth {
                    case .sweater:
                        if l.x < back + 1.8 || neckT(q) > neckEnd - 0.13 {
                            t = (x + y) % 2 == 0 ? 0 : 1             // lastik örgü: bel ve boğaz
                        } else if (x + y / 2) % 3 == 0 {
                            t = max(0, t - 1)                         // örgü dokusu
                        }
                    case .tshirt:
                        if (y / 2) % 2 == 0 { mat = .hatWhite; t = max(1, t) }
                    case .raincoat:
                        if l.x < back + 1.3 { t = 0 }                 // etek kenarı
                    default:
                        break
                    }
                    c.mat[i] = mat
                    c.tone[i] = min(3, max(0, t))
                    cloth_.insert(i)
                }
            }
            if cloth == .raincoat {
                // ensede kapüşon
                let u = axis / len2.squareRoot()
                let n = V2(-u.y, u.x)
                let hood = nb + axis * 0.55 - n * 4.2
                let before = c
                c.ellipse(hood, V2(3.0, 2.4), rot: atan2(u.y, u.x), m, layer: L, bias: -1)
                for i in 0..<c.mat.count where c.mat[i] != before.mat[i] { cloth_.insert(i) }
                // iki düğme
                for k in [0.0, 1.0] {
                    let b = body(p, V2(4.5 + k * 3.2, 2.6))
                    let (bx, by) = Canvas.px(b)
                    let bi = by * c.w + bx
                    if c.inside(bx, by), cloth_.contains(bi) { c.mat[bi] = .rim; c.tone[bi] = 1 }
                }
            }
        }
        // kıyafetle tüyün birleştiği yerde koyu dikiş
        var seam: [Int] = []
        for i in cloth_ {
            let x = i % c.w, y = i / c.w
            if [(1, 0), (-1, 0), (0, 1), (0, -1)].contains(where: { c.inside(x + $0.0, y + $0.1) && c.mat[(y + $0.1) * c.w + x + $0.0] == .coat }) {
                seam.append(i)
            }
        }
        for i in seam where c.mat[i] != .rim { c.tone[i] = 0 }
    }

    // MARK: Boyun

    /// Tasma / bandana / papyon. Kulak boynu örttüğü için kulağın üstüne çizilir.
    static func drawNeck(_ item: NeckItem, _ m: Mat, _ p: RigPose, _ ha: V2, _ c: inout Canvas) {
        let nb = body(p, neckBase), ne = ha + V2(-2, 4)
        let axis = ne - nb
        let u = axis / max(1e-6, length(axis))
        let n = V2(-u.y, u.x)                  // boğaza doğru (öne-aşağı)
        let cc = nb + axis * 0.42
        let throat = cc + n * 5.4
        let L = layerWear
        let before = c
        switch item {
        case .none:
            return
        case .collar:
            c.capsule(cc - n * 4.6, throat + n * 1.2, 1.9, m, layer: L)
        case .bandana:
            c.capsule(cc - n * 4.6, throat + n * 1.2, 1.4, m, layer: L)
            let a = cc - n * 2.5, b = throat + n * 1.4, tip = cc + n * 3.0 + V2(-0.5, 9.5)
            fillWorldTriangle(a, b, tip, layer: L, &c) { x, y in
                // seyrek beyaz benekler
                (x + 2 * y) % 5 == 0 ? (.hatWhite, 2) : (m, 1)
            }
        case .bowtie:
            let t = throat + V2(0.6, 1.0)
            fillWorldTriangle(t, t + V2(-4.8, -3.4), t + V2(-4.8, 3.4), layer: L, &c) { _, _ in (m, 1) }
            fillWorldTriangle(t, t + V2(4.8, -3.4), t + V2(4.8, 3.4), layer: L, &c) { _, _ in (m, 2) }
            c.ellipse(t, V2(1.5, 1.5), m, layer: L, bias: -1)
        }
        // Köpeğin dış hattından taşmasın (ensede sırtın üstüne çıkmasın). Yalnızca bandananın ucu
        // boğazın altında, yerin üstünde kalmak şartıyla dışarı sarkabilir.
        let u0 = Canvas.u
        let groundRow = Int(floor(groundY / u0))
        let hangFrom = Int(floor((throat.y + 1.0) / u0))
        for y in 0..<c.h {
            for x in 0..<c.w {
                let i = y * c.w + x
                guard c.layer[i] == L, before.mat[i] == .none else { continue }
                let hangs = item == .bandana && y >= hangFrom && y < groundRow
                if !hangs { c.mat[i] = .none; c.tone[i] = 1; c.layer[i] = before.layer[i] }
            }
        }
        // kafa (çene, ağız, dil) önde kalır: aksesuar kafanın arkasından geçer
        for i in 0..<c.mat.count where before.layer[i] == layerHead && before.mat[i] != .none {
            c.mat[i] = before.mat[i]; c.tone[i] = before.tone[i]; c.layer[i] = before.layer[i]
        }
        if item == .collar {
            // tasma: iki kenarı koyu, ortası parlak bir kayış
            var marks: [(Int, Int)] = []
            for y in 0..<c.h {
                for x in 0..<c.w where c.layerAt(x, y) == L {
                    let edge = [(1, 0), (-1, 0), (0, 1), (0, -1)].contains { c.layerAt(x + $0.0, y + $0.1) != L }
                    marks.append((y * c.w + x, edge ? 0 : 2))
                }
            }
            for (i, t) in marks { c.tone[i] = t }
        } else {
            c.darkenEdges(of: L)
        }
        if item == .collar {
            // künye: boğazdan sarkar; kenarı koyulaşmasın diye en son. Yerin altına inmez.
            var tag = throat + V2(0.2, 3.2)
            tag.y = min(tag.y, groundY - 2.2)
            c.ellipse(tag, V2(1.7, 1.8), .gold, layer: layerGlasses, bias: 1)
            c.dot(tag + V2(-0.6, -0.6), .gold, tone: 3, layer: layerGlasses)
        }
    }

    /// Tuval koordinatındaki üçgen. paint: (piksel x, y) → (malzeme, ton)
    private static func fillWorldTriangle(_ a: V2, _ b: V2, _ tip: V2, layer: Int, _ c: inout Canvas,
                                          paint: (Int, Int) -> (Mat, Int)) {
        func side(_ p1: V2, _ p2: V2, _ q: V2) -> Double { (p2.x - p1.x) * (q.y - p1.y) - (p2.y - p1.y) * (q.x - p1.x) }
        let u = Canvas.u
        let xs = [a.x, b.x, tip.x], ys = [a.y, b.y, tip.y]
        for y in Int(floor(ys.min()! / u))...Int(ceil(ys.max()! / u)) {
            for x in Int(floor(xs.min()! / u))...Int(ceil(xs.max()! / u)) {
                let q = Canvas.center(x, y)
                let d1 = side(a, b, q), d2 = side(b, tip, q), d3 = side(tip, a, q)
                guard !((d1 < 0 || d2 < 0 || d3 < 0) && (d1 > 0 || d2 > 0 || d3 > 0)) else { continue }
                let (m, t) = paint(x, y)
                c.set(x, y, m, tone: t, layer: layer)
            }
        }
    }

    // MARK: Gözlük

    static func drawEyewear(_ style: Eyewear, _ p: RigPose, _ ha: V2, _ c: inout Canvas) {
        let r = p.headRot, k = headScale
        func hp(_ x: Double, _ y: Double) -> V2 { ha + rotate(V2(x, y) * k, r) }
        let (ex, ey) = Canvas.px(hp(3.4, 0.4))
        let lens = V2(Double(ex), Double(ey)) * Canvas.u      // 2x2 gözün ortası
        let L = layerGlasses
        let fwd = rotate(V2(1, 0), r)
        // sap: camdan kulağa doğru (yalnızca kafanın üstünde)
        let back = lens - fwd * 3.0
        let ear = hp(-0.6, 0.0)
        let steps = 8
        for i in 0...steps {
            let q = back + (ear - back) * (Double(i) / Double(steps))
            let (x, y) = Canvas.px(q)
            if c.layerAt(x, y) == layerHead { c.set(x, y, .rim, tone: 1, layer: L) }
        }
        let rx = style == .sun ? 3.6 : 3.6, ry = style == .sun ? 3.0 : 3.4
        let inner = 0.62
        let u = Canvas.u
        for y in Int(floor((lens.y - ry - 1) / u))...Int(ceil((lens.y + ry + 1) / u)) {
            for x in Int(floor((lens.x - rx - 1) / u))...Int(ceil((lens.x + rx + 1) / u)) {
                let d = Canvas.center(x, y) - lens
                let e = ((d.x / rx) * (d.x / rx) + (d.y / ry) * (d.y / ry)).squareRoot()
                guard e <= 1 else { continue }
                if e > inner {
                    c.set(x, y, .rim, tone: 1, layer: L)
                } else if style == .sun {
                    c.set(x, y, .glass, tone: 1, layer: L)
                } else if ![.eye, .shine, .mouth].contains(c.at(x, y)) {
                    c.set(x, y, .lens, tone: 1, layer: L)   // açık renkli cam; göz görünür kalır
                }
            }
        }
        let (sx, sy) = Canvas.px(lens + V2(1.3, -1.3))
        if style == .sun {
            c.set(sx, sy, .glass, tone: 3, layer: L)
        } else if c.at(sx, sy) == .lens {
            c.set(sx, sy, .lens, tone: 3, layer: L)
        }
        // köprü: burna doğru kısa bir çıkıntı (öbür cam arkada kalıyor)
        c.dot(lens + fwd * (rx + 0.7), .rim, layer: L)
    }
}
