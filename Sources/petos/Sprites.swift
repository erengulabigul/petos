import AppKit

/// Karamel — iskeletli (rig) pixel-art English Cocker Spaniel.
/// Hiçbir hazır görsel yok: her kare gövde/bacak/kafa parçalarından piksel piksel çiziliyor.
/// Bacaklar 3 eklemli (ters kinematik), yürüyüş gerçek köpek adım sırasıyla (sol-arka, sol-ön, sağ-arka, sağ-ön).

typealias V2 = SIMD2<Double>

enum Frame: Hashable {
    case stand(Int)     // 0..<4 kuyruk sallama
    case blink
    case walk(Int)      // 0..<Sprites.walkFrames
    case run(Int)       // 0..<Sprites.runFrames — dörtnala koşu
    case sit(Int)       // 0..<2 dil dışarıda
    case sleep(Int)     // 0..<2 nefes
    case lie(Int)       // 0..<2 gözler açık yatıyor, kuyruk sallanıyor
    case lieHappy(Int)  // 0..<2 yatarken okşanıyor
    case happy(Int)     // 0..<4 okşanıyor: "^ ^" gözler, hızlı kuyruk
    case eat(Int)       // 0..<2 mama yiyor
    case scratch(Int)   // 0..<4 arka ayağıyla kulağını kaşıyor
    case stretch        // gerinme (ön eğilip popo havada)
    case yawn           // esneme
    case alert          // kulaklar dik, dikkat kesilmiş
    case tug(Int)       // 0..<2 halat / oyuncak çekiştirme: geriye yaslanıp kafa sallar
    case chew(Int)      // 0..<2 yatarken patilerinin arasındaki kemiği kemiriyor
    case dig(Int)       // 0..<2 ön patilerle toprak kazıyor
    case paw(Int)       // 0..<2 oturup ön patisini kaldırıyor (beşlik)
    case beg(Int)       // 0..<2 arka ayaklarının üstünde, ön patiler havada
    case bow(Int)       // 0..<2 selam: önü yere eğik, kuyruk sallanıyor
    case dead           // ölü taklidi: bacaklar dimdik (DogView ters çevirir)
    case pant(Int)      // 0..<2 sıcakta dili dışarıda soluyor
    case jump, fall, held
}

/// Ağızda ne var: hiçbir şey, top (rig içinde çizilir), başka bir oyuncak (ağız kapalı, oyuncağı DogView çizer)
enum Carry: Hashable { case none, ball, bite }

enum Sprites {
    /// Geometri birimi başına piksel küçültme (iri, tıknaz pikseller için)
    static let unit = 1.32
    static let scale: CGFloat = 2.0
    static let gridW = Int((64 / unit).rounded(.up))
    static let gridH = Int((50 / unit).rounded(.up))
    static let walkFrames = 8
    static let runFrames = 8

    // Yürüyüş
    static let stride = 8.0      // pati adım boyu (geometri birimi)
    static let duty = 0.62       // patinin yerde kaldığı oran
    /// Bir yürüme döngüsünde gövdenin aldığı yol (punto) — kare ilerlemesi buna bağlı, pati kaymaz.
    static var cycleDistance: CGFloat { CGFloat(stride / duty / unit) * scale }

    // Dörtnala koşu (rotary gallop)
    static let runStride = 15.0
    static let runDuty = 0.32
    static var runCycleDistance: CGFloat { CGFloat(runStride / runDuty / unit) * scale }

    private struct Key: Hashable { let f: Frame; let carry: Carry; let look: Look }
    private static var cache: [Key: NSImage] = [:]

    /// Görüntünün boyu (şapkalı karelerde görüntü bundan hatRows satır daha uzundur; fazlası üsttedir)
    static var imageSize: CGSize { CGSize(width: CGFloat(gridW) * scale, height: CGFloat(gridH) * scale) }
    static let hatRows = 10

    /// Görüntüyü alt kenarı ve ortası imageSize'a göre hizalanmış çizer (şapka payı üstte kalır)
    static func rect(for img: NSImage, centeredAt c: NSPoint = .zero) -> NSRect {
        let s = imageSize
        return NSRect(x: c.x - img.size.width / 2, y: c.y - s.height / 2, width: img.size.width, height: img.size.height)
    }

    /// Ağzın ortası (görüntü koordinatı, punto, sol-üst köken). Oyuncaklar buraya çizilir.
    static func mouthPoint(_ f: Frame) -> CGPoint { point(Rig.mouth(Rig.pose(for: f))) }

    /// Yatarken sarıldığı oyuncağın yeri (görüntü koordinatı): ön patilerin önü, çenenin altı
    static func cuddlePoint(_ f: Frame) -> CGPoint {
        let p = Rig.pose(for: f)
        return point(V2(Rig.body(p, Rig.chest).x + 9.5, Rig.groundY - 4.2))
    }

    private static func point(_ v: V2) -> CGPoint { CGPoint(x: v.x / unit * Double(scale), y: v.y / unit * Double(scale)) }

    /// look: üstündekiler (şapka, boyun aksesuarı, gözlük)
    static func image(_ f: Frame, carry: Carry = .none, look: Look = .plain) -> NSImage {
        let key = Key(f: f, carry: carry, look: look)
        if let img = cache[key] { return img }
        var c = Canvas()
        var p = Rig.pose(for: f)
        if carry != .none { p.carry = true; p.carryBall = carry == .ball; p.tongue = false; p.mouthOpen = false }
        Rig.draw(p, on: &c, look: look)
        if let hat = look.hat {
            // şapkalı karelerde üstte boşluk: görüntü yukarı doğru uzar, alt kenar ve ölçüler aynı kalır
            c = c.padded(top: hatRows)
            Rig.drawHat(hat, p, shiftRows: hatRows, &c)
        }
        let img = c.makeImage(scale: scale)
        cache[key] = img
        return img
    }
}

// MARK: - Malzemeler ve renkler

enum Mat: UInt8 {
    case none = 0, coat, coatFar, ear, nose, eye, shine, tongue, mouth, ball, hatRed, hatWhite
    // aksesuarlar
    case witch, gold, glass, lens, rim, blue, green, pink, purple, yellow, orange
    /// çamur / toz lekesi
    case mud
    /// Reçel (İran kedisi): beyaz tüy, uzak bacaklar, gri / krem / açık kahve lekeler, pembe burun, bakır göz
    case catWhite, catFar, catGrey, catCream, catTan, catPink, catEye
    /// bıyık: etrafına kontur çizilmez
    case whisker
}

