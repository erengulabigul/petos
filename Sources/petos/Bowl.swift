import AppKit

/// Mama kabı (koddan üretilen pixel art). food: 0 boş … 3 dolu
enum BowlArt {
    static let gridW = 26, gridH = 15
    static let scale: CGFloat = 2
    static var size: NSSize { NSSize(width: CGFloat(gridW) * scale, height: CGFloat(gridH) * scale) }
    /// Kabın ağzının (kenarının) üstten yüksekliği
    static let rimRow = 6

    private static let cx = 13.0
    private static let reds: [UInt32] = [0x7A1E1A, 0xA82C25, 0xD0453A, 0xEE7462, 0xF8A08E]
    private static let kibble: [UInt32] = [0x5A2E14, 0x8A4A22, 0xB56E36, 0xD39457]
    private static let outline: UInt32 = 0x1E120C

    private static func inBowl(_ x: Double, _ y: Double) -> Bool {
        let rimY = Double(rimRow)
        if pow((x - cx) / 12.6, 2) + pow((y - rimY) / 3.2, 2) <= 1 { return true }
        guard y >= rimY else { return false }
        let t = (y - rimY) / 8.0                       // kenardan tabana
        let half = 12.6 - 2.0 * t
        if y <= 13.4 { return abs(x - cx) <= half }
        return pow((x - cx) / 10.6, 2) + pow((y - 13.4) / 1.5, 2) <= 1
    }

    private static func inOpening(_ x: Double, _ y: Double) -> Bool {
        pow((x - cx) / 10.4, 2) + pow((y - Double(rimRow)) / 2.0, 2) <= 1
    }

    /// Mama yığını
    private static func inFood(_ x: Double, _ y: Double, _ food: Int) -> Bool {
        guard food > 0 else { return false }
        let h = [0.0, 1.2, 2.6, 4.0][min(food, 3)]
        let top = Double(rimRow) - h * (1 - pow((x - cx) / 10.0, 2))
        return y >= top && y <= Double(rimRow) + 1 && abs(x - cx) <= 10
    }

    static func render(food: Int, frontOnly: Bool = false) -> NSImage {
        let w = gridW, h = gridH
        var px = [UInt32](repeating: 0, count: w * h)
        func get(_ x: Int, _ y: Int) -> UInt32 { x < 0 || y < 0 || x >= w || y >= h ? 0 : px[y * w + x] }
        for y in 0..<h {
            for x in 0..<w {
                let fx = Double(x) + 0.5, fy = Double(y) + 0.5
                if frontOnly && y < rimRow { continue }
                if inFood(fx, fy, food) && !(frontOnly) {
                    let hsh = (x &* 73 &+ y &* 151 &+ (x * y) % 7) % 9
                    px[y * w + x] = hsh < 2 ? kibble[0] : hsh < 5 ? kibble[1] : hsh < 8 ? kibble[2] : kibble[3]
                    continue
                }
                guard inBowl(fx, fy) else { continue }
                if inOpening(fx, fy) {
                    if frontOnly { continue }
                    px[y * w + x] = fy < Double(rimRow) ? reds[0] : 0x4F1411     // iç gölge
                    continue
                }
                // dış yüzey: soldan ışık, aşağı doğru koyulaşır
                let lx = (fx - cx) / 12.6
                var i = lx < -0.55 ? 3 : lx < 0.35 ? 2 : lx < 0.75 ? 1 : 0
                if fy > 12.5 { i = max(0, i - 1) }
                if fy < Double(rimRow) + 1.5 && fy > Double(rimRow) - 3.5 && !inOpening(fx, fy + 1) && fy < Double(rimRow) { i = min(4, i + 1) }
                px[y * w + x] = reds[i]
            }
        }
        // ön yüzde küçük beyaz kemik
        let by = 10
        for (dx, dy) in [(-3, 0), (-2, 0), (-1, 0), (0, 0), (1, 0), (2, 0), (-4, -1), (-4, 1), (3, -1), (3, 1)] {
            let X = Int(cx) + dx, Y = by + dy
            if get(X, Y) != 0 { px[Y * w + X] = 0xFFF4DE }
        }
        // dış çizgi
        var out = px
        for y in 0..<h {
            for x in 0..<w where px[y * w + x] == 0 {
                if get(x - 1, y) != 0 || get(x + 1, y) != 0 || get(x, y - 1) != 0 || get(x, y + 1) != 0 {
                    if frontOnly && y <= rimRow { continue }
                    out[y * w + x] = outline
                }
            }
        }
        return makeImage(out, w: w, h: h, scale: scale)
    }

