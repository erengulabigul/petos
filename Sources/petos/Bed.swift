import AppKit

/// Karamel'in yatağı: pixel-art oval sepet + minder.
/// İki katman: arka (arka kenar + minder) ve ön (ön duvar). Karamel yataktayken ön duvar onun önüne çizilir,
/// böylece gerçekten yatağın içinde yatıyormuş gibi görünür.
enum BedArt {
    static let gridW = 74, gridH = 28
    static let scale: CGFloat = 2
    static var size: NSSize { NSSize(width: CGFloat(gridW) * scale, height: CGFloat(gridH) * scale) }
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
    private static let rim: [UInt32] = [0x243E7E, 0x3456A8, 0x4A78D6, 0x6A97EC, 0x8FB4F5]   // koyu → parlak
    private static let cushion: [UInt32] = [0xC9AF88, 0xDCC6A2, 0xF3E4C8, 0xFFF4DE]

    // ön duvardaki küçük pati izi
    private static let paw = [" X X ", "X X X", " XXX ", " XXX "]

    static let back: NSImage = render(front: false)
    static let front: NSImage = render(front: true)

    private static func render(front wantFront: Bool) -> NSImage {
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
            // ön duvarın ortasına pati izi
            for (j, row) in paw.enumerated() {
                for (i, ch) in row.enumerated() where ch == "X" {
                    let x = Int(cx) - 2 + i, y = 21 + j
                    if px[y * w + x] != nil { px[y * w + x] = cushion[3] }
                }
            }
        }

        var data = [UInt8](repeating: 0, count: w * h * 4)
        for i in 0..<(w * h) {
            guard let v = px[i] else { continue }
            data[i * 4] = UInt8(v >> 16 & 0xFF); data[i * 4 + 1] = UInt8(v >> 8 & 0xFF)
            data[i * 4 + 2] = UInt8(v & 0xFF); data[i * 4 + 3] = 255
        }
        let provider = CGDataProvider(data: Data(data) as CFData)!
        let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                         space: CGColorSpace(name: CGColorSpace.sRGB)!,
                         bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                         provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        return NSImage(cgImage: cg, size: size)
    }
}

/// Yatağın penceresi: sürüklenebilir, yeri hatırlanır.
final class BedController {
    let panel: NSPanel
    private let view: BedView
    /// Karamel yatakta mı (öyleyse ön duvarı DogView çizer)
    var occupied = false { didSet { view.needsDisplay = true } }

    /// Kullanıcı menüden gösterdi mi
    var visible: Bool {
        didSet {
            UserDefaults.standard.set(visible, forKey: "bedVisible")
            updateShown()
        }
    }
    /// Karamel gizliyken geçici olarak saklanır
    var suppressed = false { didSet { updateShown() } }

    private func updateShown() {
        visible && !suppressed ? panel.orderFrontRegardless() : panel.orderOut(nil)
    }

    /// Ekrandaki yeri (CG koordinatları: sol-üst köken)
    func rectCG(primaryHeight: CGFloat) -> CGRect {
        let f = panel.frame
        return CGRect(x: f.minX, y: primaryHeight - f.maxY, width: f.width, height: f.height)
    }

    init(world: World) {
        let size = BedArt.size
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        view = BedView(frame: NSRect(origin: .zero, size: size))
        panel.contentView = view

        // kayıtlı yer, yoksa sağ alt köşe (Dock'un üstü)
        let d = UserDefaults.standard
        if let x = d.object(forKey: "bedX") as? Double, let y = d.object(forKey: "bedY") as? Double {
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        } else if let main = NSScreen.screens.first {
            panel.setFrameOrigin(NSPoint(x: main.visibleFrame.maxX - size.width - 90, y: main.visibleFrame.minY))
        }
        fitOnScreen(panel)
        visible = d.object(forKey: "bedVisible") as? Bool ?? true
        view.controller = self
        if visible { panel.orderFrontRegardless() }
    }

    /// Varsayılan yere (sağ alt köşe, Dock'un üstü)
    func resetPosition() {
        guard let main = NSScreen.screens.first else { return }
        panel.setFrameOrigin(NSPoint(x: main.visibleFrame.maxX - panel.frame.width - 90, y: main.visibleFrame.minY))
        savePosition()
    }

    func savePosition() {
        UserDefaults.standard.set(Double(panel.frame.minX), forKey: "bedX")
        UserDefaults.standard.set(Double(panel.frame.minY), forKey: "bedY")
    }
}

final class BedView: NSView {
    weak var controller: BedController?
    private var dragStart: NSPoint?
    private var originStart: NSPoint?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.current?.imageInterpolation = .none
        BedArt.back.draw(in: bounds)
        if controller?.occupied != true { BedArt.front.draw(in: bounds) }
    }

    // sürükleyerek taşı
    override func mouseDown(with event: NSEvent) {
        dragStart = NSEvent.mouseLocation
        originStart = window?.frame.origin
    }

    override func mouseDragged(with event: NSEvent) {
        guard let s = dragStart, let o = originStart, let win = window else { return }
        let m = NSEvent.mouseLocation
        win.setFrameOrigin(NSPoint(x: o.x + m.x - s.x, y: o.y + m.y - s.y))
    }

    override func mouseUp(with event: NSEvent) {
        if let win = window { fitOnScreen(win) }   // ekran dışına bırakılmasın
        controller?.savePosition()
        dragStart = nil
    }
}

/// Paneli görünür bir ekranın içine al (ekran dışında kaldıysa)
func fitOnScreen(_ panel: NSWindow) {
    let f = panel.frame
    if NSScreen.screens.contains(where: { $0.visibleFrame.insetBy(dx: -4, dy: -4).contains(f) }) { return }
    let s = NSScreen.screens.first(where: { $0.frame.intersects(f) }) ?? NSScreen.screens.first
    guard let v = s?.visibleFrame else { return }
    panel.setFrameOrigin(NSPoint(x: min(max(f.minX, v.minX), v.maxX - f.width),
                                 y: min(max(f.minY, v.minY), v.maxY - f.height)))
}
