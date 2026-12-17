import AppKit

// Lazer noktası: imlecin ucunda kırmızı bir nokta. Karamel kovalar, üstüne atlar, ama hiç yakalayamaz:
// atladığı anda nokta kaçar.

/// İmlecin ucundaki kırmızı nokta (her şeyin önünde, tıklamaları geçirir)
final class LaserController {
    let panel: NSPanel
    private let size = NSSize(width: 22, height: 22)
    private(set) var shown = false

    init() {
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.contentView = LaserView(frame: NSRect(origin: .zero, size: size))
    }

    /// p: noktanın yeri (Cocoa ekran koordinatı)
    func show(at p: NSPoint) {
        let o = NSPoint(x: (p.x - size.width / 2).rounded(), y: (p.y - size.height / 2).rounded())
        if panel.frame.origin != o { panel.setFrameOrigin(o) }
        if !shown { shown = true; panel.orderFrontRegardless() }
    }

    func hide() {
        guard shown else { return }
        shown = false
        panel.orderOut(nil)
    }
}

final class LaserView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let c = NSPoint(x: bounds.midX, y: bounds.midY)
        for (r, a) in [(10.0, 0.12), (7.0, 0.25), (5.0, 0.5)] as [(CGFloat, CGFloat)] {
            NSColor(srgbRed: 1, green: 0.1, blue: 0.1, alpha: a).setFill()
            NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)).fill()
        }
        NSColor(srgbRed: 1, green: 0.15, blue: 0.12, alpha: 1).setFill()
        NSRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6).fill()
        NSColor(srgbRed: 1, green: 0.75, blue: 0.7, alpha: 1).setFill()
        NSRect(x: c.x - 1, y: c.y - 1, width: 2, height: 2).fill()
    }
}