private let ramps: [Mat: [UInt32]] = [      // koyu, ana, açık, parlak
    .coat:    [0xB9572C, 0xE0913F, 0xF0AC57, 0xF8CB82],
    .coatFar: [0x8A3622, 0xB0502B, 0xC4653A, 0xCC7040],
    .ear:     [0x98401F, 0xC0632E, 0xD8833C, 0xE59846],
    .nose:    [0x231C26, 0x2E2632, 0x5A5060, 0x8A8090],
    .eye:     [0x140906, 0x140906, 0x140906, 0x140906],
    .shine:   [0xFFFFFF, 0xFFFFFF, 0xFFFFFF, 0xFFFFFF],
    .tongue:  [0xC2403F, 0xE0606A, 0xF08890, 0xF08890],
    .mouth:   [0x1E120C, 0x1E120C, 0x1E120C, 0x1E120C],
    .ball:    [0x1F6B2A, 0x34A03C, 0x62CC5A, 0xF2F7EC],   // yeşil top; 3 = beyaz dikiş
    .hatRed:  [0x8E1B22, 0xC8323A, 0xE2525A, 0xF07A80],   // Noel şapkası
    .hatWhite: [0xB8C0CC, 0xDCE2EA, 0xF6F8FB, 0xFFFFFF],
    .witch:   [0x17142A, 0x262140, 0x3A3460, 0x544C84],   // cadı şapkası
    .gold:    [0x9A6A12, 0xD9A22C, 0xF2C94E, 0xFFF0A8],   // künye, toka
    .glass:   [0x0E1218, 0x1A222E, 0x2C3846, 0xCFE4F6],   // güneş gözlüğü camı; 3 = parıltı
    .lens:    [0x8EB4D2, 0xB8D6EC, 0xDAECF8, 0xFFFFFF],   // yuvarlak gözlük camı
    .rim:     [0x120C0A, 0x2A1E1A, 0x40302A, 0x5A463C],   // gözlük çerçevesi
    .blue:    [0x1F4E9A, 0x3478D8, 0x5C9AF0, 0x9CC4FA],
    .green:   [0x1F6B34, 0x34A04E, 0x5CC46C, 0x9AE0A0],
    .pink:    [0xB0406E, 0xE06A9A, 0xF496BC, 0xFCC4DA],
    .purple:  [0x4E2A78, 0x7A48B4, 0xA070DC, 0xC8A4F2],
    .yellow:  [0xB8860E, 0xEDBE2E, 0xF8D85A, 0xFFF0A0],
    .orange:  [0xA8480E, 0xE07824, 0xF49A44, 0xFCC07A],
    .mud:     [0x4A2E1C, 0x6A462C, 0x7C5638, 0x8E6A48],
    .catWhite: [0xC4BEC6, 0xE9E6EA, 0xF7F5F4, 0xFFFFFF],
    .catFar:   [0xA8A2AC, 0xC6C1C8, 0xD4D0D6, 0xDEDADF],
    .catGrey:  [0x5E6270, 0x80859A, 0x9CA1B2, 0xB8BCCA],
    .catCream: [0xC49E72, 0xE2C496, 0xEED6B0, 0xF8E8CC],
    .catTan:   [0x8C5E3A, 0xB08058, 0xC69A70, 0xD8B288],
    .catPink:  [0xB86A78, 0xE0949E, 0xF0B4BC, 0xFAD0D6],
    .catEye:   [0x5A2A0C, 0xC06A1C, 0xE89438, 0xFFFFFF],    // bakır; 3 = parıltı
    .whisker:  [0x8A8694, 0xA8A4B0, 0xC4C0CA, 0xDCD8E0],
]
private let outlineColor: UInt32 = 0x1E120C

// MARK: - Piksel tuvali

struct Canvas {
    let w = Sprites.gridW, h: Int
    var mat: [Mat]
    var tone: [Int]
    var layer: [Int]

    /// extraTop: üstte fazladan satır (şapka için)
    init(extraTop: Int = 0) {
        h = Sprites.gridH + extraTop
        mat = Array(repeating: .none, count: Sprites.gridW * h)
        tone = Array(repeating: 1, count: Sprites.gridW * h)
        layer = Array(repeating: 0, count: Sprites.gridW * h)
    }

    func inside(_ x: Int, _ y: Int) -> Bool { x >= 0 && y >= 0 && x < w && y < h }

    mutating func set(_ x: Int, _ y: Int, _ m: Mat, tone t: Int = 1, layer l: Int) {
        guard inside(x, y) else { return }
        let i = y * w + x
        mat[i] = m; tone[i] = max(0, min(3, t)); layer[i] = l
    }

    func at(_ x: Int, _ y: Int) -> Mat { inside(x, y) ? mat[y * w + x] : .none }
    func layerAt(_ x: Int, _ y: Int) -> Int { inside(x, y) ? layer[y * w + x] : 0 }

    /// Normal vektöründen ton: ışık üst-önden geliyor
    static func shade(_ n: V2) -> Int {
        let d = -n.y * 0.85 + n.x * 0.3
        if d > 0.74 { return 3 }
        if d > 0.28 { return 2 }
        if d < -0.42 { return 0 }
        return 1
    }

    static let u = Sprites.unit
    /// Geometri noktasını piksele çevir
    static func px(_ v: V2) -> (Int, Int) { (Int(floor(v.x / u)), Int(floor(v.y / u))) }
    static func center(_ x: Int, _ y: Int) -> V2 { V2((Double(x) + 0.5) * u, (Double(y) + 0.5) * u) }

    /// Bu tuvali, üstünde `rows` boş satır olan daha uzun bir tuvale kopyala
    func padded(top rows: Int) -> Canvas {
        var big = Canvas(extraTop: rows + h - Sprites.gridH)
        let off = rows * w
        for i in 0..<mat.count {
            big.mat[i + off] = mat[i]; big.tone[i + off] = tone[i]; big.layer[i + off] = layer[i]
        }
        return big
    }

    mutating func dot(_ v: V2, _ m: Mat, tone t: Int = 1, layer l: Int) {
        let (x, y) = Canvas.px(v); set(x, y, m, tone: t, layer: l)
    }

    mutating func ellipse(_ c: V2, _ r: V2, rot: Double = 0, _ m: Mat, layer l: Int, bias: Int = 0,
                          pattern: ((Int, Int) -> Int)? = nil) {
        let ext = max(r.x, r.y) + 1
        let u = Canvas.u
        for y in Int(floor((c.y - ext) / u))...Int(ceil((c.y + ext) / u)) {
            for x in Int(floor((c.x - ext) / u))...Int(ceil((c.x + ext) / u)) {
                let p = Canvas.center(x, y) - c
                let local = rotate(p, -rot)
                let q = V2(local.x / r.x, local.y / r.y)
                guard q.x * q.x + q.y * q.y <= 1 else { continue }
                let t = Canvas.shade(rotate(q, rot)) + bias + (pattern?(x, y) ?? 0)
                set(x, y, m, tone: t, layer: l)
            }
        }
    }

