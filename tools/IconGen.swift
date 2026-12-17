import AppKit

/// Sprites.swift'teki köpekten uygulama ikonu (.iconset) üretir.
/// Kullanım: icongen <çıktı.iconset>
@main
struct IconGen {
    static func main() throws {
        let out = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for base in [16, 32, 128, 256, 512] {
            for mult in [1, 2] {
                let px = base * mult
                let name = mult == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
                try render(px).write(to: out.appendingPathComponent(name))
            }
        }
    }

    static func render(_ px: Int) -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        ctx.imageInterpolation = .none
        ctx.shouldAntialias = false

        let s = CGFloat(px)
        let inset = s * 0.1
        let tile = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
        let shape = NSBezierPath(roundedRect: tile, xRadius: tile.width * 0.22, yRadius: tile.width * 0.22)

        shape.addClip()
        NSGradient(starting: NSColor(srgbRed: 0.62, green: 0.82, blue: 0.98, alpha: 1),
                   ending: NSColor(srgbRed: 0.86, green: 0.94, blue: 1.0, alpha: 1))!
            .draw(in: tile, angle: 90)
        let grassH = tile.height * 0.24
        NSColor(srgbRed: 0.45, green: 0.74, blue: 0.36, alpha: 1).setFill()
        NSRect(x: tile.minX, y: tile.minY, width: tile.width, height: grassH).fill()

        let img = Sprites.image(.stand(0))
        let w = tile.width * 0.78
        let h = w * img.size.height / img.size.width
        img.draw(in: NSRect(x: tile.midX - w / 2, y: tile.minY + grassH - h * 0.06, width: w, height: h))

        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }
}