    static let images: [NSImage] = (0...3).map { render(food: $0) }
    static let front: NSImage = render(food: 0, frontOnly: true)
}

final class BowlController {
    let panel: NSPanel
    private let view: BowlView
    /// 0 boş … 3 dolu
    var food: Int {
        didSet { UserDefaults.standard.set(food, forKey: "bowlFood"); view.needsDisplay = true }
    }
    /// Karamel yemek yiyor (ön kısmı DogView çizer)
    var eating = false { didSet { view.needsDisplay = true } }
    var onFill: (() -> Void)?

    /// Kullanıcı menüden gösterdi mi
    var visible: Bool {
        didSet {
            UserDefaults.standard.set(visible, forKey: "bowlVisible")
            updateShown()
        }
    }
    /// Karamel gizliyken geçici olarak saklanır
    var suppressed = false { didSet { updateShown() } }

    private func updateShown() {
        visible && !suppressed ? panel.orderFrontRegardless() : panel.orderOut(nil)
    }

    func rectCG(primaryHeight: CGFloat) -> CGRect {
        let f = panel.frame
        return CGRect(x: f.minX, y: primaryHeight - f.maxY, width: f.width, height: f.height)
    }

    init(bedFrame: NSRect) {
        let size = BowlArt.size
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        view = BowlView(frame: NSRect(origin: .zero, size: size))
        panel.contentView = view

        let d = UserDefaults.standard
        food = d.object(forKey: "bowlFood") as? Int ?? 3
        if let x = d.object(forKey: "bowlX") as? Double, let y = d.object(forKey: "bowlY") as? Double {
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        } else {
            panel.setFrameOrigin(BowlController.origin(nextTo: bedFrame, width: size.width))
        }
        fitOnScreen(panel)
        visible = d.object(forKey: "bowlVisible") as? Bool ?? true
        view.controller = self
        if visible { panel.orderFrontRegardless() }
    }

    /// Yatağın yanına koy: solunda yer yoksa sağına
    func place(nextTo bed: NSRect) {
        panel.setFrameOrigin(BowlController.origin(nextTo: bed, width: panel.frame.width))
    }

    static func origin(nextTo bed: NSRect, width w: CGFloat) -> NSPoint {
        let screen = NSScreen.screens.first(where: { $0.frame.intersects(bed) }) ?? NSScreen.screens.first
        let v = screen?.visibleFrame ?? bed
        var x = bed.minX - w - 40
        if x < v.minX + 4 { x = bed.maxX + 40 }
        return NSPoint(x: x, y: bed.minY)
    }

    func savePosition() {
        UserDefaults.standard.set(Double(panel.frame.minX), forKey: "bowlX")
        UserDefaults.standard.set(Double(panel.frame.minY), forKey: "bowlY")
    }

    /// Doldur. Zaten doluysa da Karamel'e haber verir (acıktıysa gelip yer, tokken söyler).
    func fill() {
        if food < 3 { food = 3 }
        onFill?()
    }
}

final class BowlView: NSView {
    weak var controller: BowlController?
    private var dragStart: NSPoint?
    private var originStart: NSPoint?
    private var moved = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let c = controller else { return }
        NSGraphicsContext.current?.imageInterpolation = .none
        BowlArt.images[max(0, min(3, c.food))].draw(in: bounds)
    }

    override func mouseDown(with event: NSEvent) {
        dragStart = NSEvent.mouseLocation
        originStart = window?.frame.origin
        moved = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let s = dragStart, let o = originStart, let win = window else { return }
        let m = NSEvent.mouseLocation
        if hypot(m.x - s.x, m.y - s.y) > 3 { moved = true }
        guard moved else { return }
        win.setFrameOrigin(NSPoint(x: o.x + m.x - s.x, y: o.y + m.y - s.y))
    }

    override func mouseUp(with event: NSEvent) {
        if moved {
            if let win = window { fitOnScreen(win) }   // ekran dışına bırakılmasın
            controller?.savePosition()
        } else {
            controller?.fill()   // tıklama = mamayı doldur
        }
        dragStart = nil
    }
}
