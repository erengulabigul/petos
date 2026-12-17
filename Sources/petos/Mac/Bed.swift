import AppKit

/// Yatağın penceresi: sürüklenebilir, yeri hatırlanır.
final class BedController {
    let panel: NSPanel
    private let view: BedView
    /// Karamel yatakta mı (öyleyse ön duvarı DogView çizer)
    var occupied = false { didSet { view.needsDisplay = true } }
    /// Görünüm değişti: yeniden çiz
    func restyle() { view.needsDisplay = true }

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