    mutating func capsule(_ a: V2, _ b: V2, _ r: Double, _ m: Mat, layer l: Int, bias: Int = 0) {
        let lo = V2(min(a.x, b.x) - r - 1, min(a.y, b.y) - r - 1)
        let hi = V2(max(a.x, b.x) + r + 1, max(a.y, b.y) + r + 1)
        let ab = b - a
        let len2 = max(1e-6, vdot(ab, ab))
        let u = Canvas.u
        for y in Int(floor(lo.y / u))...Int(ceil(hi.y / u)) {
            for x in Int(floor(lo.x / u))...Int(ceil(hi.x / u)) {
                let p = Canvas.center(x, y)
                let t = max(0, min(1, vdot(p - a, ab) / len2))
                let d = p - (a + ab * t)
                let dist = (d.x * d.x + d.y * d.y).squareRoot()
                guard dist <= r else { continue }
                set(x, y, m, tone: Canvas.shade(d / r) + bias, layer: l)
            }
        }
    }

    /// Bir katmanın diğer dolu piksellere değen kenarını koyulaştır (kulak gibi parçaları ayırmak için)
    mutating func darkenEdges(of l: Int) {
        var marks: [Int] = []
        for y in 0..<h {
            for x in 0..<w where layerAt(x, y) == l && at(x, y) != .none {
                for (dx, dy) in [(1, 0), (-1, 0), (0, 1)] {
                    let nl = layerAt(x + dx, y + dy)
                    if at(x + dx, y + dy) != .none && nl != l { marks.append(y * w + x); break }
                }
            }
        }
        for i in marks { tone[i] = 0 }
    }

    /// Düz, az tonlu gölgelendirme: her sütunda üst kenar açık, alt kenar koyu (gövde, boyun, kafa)
    mutating func shadeColumns(of l: Int) {
        for x in 0..<w {
            var y = 0
            while y < h {
                guard layerAt(x, y) == l, at(x, y) != .none, at(x, y) != .eye, at(x, y) != .shine,
                      at(x, y) != .mouth, at(x, y) != .nose, at(x, y) != .tongue else { y += 1; continue }
                let start = y
                while y < h, layerAt(x, y) == l, [.coat, .coatFar, .ear].contains(at(x, y)) { y += 1 }
                let n = y - start
                for k in 0..<n {
                    let i = (start + k) * w + x
                    tone[i] = k == 0 ? 3 : (k <= max(1, n / 5) ? 2 : (k >= n - max(1, n / 4) ? 0 : 1))
                }
                if n == 0 { y += 1 }
            }
        }
    }

    /// Hafif dalgalı tüy dokusu: düzensiz yerleşimli, kısa "~" biçimli açık izler.
    /// Yerleşim parçanın kendi koordinatından (anchor) türetilen hash ile seçilir: desen parçaya bağlı kalır.
    /// every: yaklaşık seyreklik (büyük = daha seyrek)
    mutating func waves(of l: Int, every: Int = 6, seed: Int = 0, anchor: (Int, Int) = (0, 0)) {
        func hash(_ x: Int, _ y: Int) -> UInt32 {
            var v = UInt32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ seed &* 2147483647)
            v = (v ^ (v >> 13)) &* 1274126177
            return v ^ (v >> 16)
        }
        let threshold = UInt32(Double(UInt32.max) / (Double(every) * 2.6))
        var marks: [(Int, Int)] = []
        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) where layerAt(x, y) == l && tone[y * w + x] == 1 && at(x, y) != .none {
                let lx = x - anchor.0, ly = y - anchor.1
                let hv = hash(lx, ly)
                guard hv < threshold else { continue }
                // izin biçimi: bazen kısa, bazen uzun; bazen yukarı, bazen aşağı kıvrılır
                marks.append((x, y))
                let up = (hv >> 3) & 1 == 0
                marks.append((x + 1, up ? y - 1 : y + 1))
                if (hv >> 5) % 3 == 0 { marks.append((x + 2, y)) }
            }
        }
        for (x, y) in marks where x >= 0 && y >= 0 && x < w && y < h
            && layerAt(x, y) == l && tone[y * w + x] == 1 { tone[y * w + x] = 2 }
    }

    /// Sırt çizgisinde hafif kabarık tüy: üst kenara seyrek 1 piksel
    mutating func fluffTop(of l: Int, every: Int = 5) {
        for x in 0..<w where x % every == 2 {
            guard let y = (0..<h).first(where: { layerAt(x, $0) == l && at(x, $0) != .none }), y > 0,
                  at(x, y - 1) == .none else { continue }
            set(x, y - 1, at(x, y), tone: 3, layer: l)
        }
    }

    /// Bir katmanın başka dolu piksellere değen kenarını konturla çiz (bacakları ayırmak için)
    mutating func inkEdges(of l: Int, against others: Set<Int>) {
        var marks: [Int] = []
        for y in 0..<h {
            for x in 0..<w where layerAt(x, y) == l && at(x, y) != .none {
                for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] where others.contains(layerAt(x + dx, y + dy))
                    && at(x + dx, y + dy) != .none {
                    marks.append(y * w + x); break
                }
            }
        }
        for i in marks { mat[i] = .mouth; tone[i] = 1 }
    }

    /// Bacaklar: her satırda arka kenar koyu, ön kenar açık
    mutating func shadeRows(of l: Int) {
        for y in 0..<h {
            var x = 0
            while x < w {
                guard layerAt(x, y) == l, at(x, y) != .none else { x += 1; continue }
                let start = x
                while x < w, layerAt(x, y) == l, at(x, y) != .none { x += 1 }
                for k in start..<x { tone[y * w + k] = (k == start) ? 0 : (k == x - 1 && x - start > 2 ? 2 : 1) }
            }
        }
    }

    func makeImage(scale: CGFloat) -> NSImage {
        var data = [UInt8](repeating: 0, count: w * h * 4)
        func put(_ i: Int, _ v: UInt32) {
            data[i * 4] = UInt8(v >> 16 & 0xFF); data[i * 4 + 1] = UInt8(v >> 8 & 0xFF)
            data[i * 4 + 2] = UInt8(v & 0xFF); data[i * 4 + 3] = 255
        }
        for y in 0..<h {
            for x in 0..<w {
                let i = y * w + x
                if mat[i] != .none {
                    put(i, ramps[mat[i]]![tone[i]])
                } else if [(1, 0), (-1, 0), (0, 1), (0, -1)].contains(where: { let m = at(x + $0.0, y + $0.1); return m != .none && m != .whisker }) {
                    put(i, outlineColor)        // dış kontur
                }
            }
        }
        let provider = CGDataProvider(data: Data(data) as CFData)!
        let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                         space: CGColorSpace(name: CGColorSpace.sRGB)!,
                         bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                         provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        return NSImage(cgImage: cg, size: NSSize(width: CGFloat(w) * scale, height: CGFloat(h) * scale))
    }
}

func rotate(_ v: V2, _ a: Double) -> V2 { V2(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a)) }
func vdot(_ a: V2, _ b: V2) -> Double { a.x * b.x + a.y * b.y }
func length(_ v: V2) -> Double { vdot(v, v).squareRoot() }

