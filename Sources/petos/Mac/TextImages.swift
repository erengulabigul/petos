import AppKit

/// Konuşma balonu, "z Z", notalar ve hazine emojisi: her yazı bir kez görüntüye çizilip saklanır,
/// sonraki karelerde hazır görüntü kullanılır. Böylece yazı dizgisi (CoreText) saniyede 60 kez değil,
/// yazı değişince bir kez çalışır. (Menü açıkken yazı dizgisinde bir kez görülen bir çökmeye karşı da önlem.)
enum TextImages {
    /// Retina ekranlarda da keskin olsun
    static let scale: CGFloat = 2
    private static let limit = 300
    private static var cache: [String: NSImage] = [:]

    static var count: Int { cache.count }

    /// Balondaki söz: ortalanmış, gerekirse alt satıra geçen kalın yazı
    static func bubble(_ s: String, maxWidth: CGFloat) -> NSImage {
        let key = "b\(Int(maxWidth))|\(s)"
        if let img = cache[key] { return img }
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.lineBreakMode = .byWordWrapping
        let str = NSAttributedString(string: s, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .bold),
            .foregroundColor: NSColor(srgbRed: 0.24, green: 0.13, blue: 0.06, alpha: 1),
            .paragraphStyle: para,
        ])
        let fit = str.boundingRect(with: NSSize(width: maxWidth, height: 400), options: [.usesLineFragmentOrigin])
        let size = NSSize(width: ceil(min(fit.width, maxWidth)), height: ceil(fit.height))
        let img = render(size) { str.draw(with: NSRect(origin: .zero, size: size), options: [.usesLineFragmentOrigin]) }
        store(key, img)
        return img
    }

    /// Beyaz, siyah kenarlı kalın yazı ("z", "Z", notalar). Boyut yarım puntoya yuvarlanır.
    static func outlined(_ s: String, size: CGFloat) -> NSImage {
        let pt = (size * 2).rounded() / 2
        let key = "o\(pt)|\(s)"
        if let img = cache[key] { return img }
        let str = NSAttributedString(string: s, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: pt, weight: .heavy),
            .foregroundColor: NSColor.white,
            .strokeColor: NSColor.black,
            .strokeWidth: -4.0,
        ])
        let img = plain(str, key: key)
        return img
    }

    /// Emoji (hazine)
    static func emoji(_ s: String, size: CGFloat) -> NSImage {
        let key = "e\(size)|\(s)"
        if let img = cache[key] { return img }
        return plain(NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size)]), key: key)
    }

    private static func plain(_ str: NSAttributedString, key: String) -> NSImage {
        let sz = str.size()
        let size = NSSize(width: ceil(sz.width), height: ceil(sz.height))
        let img = render(size) { str.draw(at: .zero) }
        store(key, img)
        return img
    }

    private static func store(_ key: String, _ img: NSImage) {
        if cache.count >= limit { cache.removeAll() }
        cache[key] = img
    }

    /// Bitmap'e bir kez çiz
    private static func render(_ size: NSSize, _ draw: () -> Void) -> NSImage {
        let img = NSImage(size: size)
        guard size.width > 0, size.height > 0,
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                         pixelsWide: Int(ceil(size.width * scale)), pixelsHigh: Int(ceil(size.height * scale)),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return img }
        rep.size = size   // bağlamdan önce: çizim punto ölçüsünde, 2 kat çözünürlükte olur
        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return img }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        draw()
        ctx.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        img.addRepresentation(rep)
        return img
    }
}
