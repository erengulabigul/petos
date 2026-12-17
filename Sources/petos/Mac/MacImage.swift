import AppKit

/// Çekirdeğin çizdiği resimler Mac'te NSImage olur
typealias PetImage = NSImage

/// Piksel dizisinden keskin bir görüntü (0xRRGGBB, 0 = saydam)
func makeImage(_ px: [UInt32], w: Int, h: Int, scale: CGFloat) -> NSImage {
    var data = [UInt8](repeating: 0, count: w * h * 4)
    for i in 0..<(w * h) where px[i] != 0 {
        data[i * 4] = UInt8((px[i] >> 16) & 0xFF)
        data[i * 4 + 1] = UInt8((px[i] >> 8) & 0xFF)
        data[i * 4 + 2] = UInt8(px[i] & 0xFF)
        data[i * 4 + 3] = 255
    }
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    return NSImage(cgImage: ctx.makeImage()!, size: NSSize(width: CGFloat(w) * scale, height: CGFloat(h) * scale))
}
