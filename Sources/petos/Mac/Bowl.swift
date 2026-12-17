import AppKit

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
    /// Görünüm değişti: yeniden çiz
    func restyle() { view.needsDisplay = true }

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
        BowlArt.image(c.food).draw(in: bounds)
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