// MARK: - İskelet

struct LegPose {
    var paw: V2            // tuval koordinatı
    var metaRot = 0.0      // bilek/topuk altı kemiğin dönüşü (+ = geriye kıvrılır)
}

struct RigPose {
    var origin = V2(30, 26.5)  // gövde merkezi
    var pitch = 0.0            // gövde eğimi (- = ön kısım yukarı)
    var headOffset = V2(0, 0)
    var headRot = 0.0
    var earRot = 0.0           // + = kulak geriye savrulur
    var tailRot = 0.0          // + = kuyruk aşağı
    var eyesClosed = false
    var happyEyes = false      // "^ ^"
    var mouthOpen = false
    var carry = false          // ağzında bir şey var (ağız kapalı)
    var carryBall = true       // ağızdaki şey top mu (rig çizer); değilse oyuncağı DogView çizer
    var facingSign = 1.0       // tuval hep sağa bakar
    var tongue = false
    var furPhase = 0.0         // tüy salınımı (0..1), harekete bağlı
    // yakın ön, uzak ön, yakın arka, uzak arka
    var legs: [LegPose] = []
}

enum Rig {
    static let groundY = 47.6

    // Gövdeye göre noktalar (y aşağı)
    static let rump = V2(-11, -0.5), chest = V2(9, 0.5)
    static let shoulder = V2(8, 2), hip = V2(-17, 2)
    static let neckBase = V2(10, -3), headAnchor = V2(17, -12)
    static let tailRoot = V2(-18.5, -3.5)

    /// Uzak bacakların kökü yakınlardan biraz kaydırılır: dört bacak da ayrı görünür
    /// (önde yakın ön, arkasında uzak ön; gövde ortasına doğru uzak arka, en arkada yakın arka)
    static let farFrontDX = -4.0, farHindDX = 4.0

    static func body(_ p: RigPose, _ v: V2) -> V2 { p.origin + rotate(v, p.pitch) }

    /// 2 kemikli ters kinematik. bend +1: eklem geriye (ön bacak dirseği), -1: ileriye (arka diz)
    static func ik(_ a: V2, _ target: V2, _ l1: Double, _ l2: Double, bend: Double) -> (joint: V2, end: V2) {
        let d = target - a
        var dist = length(d)
        let dir = dist < 1e-6 ? V2(0, 1) : d / dist
        dist = max(abs(l1 - l2) + 0.01, min(l1 + l2 - 0.01, dist))
        let cosA = max(-1, min(1, (l1 * l1 + dist * dist - l2 * l2) / (2 * l1 * dist)))
        let theta = atan2(dir.y, dir.x) + bend * acos(cosA)
        let joint = a + V2(cos(theta), sin(theta)) * l1
        let toT = target - joint
        let lt = length(toT)
        let end = lt < 1e-6 ? joint + V2(0, l2) : joint + toT / lt * l2
        return (joint, end)
    }

    static func neutralLegs(_ p: RigPose) -> [LegPose] {
        let s = body(p, shoulder), h = body(p, hip)
        return [LegPose(paw: V2(s.x + 1.0, groundY)), LegPose(paw: V2(s.x + farFrontDX + 0.5, groundY)),
                LegPose(paw: V2(h.x - 0.5, groundY)), LegPose(paw: V2(h.x + farHindDX - 0.5, groundY))]
    }

    // MARK: Pozlar

