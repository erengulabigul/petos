import AppKit

/// Karamel'in o anki hâlinin fotoğrafı: çerçeveli, altında adı ve tarihi yazan bir kart (PNG).
/// Ekran görüntüsü almaz (izin gerekmez): Karamel'i ve yanındaki eşyaları yeniden çizer.
enum Photo {
    static let size = NSSize(width: 340, height: 300)
    static let zoom: CGFloat = 2

    /// bed / bowl: Karamel yataktaysa ya da yemek yiyorsa onların ekrandaki yeri (CG) ve görüntüleri
    /// Fotoğrafa girecek Reçel: kendisi, arkasında ve önünde çizilecek eşyaları (CG yer, görüntü)
    struct CatShot {
        var cat: Cat
        var back: [(CGRect, NSImage)] = []
        var front: [(CGRect, NSImage)] = []
    }

    /// Reçel Karamel'e bu kadar yakınsa fotoğrafa girer
    static func catInFrame(_ cat: Cat, dog: Dog) -> Bool {
        abs(cat.x - dog.x) < 130 && abs(cat.y - dog.y) < 70
    }

    static func render(dog: Dog, name: String, bed: CGRect? = nil, bowl: (CGRect, NSImage)? = nil,
                       cat: CatShot? = nil, decor: DecorKind? = nil, snow: Bool = false, date: Date = Date()) -> NSImage {
        let W = size.width, H = size.height
        let img = NSImage(size: NSSize(width: W * zoom, height: H * zoom))
        img.lockFocus()
        defer { img.unlockFocus() }
        NSGraphicsContext.current?.imageInterpolation = .none
        let t = NSAffineTransform()
        t.scale(by: zoom)
        t.concat()

        // kart ve fotoğraf alanı
        NSColor(srgbRed: 0.99, green: 0.98, blue: 0.95, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: W, height: H).fill()
        let shot = NSRect(x: 14, y: 54, width: W - 28, height: H - 68)
        let sky = NSGradient(starting: snow ? NSColor(srgbRed: 0.72, green: 0.82, blue: 0.95, alpha: 1)
                                            : NSColor(srgbRed: 0.80, green: 0.90, blue: 0.99, alpha: 1),
                             ending: NSColor(srgbRed: 0.98, green: 0.94, blue: 0.86, alpha: 1))
        sky?.draw(in: shot, angle: -90)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: shot).addClip()

        // Karamel'in ayakları fotoğrafın alt üçte birinde
        let groundY = shot.minY + 40
        let feet = CGPoint(x: dog.x, y: dog.y)
        func local(_ p: CGPoint) -> NSPoint { NSPoint(x: shot.midX + (p.x - feet.x), y: groundY - (p.y - feet.y)) }
        func localRect(_ r: CGRect) -> NSRect {
            let o = local(CGPoint(x: r.minX, y: r.maxY))
            return NSRect(x: o.x, y: o.y, width: r.width, height: r.height)
        }

        // zemin
        NSColor(srgbRed: 0.83, green: 0.74, blue: 0.60, alpha: 1).setFill()
        NSRect(x: shot.minX, y: shot.minY, width: shot.width, height: groundY - shot.minY).fill()
        NSColor(srgbRed: 0.68, green: 0.57, blue: 0.43, alpha: 1).setFill()
        NSRect(x: shot.minX, y: groundY - 2, width: shot.width, height: 2).fill()
        if snow {
            // kar taneleri
            NSColor.white.setFill()
            var g = SystemRandomNumberGenerator()
            for _ in 0..<40 {
                let x = CGFloat.random(in: shot.minX...shot.maxX, using: &g)
                let y = CGFloat.random(in: groundY...shot.maxY, using: &g)
                NSRect(x: (x / 2).rounded() * 2, y: (y / 2).rounded() * 2, width: 2, height: 2).fill()
            }
        }
        if let decor {
            let img = decor.frames[0]
            img.draw(in: NSRect(x: shot.minX + 12, y: groundY - 4, width: img.size.width, height: img.size.height))
        }

        if let bed { BedArt.back.draw(in: localRect(bed)) }
        if let (r, back) = bowl { back.draw(in: localRect(r)) }

        // Reçel (balonsuz, Karamel'in arkasında)
        if let shot = cat {
            for (r, i) in shot.back { i.draw(in: localRect(r)) }
            let c = shot.cat
            let speech = c.speech
            c.speech = nil
            let v = CatView(frame: NSRect(origin: .zero, size: CatController.size))
            v.cat = c
            let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
            v.cacheDisplay(in: v.bounds, to: rep)
            c.speech = speech
            let ci = NSImage(size: v.bounds.size)
            ci.addRepresentation(rep)
            let p = local(c.center)
            ci.draw(in: NSRect(x: p.x - v.bounds.width / 2, y: p.y - v.bounds.height / 2, width: v.bounds.width, height: v.bounds.height))
            for (r, i) in shot.front { i.draw(in: localRect(r)) }
        }

        // Karamel (balonsuz)
        let speech = dog.speech
        dog.speech = nil
        let view = DogView(frame: NSRect(origin: .zero, size: NSSize(width: 280, height: 200)))
        view.dog = dog
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        dog.speech = speech
        let dogImg = NSImage(size: view.bounds.size)
        dogImg.addRepresentation(rep)
        let c = local(dog.center)
        dogImg.draw(in: NSRect(x: c.x - 140, y: c.y - 100, width: 280, height: 200))

        if let bed { BedArt.front.draw(in: localRect(bed)) }
        if let (r, _) = bowl { BowlArt.front.draw(in: localRect(r)) }
        NSGraphicsContext.restoreGraphicsState()

        NSColor(white: 0, alpha: 0.12).setStroke()
        NSBezierPath(rect: shot).stroke()

        // alt yazı
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "d MMMM yyyy"
        let title = NSAttributedString(string: cat == nil ? "\(name) 🐾" : "\(name) ve \(Cat.name) 🐾", attributes: [
            .font: NSFont.systemFont(ofSize: 17, weight: .bold),
            .foregroundColor: NSColor(srgbRed: 0.24, green: 0.13, blue: 0.06, alpha: 1),
        ])
        let sub = NSAttributedString(string: f.string(from: date), attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor(srgbRed: 0.45, green: 0.36, blue: 0.28, alpha: 1),
        ])
        title.draw(at: NSPoint(x: shot.minX + 2, y: 24))
        sub.draw(at: NSPoint(x: shot.minX + 3, y: 10))
        return img
    }

    /// Fotoğrafı ~/Pictures/petos içine kaydeder ve panoya kopyalar. Dosya yolunu döner.
    static func save(_ img: NSImage, name: String, date: Date = Date()) throws -> URL {
        let dir = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0].appendingPathComponent("petos")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let url = dir.appendingPathComponent("\(name) \(f.string(from: date)).png")
        guard let tiff = img.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: url)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([img])
        return url
    }
}
