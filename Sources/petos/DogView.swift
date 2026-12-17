import AppKit

final class DogView: NSView {
    weak var dog: Dog?
    /// Karamel'in önüne çizilecekler: yatağın ön duvarı, mama kabının önü (görüntü, bu görünümdeki yeri)
    var overlay: (() -> [(NSImage, NSRect)])?
    /// CG ekran koordinatına çevirmek için (y aşağı)
    var toCG: (NSPoint) -> CGPoint = { CGPoint(x: $0.x, y: $0.y) }

    private var downPoint: NSPoint?
    private var dragging = false
    private var lastDrag: (p: CGPoint, t: TimeInterval)?
    private var dragVel = CGVector.zero

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let dog else { return }
        NSGraphicsContext.current?.imageInterpolation = .none
        let img = Sprites.image(dog.frame, carry: dog.carrying)
        let c = NSPoint(x: bounds.midX, y: bounds.midY)

        NSGraphicsContext.saveGraphicsState()
        let t = NSAffineTransform()
        t.translateX(by: c.x, yBy: c.y)
        let rot = dog.bodyRotation
        if rot != 0 {
            // gövdenin ortası etrafında yuvarlan
            let pivot: CGFloat = -20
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
        img.draw(in: NSRect(x: -img.size.width / 2, y: -img.size.height / 2,
                            width: img.size.width, height: img.size.height))
        NSGraphicsContext.restoreGraphicsState()

        for (img, r) in overlay?() ?? [] { img.draw(in: r) }

        // okşanınca kalpler
        for h in dog.hearts {
            let a = CGFloat(1 - max(0, h.age - 0.8) / 0.6)
            drawHeart(at: NSPoint(x: c.x + h.dx, y: c.y + 10 + CGFloat(h.age) * 34), alpha: a)
        }

        let top = c.y + dog.bodyH / 2
        if let text = dog.speech {
            drawBubble(text, bottom: top + 4, centerX: c.x)
        } else if dog.state == .sleeping || (dog.state == .inBed && dog.bedMode == .sleep) {
            let phase = CGFloat(dog.anim.truncatingRemainder(dividingBy: 2) / 2)
            drawText("z", at: NSPoint(x: c.x + 14 + phase * 6, y: top - 6 + phase * 10), size: 11)
            drawText("Z", at: NSPoint(x: c.x + 26 + phase * 8, y: top + 6 + phase * 12), size: 15)
        }
    }

    private func drawBubble(_ s: String, bottom: CGFloat, centerX: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .bold),
            .foregroundColor: NSColor(srgbRed: 0.24, green: 0.13, blue: 0.06, alpha: 1),
        ]
        let str = NSAttributedString(string: s, attributes: attrs)
        let sz = str.size()
        var box = NSRect(x: centerX - sz.width / 2 - 7, y: bottom + 5, width: sz.width + 14, height: sz.height + 8)
        box.origin.x = min(max(box.minX, 2), bounds.width - box.width - 2)   // panelden taşmasın
        box = box.integral
        let path = NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6)
        // kuyruk (köpeğe doğru küçük üçgen)
        let tx = min(max(centerX, box.minX + 10), box.maxX - 10)
        path.move(to: NSPoint(x: tx - 5, y: box.minY + 1))
        path.line(to: NSPoint(x: tx, y: box.minY - 5))
        path.line(to: NSPoint(x: tx + 5, y: box.minY + 1))
        NSColor.white.setFill()
        path.fill()
        NSColor(srgbRed: 0.24, green: 0.13, blue: 0.06, alpha: 1).setStroke()
        path.lineWidth = 2
        path.stroke()
        NSColor.white.setFill()
        NSRect(x: tx - 4, y: box.minY - 0.5, width: 8, height: 2.5).fill()
        str.draw(at: NSPoint(x: box.minX + 7, y: box.minY + 4))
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

    // MARK: - Fare: tıkla = havla, sürükle = kucakla ve fırlat

    override func mouseDown(with event: NSEvent) {
        downPoint = NSEvent.mouseLocation
        dragging = false
        dragVel = .zero
        lastDrag = nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dog, let start = downPoint else { return }
        let m = NSEvent.mouseLocation
        if !dragging, hypot(m.x - start.x, m.y - start.y) > 4 {
            dragging = true
            dog.grab()
        }
        guard dragging else { return }
        let p = toCG(m)
        let now = event.timestamp
        if let last = lastDrag, now > last.t {
            let dt = now - last.t
            let v = CGVector(dx: (p.x - last.p.x) / dt, dy: (p.y - last.p.y) / dt)
            dragVel = CGVector(dx: dragVel.dx * 0.5 + v.dx * 0.5, dy: dragVel.dy * 0.5 + v.dy * 0.5)
        }
        lastDrag = (p, now)
        dog.hold(at: p)
    }

    override func mouseUp(with event: NSEvent) {
        guard let dog else { return }
        if dragging { dog.release(velocity: dragVel) } else { dog.poke() }
        dragging = false
        downPoint = nil
    }
}