    static func pose(for f: Frame) -> RigPose {
        var p = RigPose()
        switch f {
        case .stand(let k):
            p.furPhase = Double(k) / 4
            p.tailRot = [-0.35, -0.1, 0.2, -0.1][k % 4]
            p.legs = neutralLegs(p)
        case .blink:
            p.eyesClosed = true
            p.legs = neutralLegs(p)
        case .walk(let i):
            let t = Double(i) / Double(Sprites.walkFrames)
            p.furPhase = t * 2          // her adımda bir salınım
            p.tailRot = 0.25 * sin(2 * .pi * 2 * t)
            p.earRot = 0.12 * sin(2 * .pi * t)
            let s = body(p, shoulder), h = body(p, hip)
            // yanal sıralı yürüyüş: yakın arka, yakın ön, uzak arka, uzak ön
            let phases = [0.25, 0.75, 0.0, 0.5]
            let roots = [s.x + 1.0, s.x + farFrontDX + 0.5, h.x - 0.5, h.x + farHindDX - 0.5]
            p.legs = (0..<4).map { k in
                let (dx, lift, swing) = gait((t + phases[k]).truncatingRemainder(dividingBy: 1))
                let front = k < 2
                return LegPose(paw: V2(roots[k] + dx, groundY - lift * (front ? 3.2 : 2.6)),
                               metaRot: swing * (front ? 1.25 : 0.55))
            }
        case .run(let i):
            // Dörtnala: t=0 gerilme (ön bacaklar öne, arka bacaklar geriye uzanır, havada),
            // t=0.5 toplanma (dört bacak gövdenin altında, sırt yuvarlak)
            let t = Double(i) / Double(Sprites.runFrames)
            let a = 2 * Double.pi * t
            p.furPhase = t * 2
            p.origin.y -= 0.6 + 1.6 * max(0, cos(2 * a))    // iki havada kalma anı
            p.pitch = 0.10 * sin(a)                          // arka iterken ön kalkar
            p.earRot = 0.8 + 0.25 * cos(a)                   // kulaklar geriye savrulur
            p.tailRot = -0.2 + 0.25 * sin(a + 1.0)
            p.headRot = -0.04 * cos(a)
            let s = body(p, shoulder), h = body(p, hip)
            let spread = 0.95                                 // ~55°
            func leg(_ root: V2, _ phase: Double, front: Bool) -> LegPose {
                let b = 2 * Double.pi * (t + phase)
                let theta = (front ? -spread : spread) * cos(b)
                // ileri salınırken bacak katlanır (ön: t 0.5→1, arka: t 0→0.5)
                let swing = front ? max(0, -sin(b)) : max(0, sin(b))
                let len = (front ? 19.0 : 21.0) * (1 - 0.22 * swing)
                var paw = root + rotate(V2(0, len), theta)
                paw.y = min(paw.y, groundY)
                return LegPose(paw: paw, metaRot: (front ? 1.5 : 0.8) * swing)
            }
            p.legs = [leg(s + V2(1.5, 0), 0.0, front: true), leg(s + V2(farFrontDX + 1.5, 0), 0.07, front: true),
                      leg(h, 0.0, front: false), leg(h + V2(farHindDX, 0), 0.07, front: false)]
        case .sit(let k):
            p.origin = V2(29, 30)
            p.pitch = -0.5
            p.headOffset = V2(-1.5, 2.5)
            p.tongue = true
            p.furPhase = Double(k) / 2
            p.tailRot = k == 0 ? 0.9 : 0.6
            let s = body(p, shoulder), h = body(p, hip)
            p.legs = [LegPose(paw: V2(s.x + 1.5, groundY)), LegPose(paw: V2(s.x - 1.5, groundY)),
                      LegPose(paw: V2(h.x + 9.5, groundY), metaRot: -1.3),
                      LegPose(paw: V2(h.x + 12, groundY), metaRot: -1.3)]
        case .lie(let k):
            p = pose(for: .sleep(0))
            p.eyesClosed = false
            p.headOffset = V2(4.5, 8.5)         // kafa kalkık, etrafı izliyor
            p.tailRot = k == 0 ? 0.7 : 1.1
            p.furPhase = Double(k) * 0.25
        case .lieHappy(let k):
            p = pose(for: .lie(k))
            p.happyEyes = true
            p.tailRot = k == 0 ? 0.5 : 1.2
        case .happy(let k):
            p = pose(for: .stand(0))
            p.happyEyes = true
            p.tongue = true
            p.tailRot = [-0.55, 0.25, -0.55, 0.25][k % 4]
            p.furPhase = Double(k) / 4
            p.headRot = -0.06
        case .eat(let k):
            p = pose(for: .stand(0))
            p.headOffset = V2(3.5, 10.5 + Double(k))
            p.headRot = 0.55
            p.earRot = -0.15
            p.tailRot = [0.0, -0.3][k % 2]
            p.furPhase = Double(k) * 0.5
        case .scratch(let k):
            p = pose(for: .sit(0))
            p.tongue = false
            p.happyEyes = true
            p.headRot = k % 2 == 0 ? 0.18 : 0.42          // kafayı kaşınan tarafa yatırıp sallar
            p.headOffset = p.headOffset + V2(0, k % 2 == 0 ? 0 : 1)
            p.earRot = k % 2 == 0 ? -0.25 : 0.2
            p.furPhase = Double(k) / 4
            let h = body(p, hip)
            p.legs[2] = LegPose(paw: V2(h.x + 16 + Double(k % 2), groundY - 7 + Double(k % 2) * 2.5), metaRot: -0.5)
        case .stretch:
            p.origin = V2(31, 30)
            p.pitch = 0.33
            p.tailRot = -0.5
            p.headOffset = V2(2, 5)
            p.headRot = -0.15
            let s = body(p, shoulder), h = body(p, hip)
            p.legs = [LegPose(paw: V2(s.x + 10, groundY), metaRot: -1.4), LegPose(paw: V2(s.x + 8, groundY), metaRot: -1.4),
                      LegPose(paw: V2(h.x - 0.5, groundY)), LegPose(paw: V2(h.x + farHindDX - 0.5, groundY))]
        case .yawn:
            p = pose(for: .sit(0))
            p.eyesClosed = true
            p.mouthOpen = true
            p.headRot = -0.3
        case .alert:
            p = pose(for: .stand(0))
            p.headRot = -0.14
            p.headOffset = V2(0.5, -1.5)
            p.earRot = -0.35
            p.tailRot = -0.45
        case .sleep(let k):
            p.origin = V2(29, 39 + (k == 1 ? 0.4 : 0))
            p.furPhase = Double(k) * 0.25
            p.headOffset = V2(5, 13.5)
            p.headRot = 0.05
            p.earRot = -0.15
            p.tailRot = 1.1
            p.eyesClosed = true
            let s = body(p, shoulder), h = body(p, hip)
            p.legs = [LegPose(paw: V2(s.x + 10, groundY), metaRot: -1.45),
                      LegPose(paw: V2(s.x + 8, groundY), metaRot: -1.45),
                      LegPose(paw: V2(h.x + 7, groundY), metaRot: -1.35),
                      LegPose(paw: V2(h.x + 8, groundY), metaRot: -1.35)]
        case .tug(let k):
            // geriye yaslanıp çekiyor: arka alçak, kafa aşağıda ve öne uzanmış, kafayı iki yana sallar
            p.origin = V2(27.5, 28.5)
            p.pitch = -0.12
            p.headOffset = V2(3.5, 7.5)
            p.headRot = k == 0 ? 0.30 : 0.48
            p.earRot = k == 0 ? -0.3 : 0.35
            p.tailRot = k == 0 ? -0.55 : -0.2
            p.furPhase = Double(k) * 0.5
            let s = body(p, shoulder), h = body(p, hip)
            p.legs = [LegPose(paw: V2(s.x + 6.5, groundY), metaRot: -0.5), LegPose(paw: V2(s.x + 4.5, groundY), metaRot: -0.5),
                      LegPose(paw: V2(h.x + 3.5, groundY), metaRot: -0.6), LegPose(paw: V2(h.x + 5.5, groundY), metaRot: -0.6)]
        case .chew(let k):
            p = pose(for: .lie(0))
            p.headOffset = V2(6.5, 12.5 + Double(k) * 0.6)
            p.headRot = 0.28 + Double(k) * 0.08
            p.happyEyes = k == 1
            p.tailRot = k == 0 ? 0.6 : 1.0
            p.furPhase = Double(k) * 0.25
        case .dig(let k):
            p = pose(for: .stretch)
            p.headOffset = V2(3, 7)
            p.headRot = 0.25
            p.earRot = -0.2
            p.tailRot = k == 0 ? -0.6 : -0.3
            p.furPhase = Double(k) * 0.5
            let s = body(p, shoulder)
            p.legs[0] = k == 0 ? LegPose(paw: V2(s.x + 11, groundY), metaRot: -1.3)
                               : LegPose(paw: V2(s.x + 7, groundY - 4), metaRot: 0.6)
            p.legs[1] = k == 0 ? LegPose(paw: V2(s.x + 6, groundY - 3), metaRot: 0.6)
                               : LegPose(paw: V2(s.x + 10, groundY), metaRot: -1.3)
        case .paw(let k):
            p = pose(for: .sit(0))
            p.happyEyes = true
            p.headRot = -0.12
            p.tailRot = k == 0 ? 0.5 : 0.9
            p.furPhase = Double(k) * 0.5
            let s = body(p, shoulder)
            p.legs[0] = LegPose(paw: V2(s.x + 17, s.y + (k == 0 ? -5 : -3)), metaRot: -1.7)
        case .beg(let k):
            p.origin = V2(26, 29 - Double(k) * 0.5)
            p.pitch = -1.15
            p.headOffset = V2(-4, 8.5)
            p.headRot = -0.1
            p.tongue = true
            p.happyEyes = k == 1
            p.tailRot = k == 0 ? 0.6 : 1.0
            p.furPhase = Double(k) * 0.5
            let s = body(p, shoulder), h = body(p, hip)
            let up = Double(k) * 1.2
            p.legs = [LegPose(paw: s + V2(11, 3 - up), metaRot: 1.3), LegPose(paw: s + V2(9, 4 - up), metaRot: 1.3),
                      LegPose(paw: V2(h.x + 8, groundY), metaRot: -1.3), LegPose(paw: V2(h.x + 10.5, groundY), metaRot: -1.3)]
        case .bow(let k):
            p = pose(for: .stretch)
            p.happyEyes = true
            p.tongue = true
            p.tailRot = k == 0 ? -0.8 : -0.25
            p.furPhase = Double(k) * 0.5
        case .dead:
            p.eyesClosed = true
            p.tongue = true
            p.mouthOpen = true
            p.tailRot = 1.3      // ters dönünce kuyruk yukarı bakar
            p.earRot = 0.9
            p.headOffset = V2(5, 11)
            p.headRot = 0.3
            let s = body(p, shoulder), h = body(p, hip)
            p.legs = [LegPose(paw: s + V2(1.5, 15), metaRot: 0.5), LegPose(paw: s + V2(-1, 14.5), metaRot: 0.5),
                      LegPose(paw: h + V2(-1.5, 16), metaRot: 0.4), LegPose(paw: h + V2(1, 15.5), metaRot: 0.4)]
        case .pant(let k):
            p = pose(for: .stand(k * 2))
            p.tongue = true
            p.mouthOpen = true
            p.origin.y += Double(k) * 0.4
            p.headOffset = V2(0, Double(k) * 0.4)
            p.earRot = 0.1
        case .jump:
            p.furPhase = 0.25
            p.pitch = -0.3
            p.earRot = 0.8
            p.tailRot = -0.3
            let s = body(p, shoulder), h = body(p, hip)
            p.legs = [LegPose(paw: s + V2(-1, 13), metaRot: 1.7), LegPose(paw: s + V2(-3, 12.5), metaRot: 1.7),
                      LegPose(paw: h + V2(-10, 14), metaRot: 0.9), LegPose(paw: h + V2(-8, 15), metaRot: 0.9)]
        case .fall:
            p.furPhase = 0.75
            p.pitch = 0.15
            p.earRot = 2.0
            p.tailRot = -0.5
            let s = body(p, shoulder), h = body(p, hip)
            p.legs = [LegPose(paw: s + V2(5, 17.5), metaRot: -0.3), LegPose(paw: s + V2(3, 17), metaRot: -0.3),
                      LegPose(paw: h + V2(-3, 17.5), metaRot: 0.3), LegPose(paw: h + V2(-1, 17), metaRot: 0.3)]
        case .held:
            p.pitch = 0.05
            p.tailRot = 0.8
            let s = body(p, shoulder), h = body(p, hip)
            p.legs = [LegPose(paw: s + V2(1, 19.5)), LegPose(paw: s + V2(-0.5, 19.5)),
                      LegPose(paw: h + V2(1.5, 21), metaRot: 0.2), LegPose(paw: h + V2(0, 21), metaRot: 0.2)]
        }
        return p
    }

