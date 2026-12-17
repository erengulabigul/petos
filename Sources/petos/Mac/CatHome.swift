import AppKit

// Reçel'in eşyaları: yuvarlak, kenarı kabarık bir kedi minderi ve balık resimli küçük mama kabı.
// Karamel'inkiler gibi sürüklenir, yerleri hatırlanır. Kaba tıklamak onu doldurur.

/// Reçel'in minderi ya da kabı için pencere: sürüklenebilir, yeri ve görünürlüğü hatırlanır
final class CatThingController {
    enum Kind: String { case bed = "catBed", bowl = "catBowl" }
    let kind: Kind
    let panel: NSPanel
    private let view: CatThingView

    /// 0 boş … 3 dolu (yalnızca kap)
    var food: Int {
        didSet { UserDefaults.standard.set(food, forKey: "catBowlFood"); view.needsDisplay = true }
    }
    /// Reçel minderin içinde (ön kenarı CatView çizer)
    var occupied = false { didSet { if occupied != oldValue { view.needsDisplay = true } } }
    var onFill: (() -> Void)?

    var visible: Bool {
        didSet {
            UserDefaults.standard.set(visible, forKey: "\(kind.rawValue)Visible")
            updateShown()
        }
    }
    /// Reçel gizliyken eşyaları da saklanır
    var suppressed = false { didSet { updateShown() } }
    var shown: Bool { visible && !suppressed }

    private func updateShown() { shown ? panel.orderFrontRegardless() : panel.orderOut(nil) }

    var size: NSSize { kind == .bed ? CatBedArt.size : CatBowlArt.size }

    init(kind: Kind, defaultOrigin: () -> NSPoint) {
        self.kind = kind
        let size = kind == .bed ? CatBedArt.size : CatBowlArt.size
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        view = CatThingView(frame: NSRect(origin: .zero, size: size))
        panel.contentView = view

        let d = UserDefaults.standard
        food = d.object(forKey: "catBowlFood") as? Int ?? 3
        if let x = d.object(forKey: "\(kind.rawValue)X") as? Double, let y = d.object(forKey: "\(kind.rawValue)Y") as? Double {
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        } else {
            panel.setFrameOrigin(defaultOrigin())
        }
        fitOnScreen(panel)
        visible = d.object(forKey: "\(kind.rawValue)Visible") as? Bool ?? true
        view.controller = self
    }

    /// Varsayılan yerler: minder ana ekranın sol alt köşesinde, kap onun sağında
    static func defaultBedOrigin() -> NSPoint {
        guard let v = NSScreen.screens.first?.visibleFrame else { return .zero }
        return NSPoint(x: v.minX + 70, y: v.minY)
    }

    static func origin(nextTo bed: NSRect, width w: CGFloat) -> NSPoint {
        NSPoint(x: bed.maxX + 28, y: bed.minY)
    }

    func move(to p: NSPoint) {
        panel.setFrameOrigin(p)
        savePosition()
    }

    func savePosition() {
        UserDefaults.standard.set(Double(panel.frame.minX), forKey: "\(kind.rawValue)X")
        UserDefaults.standard.set(Double(panel.frame.minY), forKey: "\(kind.rawValue)Y")
    }

    func rectCG(primaryHeight: CGFloat) -> CGRect {
        let f = panel.frame
        return CGRect(x: f.minX, y: primaryHeight - f.maxY, width: f.width, height: f.height)
    }

    /// Kabı doldur (doluysa da Reçel'e haber verir)
    func fill() {
        if food < 3 { food = 3 }
        onFill?()
    }

    fileprivate func draw(in bounds: NSRect) {
        switch kind {
        case .bed:
            CatBedArt.back.draw(in: bounds)
            if !occupied { CatBedArt.front.draw(in: bounds) }
        case .bowl:
            CatBowlArt.image(food).draw(in: bounds)
        }
    }
}

final class CatThingView: NSView {
    weak var controller: CatThingController?
    private var dragStart: NSPoint?
    private var originStart: NSPoint?
    private var moved = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.current?.imageInterpolation = .none
        controller?.draw(in: bounds)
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
            if let win = window { fitOnScreen(win) }
            controller?.savePosition()
        } else if controller?.kind == .bowl {
            controller?.fill()   // tıklama = mamayı doldur
        }
        dragStart = nil
    }
}