    /// Dörtnala: yerdeyken pati geriye iter; havadayken ön bacaklar öne uzanır, arka bacaklar altına toplanır
    static func runGait(_ ph: Double, front: Bool) -> (Double, Double) {
        let L = Sprites.runStride, duty = Sprites.runDuty
        if ph < duty {
            let s = ph / duty
            return (L / 2 - L * s, 0)
        }
        let s = (ph - duty) / (1 - duty)
        let e = s * s * (3 - 2 * s)
        let x = -L / 2 + (L + (front ? 2 : 0)) * e - (front ? 2 * sin(.pi * s) : 0)
        let lift = (front ? 5.5 : 4.0) * sin(.pi * min(1, s * 1.15))
        return (x, lift)
    }

    /// Bir patinin adım döngüsündeki konumu: (ileri-geri, kalkış 0..1, salınım 0..1)
    static func gait(_ ph: Double) -> (Double, Double, Double) {
        let L = Sprites.stride, duty = Sprites.duty
        if ph < duty {
            let s = ph / duty
            return (L / 2 - L * s, 0, 0)
        }
        let s = (ph - duty) / (1 - duty)
        let e = s * s * (3 - 2 * s)
        return (-L / 2 + L * e, sin(.pi * s), sin(.pi * s))
    }

    // MARK: Çizim

    static let layerFarHind = 1, layerFarFront = 2, layerTail = 3, layerBody = 4,
               layerNearHind = 5, layerNearFront = 6, layerHead = 7, layerEar = 8, layerHat = 9,
               layerWear = 10, layerGlasses = 11
    static let headScale = 1.25

    /// Tüy salınımı: (yatay, dikey) piksel kayması
    static func sway(_ p: RigPose) -> (Int, Int) {
        let a = 2 * Double.pi * p.furPhase
        return (Int((sin(a) * 0.6).rounded()), 0)   // yalnızca hafif yatay kıpırtı
    }

    static func draw(_ p: RigPose, on c: inout Canvas, look: Look = .plain) {
        let legs = p.legs
        let (sx, sy) = sway(p)
        // 1) uzak bacaklar
        drawHind(p, legs[3], .coatFar, layerFarHind, &c, rootDX: farHindDX)
        drawFront(p, legs[1], .coatFar, layerFarFront, &c, rootDX: farFrontDX)

        // 2) kuyruk: uzun, yukarı kalkık, ucu hafif öne kıvrık, tüylü
        let tr = body(p, tailRoot)
        let a1 = -2.05 + p.pitch + p.tailRot
        let mid = tr + V2(cos(a1), sin(a1)) * 6.5
        let a2 = a1 + 0.55 + p.tailRot * 0.4
        let tip = mid + V2(cos(a2), sin(a2)) * 6.0
        c.capsule(tr, mid, 2.7, .coat, layer: layerTail)
        c.capsule(mid, tip, 2.1, .coat, layer: layerTail)
        // arka taraftaki tüy saçağı
        let back = V2(cos(a1 - .pi / 2), sin(a1 - .pi / 2)) * -1.6
        c.capsule(tr + back, mid + back * 1.3, 1.7, .coat, layer: layerTail)
        c.capsule(mid + back * 1.3, tip + back * 0.6, 1.3, .coat, layer: layerTail)

        // 3) gövde + boyun
        c.capsule(body(p, rump), body(p, chest), 7.4, .coat, layer: layerBody)
        c.ellipse(body(p, rump), V2(8.6, 7.8), rot: p.pitch, .coat, layer: layerBody)
        c.ellipse(body(p, chest), V2(9.2, 8.8), rot: p.pitch, .coat, layer: layerBody)
        let ha = body(p, headAnchor) + p.headOffset
        c.capsule(body(p, neckBase), ha + V2(-2, 4), 5.6, .coat, layer: layerBody)
        // yakın bacakların üst kısımları (uyluk, üst kol) gövdenin parçası: aynı gölgeyle kaynaşır
        drawHind(p, legs[2], .coat, layerBody, &c, part: .upper)
        drawFront(p, legs[0], .coat, layerBody, &c, part: .upper)
        featherBelly(p, &c)
        c.shadeColumns(of: layerBody)
        let o = Canvas.px(p.origin)
        c.waves(of: layerBody, every: 7, anchor: (o.0 + sx, o.1 + sy))
        c.shadeRows(of: layerTail)
        let t0 = Canvas.px(tr)
        c.waves(of: layerTail, every: 3, seed: 1, anchor: (t0.0 - sx, t0.1 - sy))

        // 4) yakın bacaklar: gövdenin içinde kalan kısımları gövdeye karışır, bacak karnın altından çıkar
        let bodyLayer = c.layer, bodyTone = c.tone
        drawHind(p, legs[2], .coat, layerNearHind, &c, part: .lower)
        drawFront(p, legs[0], .coat, layerNearFront, &c, part: .lower)
        for l in [layerFarHind, layerFarFront, layerNearHind, layerNearFront] { c.shadeRows(of: l) }
        for i in 0..<c.layer.count where bodyLayer[i] == layerBody
            && (c.layer[i] == layerNearHind || c.layer[i] == layerNearFront) {
            c.layer[i] = layerBody; c.tone[i] = bodyTone[i]; c.mat[i] = .coat
        }
        // uzak bacaklar yakın bacaklardan siyah çizgiyle ayrılır; karına değen yerde sadece koyulaşır
        c.inkEdges(of: layerFarHind, against: [layerNearHind, layerNearFront])
        c.inkEdges(of: layerFarFront, against: [layerNearHind, layerNearFront])

        // 4a) kir: gövdede çamur lekeleri, patilerde toz (kıyafet üstünü örter)
        if look.dirt > 0 { drawDirt(look.dirt, p, &c) }

        // 4b) kıyafet (kafa ve kulak üstüne biner)
        if look.cloth != .none { drawCloth(look.cloth, look.clothColor.mat, p, ha, &c) }

        // 5) kafa
        drawHead(p, ha, &c, sway: (sx, sy))

        // 6) aksesuarlar (kulağın üstünde görünür)
        if look.neck != .none { drawNeck(look.neck, look.color.mat, p, ha, &c) }
        if look.eyes != .none { drawEyewear(look.eyes, p, ha, &c) }
    }

    /// Karın ve göğüs altındaki saçaklı tüyler
    static func featherBelly(_ p: RigPose, _ c: inout Canvas) {
        let shift = Canvas.px(p.origin).0 + sway(p).0
        let from = Canvas.px(body(p, rump)).0 - 1, to = Canvas.px(body(p, chest)).0 + 4
        let lens = [1, 2, 1, 2, 2, 1, 2]
        for x in from...to {
            var yb = -1
            for y in stride(from: c.h - 1, through: 0, by: -1) where c.layerAt(x, y) == layerBody && c.at(x, y) != .none {
                yb = y; break
            }
            guard yb >= 0 else { continue }
            let n = lens[(((x - shift) % lens.count) + lens.count) % lens.count]
            for k in 1...n where c.at(x, yb + k) == .none {
                c.set(x, yb + k, .coat, layer: layerBody)
            }
        }
    }

    enum LegPart { case all, upper, lower }

    /// Ön bacak: omuz → dirsek (üst kol, gövdeyle kaynaşır) → bilek → pati
    static func drawFront(_ p: RigPose, _ leg: LegPose, _ m: Mat, _ l: Int, _ c: inout Canvas,
                          rootDX: Double = 0, part: LegPart = .all) {
        let s = body(p, shoulder + V2(rootDX, 0))
        let meta = rotate(V2(0.5, 3.4), leg.metaRot)
        let (elbow, wrist) = ik(s, leg.paw - meta, 8.0, 8.2, bend: 1)
        let paw = wrist + meta
        if part != .lower {
            c.capsule(s, elbow, 3.8, m, layer: l)
        }
        if part != .upper {
            c.capsule(elbow, elbow + (wrist - elbow) * 0.4, 2.9, m, layer: l)   // kademeli incelme
            c.capsule(elbow, wrist, 2.3, m, layer: l)
            c.capsule(elbow + V2(-1.5, 1.5), wrist + V2(-1.2, -1.5), 1.3, m, layer: l)   // arka tüy
            c.capsule(wrist, paw, 2.0, m, layer: l)
            let fwd = rotate(V2(1, 0), leg.metaRot)
            c.ellipse(paw + fwd * 1.0 + V2(0, 0.1), V2(2.9, 1.7), rot: leg.metaRot, m, layer: l)
        }
    }

    /// Arka bacak: kalça → diz (uyluk, gövdeyle kaynaşır) → topuk → pati
    static func drawHind(_ p: RigPose, _ leg: LegPose, _ m: Mat, _ l: Int, _ c: inout Canvas,
                         rootDX: Double = 0, part: LegPart = .all) {
        let h = body(p, hip + V2(rootDX, 0))
        let meta = rotate(V2(0.7, 5.8), leg.metaRot)
        let (stifle, hock) = ik(h, leg.paw - meta, 9.0, 8.6, bend: -1)
        let paw = hock + meta
        if part != .lower {
            c.capsule(h + V2(1.5, -1.5), stifle, 5.0, m, layer: l)        // dolgun uyluk / kalça
        }
        if part != .upper {
            c.capsule(stifle, stifle + (hock - stifle) * 0.45, 3.3, m, layer: l)   // kademeli incelme
            c.capsule(stifle, hock, 2.5, m, layer: l)
            c.capsule(stifle + V2(-1.8, 1.0), hock + V2(-1.4, -0.5), 1.4, m, layer: l)   // arka tüy
            c.capsule(hock, paw, 1.9, m, layer: l)
            let fwd = rotate(V2(1, 0), leg.metaRot)
            c.ellipse(paw + fwd * 1.1 + V2(0, 0.1), V2(3.0, 1.7), rot: leg.metaRot, m, layer: l)
        }
    }

    /// Ağızdaki oyuncağın tuval koordinatı (drawHead'deki top konumuyla aynı)
    static func mouth(_ p: RigPose) -> V2 {
        let a = body(p, headAnchor) + p.headOffset
        return a + rotate(V2(6.2, 7.6) * headScale, p.headRot)
    }

    static func drawHead(_ p: RigPose, _ a: V2, _ c: inout Canvas, sway: (Int, Int) = (0, 0)) {
        let r = p.headRot, k = headScale
        func hp(_ x: Double, _ y: Double) -> V2 { a + rotate(V2(x, y) * k, r) }
        let L = layerHead

        // kubbe kafatası + belirgin alın geçişi + kare, dolgun burun
        c.ellipse(hp(0, 0), V2(5.8, 5.2) * k, rot: r, .coat, layer: L)
        c.ellipse(hp(5.6, 2.7), V2(4.3, 3.5) * k, rot: r, .coat, layer: L)
        c.ellipse(hp(5.2, p.mouthOpen ? 6.6 : 5.0), V2(3.9, 2.1) * k, rot: r, .coat, layer: L)   // sarkık dudak / alt çene
        c.shadeColumns(of: L)
        if p.mouthOpen {
            c.ellipse(hp(6.2, 4.9), V2(3.0, 1.5) * k, rot: r, .mouth, layer: L)      // açık ağız
        }
        if p.mouthOpen {
            c.ellipse(hp(5.6, 5.7), V2(1.9, 0.9) * k, rot: r, .tongue, layer: L)   // dil ağzın içinde
            if p.tongue { c.ellipse(hp(5.3, 7.3), V2(1.4, 1.9) * k, rot: r, .tongue, layer: L) }   // sarkan dil (soluma)
        } else if p.tongue {
            c.ellipse(hp(5.0, 6.8), V2(1.4, 1.8) * k, rot: r, .tongue, layer: L)
        }
        if p.carry && p.carryBall {
            // tenis topu: ağzın önünde, arka üst kısmı dudağın arkasında
            let (bx, by) = Canvas.px(hp(6.2, 7.6))
            let R = 3.7
            for yy in (by - 5)...(by + 5) {
                for xx in (bx - 5)...(bx + 5) {
                    let dx = Double(xx - bx) * p.facingSign, dy = Double(yy - by)
                    let d = (dx * dx + dy * dy).squareRoot()
                    guard d <= R else { continue }
                    if c.at(xx, yy) == .coat && dx < 1 && dy < -0.5 { continue }   // dudağın arkasında
                    let l = -(dx * 0.5 + dy * 0.85) / R
                    var t = l > 0.25 ? 2 : 1
                    if d > R - 1.0 && l < 0.1 { t = 0 }
                    // kıvrık beyaz dikiş
                    let sd = ((dx - 3.2) * (dx - 3.2) + (dy + 2.6) * (dy + 2.6)).squareRoot()
                    if abs(sd - 4.2) < 0.5 && d < R - 0.6 { t = 3 }
                    c.set(xx, yy, .ball, tone: t, layer: L)
                }
            }
        }
        if p.carry {
            // ağız köşesi
            let (mx, my) = Canvas.px(hp(4.6, 5.0))
            c.set(mx, my, .mouth, layer: L)
        }
        // ağız çizgisi
        if !p.mouthOpen && !p.carry { for x in stride(from: 4.6, through: 8.8, by: 0.6) { c.dot(hp(x, 4.4), .mouth, layer: L) } }
        // burun
        c.ellipse(hp(9.0, 1.2), V2(1.5, 1.6) * k, rot: r, .nose, layer: L)
        c.dot(hp(8.7, 0.3), .nose, tone: 3, layer: L)
        // göz (2x2, beyaz parıltı)
        let (ex, ey) = Canvas.px(hp(3.4, 0.4))
        if p.happyEyes {
            c.set(ex - 1, ey, .mouth, layer: L); c.set(ex, ey - 1, .mouth, layer: L); c.set(ex + 1, ey, .mouth, layer: L)
        } else if p.eyesClosed {
            c.set(ex - 1, ey, .mouth, layer: L); c.set(ex, ey, .mouth, layer: L)
        } else {
            for (dx, dy) in [(-1, -1), (0, -1), (-1, 0), (0, 0)] { c.set(ex + dx, ey + dy, .eye, layer: L) }
            c.set(ex, ey - 1, .shine, layer: L)
        }

        // uzun, dalgalı kulak: gözün arkasından boynu örterek sarkar
        let at = hp(-1.4, 0.6)
        let er = p.earRot
        let center = at + rotate(V2(0, 7.4) * k, er)
        c.ellipse(center, V2(4.3, 8.6) * k, rot: er, .ear, layer: layerEar)
        c.shadeRows(of: layerEar)
        let ec = Canvas.px(center)
        c.waves(of: layerEar, every: 5, seed: 2, anchor: (ec.0 - sway.0, ec.1 + sway.1))
        // saçaklı uç
        let tipC = at + rotate(V2(0, 15.6) * k, er)
        for (i, dx) in [-2.4, -0.6, 1.2, 2.8].enumerated() {
            c.dot(tipC + rotate(V2(dx, i % 2 == 0 ? 1.6 : 0.4) * k, er), .ear, tone: i % 2 == 0 ? 0 : 1, layer: layerEar)
        }
        c.darkenEdges(of: layerEar)
    }

    /// Noel şapkası: kafatasının üstünde beyaz kenar, arkaya sarkan kırmızı külah, ucunda ponpon.
    /// shiftRows: tuvalin üstüne eklenen boş satır sayısı (geometri o kadar aşağı kayar)
    static func drawSantaHat(_ p: RigPose, shiftRows: Int, _ c: inout Canvas) {
        let k = headScale, r = p.headRot
        let a0 = body(p, headAnchor) + p.headOffset + V2(0, Double(shiftRows) * Canvas.u)
        func hp(_ x: Double, _ y: Double) -> V2 { a0 + rotate(V2(x, y) * k, r) }
        let L = layerHat
        // külah: kafa koordinatında üçgen (arkaya ve biraz aşağı sarkar)
        let a = V2(-5.3, -3.5), b = V2(3.6, -4.7), tip = V2(-6.4, -12.8)
        func inTri(_ q: V2) -> Bool {
            func side(_ p1: V2, _ p2: V2) -> Double { (p2.x - p1.x) * (q.y - p1.y) - (p2.y - p1.y) * (q.x - p1.x) }
            let d1 = side(a, b), d2 = side(b, tip), d3 = side(tip, a)
            return !((d1 < 0 || d2 < 0 || d3 < 0) && (d1 > 0 || d2 > 0 || d3 > 0))
        }
        let corners = [a, b, tip].map { hp($0.x, $0.y) }
        let lo = V2(corners.map(\.x).min()! - 1, corners.map(\.y).min()! - 1)
        let hi = V2(corners.map(\.x).max()! + 1, corners.map(\.y).max()! + 1)
        let u = Canvas.u
        let origin = hp(0, 0)
        for y in Int(floor(lo.y / u))...Int(ceil(hi.y / u)) {
            for x in Int(floor(lo.x / u))...Int(ceil(hi.x / u)) {
                let q = rotate(Canvas.center(x, y) - origin, -r) / k
                guard inTri(q) else { continue }
                // ışık önden-üstten: ön kenar açık, arka koyu
                let t = q.x > 0.5 ? 2 : (q.x < -5.6 ? 0 : 1)
                c.set(x, y, .hatRed, tone: t, layer: L)
            }
        }
        // kıvrımın gölgesi
        c.capsule(hp(-3.4, -7.0), hp(-5.4, -10.2), 0.5, .hatRed, layer: L, bias: -1)
        // beyaz kürk kenar
        c.capsule(hp(-5.4, -3.3), hp(4.0, -4.5), 1.3 * k, .hatWhite, layer: L)
        // ponpon
        c.ellipse(hp(-6.9, -12.9), V2(1.8, 1.8) * k, .hatWhite, layer: L)
        c.darkenEdges(of: L)
    }
}
