import XCTest
import AppKit
@testable import petos

/// Çizimlerin önizlemesi: PETOS_PREVIEW_DIR verilirse sahneleri PNG olarak oraya yazar.
/// Örnek: PETOS_PREVIEW_DIR=/tmp/petos-preview swift test --filter PreviewTests
final class PreviewTests: XCTestCase {
    struct Scene {
        let title: String
        var hour = 12
        let setup: (Dog) -> Void
    }

    func testRenderScenes() throws {
        guard let dir = ProcessInfo.processInfo.environment["PETOS_PREVIEW_DIR"] else {
            throw XCTSkip("önizleme istenmedi")
        }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let world = World()
        world.load(screens: [WorldTests.screen], windows: [], primaryHeight: 900)

        func carry(_ k: ToyKind) -> (Dog) -> Void {
            { d in d.toy(k)?.exists = true; d.toy(k)?.carried = true }
        }
        let scenes: [Scene] = [
            Scene(title: "Tilkiyi taşıyor") { d in carry(.fox)(d); d.state = .idle },
            Scene(title: "Tilkiyle yürüyor") { d in carry(.fox)(d); d.state = .walking; d.walkPhase = 0.3 },
            Scene(title: "Halatı taşıyor") { d in carry(.rope)(d); d.state = .idle },
            Scene(title: "Kemik kemiriyor") { d in carry(.bone)(d); d.state = .chewing },
            Scene(title: "Tilkiye sarılmış") { d in carry(.fox)(d); d.cuddling = true; d.state = .lying },
            Scene(title: "Tilkiyle uyuyor", hour: 23) { d in carry(.fox)(d); d.cuddling = true; d.state = .lying },
            Scene(title: "Kazıyor") { d in d.state = .digging; d.anim = 0.2 },
            Scene(title: "Ödül yiyor") { d in d.state = .snacking },
            Scene(title: "Halat çekiştirme") { d in
                carry(.rope)(d); d.state = .tugging; d.tugCursor = CGPoint(x: d.x + 105, y: d.y - 40)
            },
            Scene(title: "Tilki çekiştirme") { d in
                carry(.fox)(d); d.state = .tugging; d.tugCursor = CGPoint(x: d.x + 100, y: d.y - 30)
            },
            Scene(title: "Yatıyor (komut)") { d in d.state = .lying },
            Scene(title: "Halatı sallıyor") { d in carry(.rope)(d); d.state = .tugging; d.tugSolo = true },
            Scene(title: "Uzun balon") { d in d.say("Neler yapabildiğim 🐶 menüsünde, ✨ bölümünde!") },
            Scene(title: "Kısa balon") { d in d.say("Hav!") },
        ]

        let cell = NSSize(width: 280, height: 200)
        let zoom: CGFloat = 2
        let cols = 4
        let rows = (scenes.count + cols - 1) / cols + 1
        let out = NSImage(size: NSSize(width: cell.width * CGFloat(cols) * zoom, height: cell.height * CGFloat(rows) * zoom))
        out.lockFocus()
        NSColor(srgbRed: 0.93, green: 0.95, blue: 0.97, alpha: 1).setFill()
        NSRect(origin: .zero, size: out.size).fill()
        NSGraphicsContext.current?.imageInterpolation = .none

        for (i, sc) in scenes.enumerated() {
            Dog.hourOverride = sc.hour
            let dog = Dog(world: world)
            dog.toys = ToyKind.allCases.map { Toy($0, world: world) }
            dog.x = 400; dog.y = 860
            dog.anim = 0
            dog.platformID = world.area(at: 400).groundID
            sc.setup(dog)
            let view = DogView(frame: NSRect(origin: .zero, size: cell))
            view.dog = dog
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            let img = NSImage(size: cell)
            img.addRepresentation(rep)
            let col = i % cols, row = i / cols
            let origin = NSPoint(x: CGFloat(col) * cell.width * zoom, y: out.size.height - CGFloat(row + 1) * cell.height * zoom)
            // zemin çizgisi
            NSColor(white: 0.75, alpha: 1).setFill()
            let groundY = origin.y + (cell.height / 2 - (dog.y - dog.center.y)) * zoom
            NSRect(x: origin.x + 10, y: groundY - 2, width: cell.width * zoom - 20, height: 2).fill()
            img.draw(in: NSRect(origin: origin, size: NSSize(width: cell.width * zoom, height: cell.height * zoom)))
            label(sc.title, at: NSPoint(x: origin.x + 10, y: origin.y + cell.height * zoom - 26))
        }

        // oyuncaklar tek tek
        let y0 = out.size.height - CGFloat(rows) * cell.height * zoom
        var x = CGFloat(30)
        for k in ToyKind.allCases {
            let img = ToyArt.image(k)
            let s = 3 * zoom / 2
            img.draw(in: NSRect(x: x, y: y0 + 90, width: img.size.width * s, height: img.size.height * s))
            label(k.name, at: NSPoint(x: x, y: y0 + 40))
            x += img.size.width * s + 50
        }
        let m = ToyArt.mound
        m.draw(in: NSRect(x: x, y: y0 + 90, width: m.size.width * 3, height: m.size.height * 3))
        label("Gömülü kemik", at: NSPoint(x: x, y: y0 + 40))
        out.unlockFocus()

        let tiff = out.tiffRepresentation!
        let png = NSBitmapImageRep(data: tiff)!.representation(using: .png, properties: [:])!
        try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("scenes.png"))
        Dog.hourOverride = 12
    }

    /// Bütün kareler Noel şapkasıyla (şapka kesiliyor mu, kafaya oturuyor mu)
    func testRenderHats() throws {
        guard let dir = ProcessInfo.processInfo.environment["PETOS_PREVIEW_DIR"] else {
            throw XCTSkip("önizleme istenmedi")
        }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let frames: [Frame] = [.stand(0), .walk(2), .run(3), .sit(0), .sleep(0), .lie(0), .lieHappy(0), .happy(1),
                               .eat(0), .scratch(0), .stretch, .yawn, .alert, .tug(0), .chew(0), .dig(0),
                               .jump, .fall, .held, .blink]
        let z: CGFloat = 3
        let cw = Sprites.imageSize.width * z + 20, ch = (Sprites.imageSize.height + CGFloat(Sprites.hatRows) * Sprites.scale) * z + 20
        let cols = 5
        let rows = (frames.count + cols - 1) / cols
        let out = NSImage(size: NSSize(width: cw * CGFloat(cols), height: ch * CGFloat(rows)))
        out.lockFocus()
        NSColor(srgbRed: 0.93, green: 0.95, blue: 0.97, alpha: 1).setFill()
        NSRect(origin: .zero, size: out.size).fill()
        NSGraphicsContext.current?.imageInterpolation = .none
        for (i, f) in frames.enumerated() {
            let img = Sprites.image(f, look: Look(hat: .santa))
            let o = NSPoint(x: CGFloat(i % cols) * cw + 10, y: out.size.height - CGFloat(i / cols + 1) * ch + 10)
            NSColor(white: 0.85, alpha: 1).setFill()
            NSRect(x: o.x, y: o.y, width: img.size.width * z, height: img.size.height * z).frame()
            img.draw(in: NSRect(x: o.x, y: o.y, width: img.size.width * z, height: img.size.height * z))
        }
        out.unlockFocus()
        let png = NSBitmapImageRep(data: out.tiffRepresentation!)!.representation(using: .png, properties: [:])!
        try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("hats.png"))
    }

    /// Dolap ve mevsim şapkaları: her satır bir görünüm, her sütun bir kare
    func testRenderWardrobe() throws {
        guard let dir = ProcessInfo.processInfo.environment["PETOS_PREVIEW_DIR"] else {
            throw XCTSkip("önizleme istenmedi")
        }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let looks: [Look] = [
            Look(neck: .collar, color: .red), Look(neck: .bandana, color: .blue), Look(neck: .bowtie, color: .purple),
            Look(eyes: .round), Look(eyes: .sun), Look(hat: .witch), Look(hat: .party), Look(hat: .flower),
            Look(hat: .party, neck: .bandana, color: .green, eyes: .sun),
        ]
        let frames: [Frame] = [.stand(0), .walk(2), .run(3), .sit(0), .happy(1), .sleep(0), .lie(0), .eat(0), .jump, .stretch]
        let z: CGFloat = 2
        let cw = Sprites.imageSize.width * z + 10, ch = (Sprites.imageSize.height + CGFloat(Sprites.hatRows) * Sprites.scale) * z + 10
        let out = NSImage(size: NSSize(width: cw * CGFloat(frames.count), height: ch * CGFloat(looks.count)))
        out.lockFocus()
        NSColor(srgbRed: 0.93, green: 0.95, blue: 0.97, alpha: 1).setFill()
        NSRect(origin: .zero, size: out.size).fill()
        NSGraphicsContext.current?.imageInterpolation = .none
        for (j, look) in looks.enumerated() {
            for (i, f) in frames.enumerated() {
                let img = Sprites.image(f, look: look)
                let o = NSPoint(x: CGFloat(i) * cw + 5, y: out.size.height - CGFloat(j + 1) * ch + 5)
                let r = Sprites.rect(for: img, centeredAt: NSPoint(x: o.x + cw / 2 - 5, y: o.y + Sprites.imageSize.height * z / 2))
                img.draw(in: NSRect(x: o.x + (r.minX - o.x), y: r.minY, width: img.size.width * z, height: img.size.height * z))
            }
        }
        out.unlockFocus()
        let png = NSBitmapImageRep(data: out.tiffRepresentation!)!.representation(using: .png, properties: [:])!
        try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("wardrobe.png"))
    }

    /// Tasma ve bandana yakından: her kare büyük
    func testRenderNeckCloseup() throws {
        try renderCloseup([Look(), Look(neck: .collar, color: .red), Look(neck: .bandana, color: .blue)], "neck.png")
    }

    /// Kıyafetler yakından
    func testRenderClothes() throws {
        try renderCloseup([Look(cloth: .sweater, clothColor: .red), Look(cloth: .tshirt, clothColor: .blue),
                           Look(cloth: .raincoat, clothColor: .blue), Look(cloth: .cape, clothColor: .red),
                           Look(hat: .santa, neck: .collar, color: .green, cloth: .sweater, clothColor: .green)], "clothes.png")
    }

    private func renderCloseup(_ looks: [Look], _ name: String) throws {
        guard let dir = ProcessInfo.processInfo.environment["PETOS_PREVIEW_DIR"] else {
            throw XCTSkip("önizleme istenmedi")
        }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let frames: [Frame] = [.stand(0), .walk(3), .run(2), .sit(0), .sleep(0), .lie(0), .eat(0), .tug(0)]
        let z: CGFloat = 4
        let cw = Sprites.imageSize.width * z + 12
        let ch = (Sprites.imageSize.height + CGFloat(Sprites.hatRows) * Sprites.scale) * z + 12
        let out = NSImage(size: NSSize(width: cw * CGFloat(frames.count), height: ch * CGFloat(looks.count)))
        out.lockFocus()
        NSColor(srgbRed: 0.93, green: 0.95, blue: 0.97, alpha: 1).setFill()
        NSRect(origin: .zero, size: out.size).fill()
        NSGraphicsContext.current?.imageInterpolation = .none
        for (j, look) in looks.enumerated() {
            for (i, f) in frames.enumerated() {
                let img = Sprites.image(f, look: look)
                img.draw(in: NSRect(x: CGFloat(i) * cw + 6, y: out.size.height - CGFloat(j + 1) * ch + 6,
                                    width: img.size.width * z, height: img.size.height * z))
            }
        }
        out.unlockFocus()
        let png = NSBitmapImageRep(data: out.tiffRepresentation!)!.representation(using: .png, properties: [:])!
        try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
    }

    /// Yatak yanı süsleri (iki kare) ve doğum günü fotoğrafı
    func testRenderDecor() throws {
        guard let dir = ProcessInfo.processInfo.environment["PETOS_PREVIEW_DIR"] else {
            throw XCTSkip("önizleme istenmedi")
        }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let kinds: [DecorKind] = [.tree, .pumpkin, .flowers, .cake]
        let z: CGFloat = 4
        let out = NSImage(size: NSSize(width: 8 * 130 * z / 2, height: 100 * z / 2 + 20))
        out.lockFocus()
        NSColor(srgbRed: 0.93, green: 0.95, blue: 0.97, alpha: 1).setFill()
        NSRect(origin: .zero, size: out.size).fill()
        NSGraphicsContext.current?.imageInterpolation = .none
        var x: CGFloat = 10
        for k in kinds {
            for f in k.frames {
                f.draw(in: NSRect(x: x, y: 10, width: f.size.width * z / 2, height: f.size.height * z / 2))
                x += f.size.width * z / 2 + 16
            }
            x += 30
        }
        out.unlockFocus()
        func png(_ img: NSImage, _ name: String) throws {
            let data = NSBitmapImageRep(data: img.tiffRepresentation!)!.representation(using: .png, properties: [:])!
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
        }
        try png(out, "decor.png")

        let world = World()
        world.load(screens: [WorldTests.screen], windows: [], primaryHeight: 900)
        let d = Dog(world: world)
        d.look = Look(hat: .party, neck: .bowtie, color: .blue)
        d.x = 400; d.y = 860
        d.state = .sitting
        try png(Photo.render(dog: d, name: "Karamel", decor: .cake), "photo-birthday.png")
        d.look = Look(hat: .witch, neck: .bandana, color: .purple)
        d.state = .idle
        try png(Photo.render(dog: d, name: "Karamel", decor: .pumpkin), "photo-halloween.png")
    }

    /// Fotoğraf kartı, çam ağacı, dans kareleri ve menü rehberinin bir benzeri
    func testRenderFun() throws {
        guard let dir = ProcessInfo.processInfo.environment["PETOS_PREVIEW_DIR"] else {
            throw XCTSkip("önizleme istenmedi")
        }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let world = World()
        world.load(screens: [WorldTests.screen], windows: [], primaryHeight: 900)
        func png(_ img: NSImage, _ name: String) throws {
            let data = NSBitmapImageRep(data: img.tiffRepresentation!)!.representation(using: .png, properties: [:])!
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
        }

        // fotoğraf: yılbaşında yatakta tilkisiyle
        let d = Dog(world: world)
        d.toys = ToyKind.allCases.map { Toy($0, world: world) }
        d.look.hat = .santa; d.season = .winter
        let bed = CGRect(x: 400, y: 804, width: BedArt.size.width, height: BedArt.size.height)
        d.bedRect = { bed }
        d.toy(.fox)?.exists = true; d.toy(.fox)?.carried = true
        d.enterBed(auto: false)
        d.bedMode = .lie
        d.x = bed.midX + 4; d.y = bed.minY + BedArt.surfaceY
        try png(Photo.render(dog: d, name: "Karamel", bed: bed, decor: .tree, snow: true), "photo.png")

        // dans kareleri + ağaç
        let cell = NSSize(width: 200, height: 150), z: CGFloat = 2
        let out = NSImage(size: NSSize(width: cell.width * 5 * z, height: cell.height * z))
        out.lockFocus()
        NSColor(srgbRed: 0.93, green: 0.95, blue: 0.97, alpha: 1).setFill()
        NSRect(origin: .zero, size: out.size).fill()
        NSGraphicsContext.current?.imageInterpolation = .none
        for (i, t) in [0.3, 1.25, 2.0, 3.1].enumerated() {
            let dog = Dog(world: world)
            dog.look.hat = .santa; dog.season = .winter
            dog.x = 400; dog.y = 860
            dog.platformID = world.area(at: 400).groundID
            dog.startDance(demo: true)
            dog.danceTime = t; dog.anim = t
            dog.updateDance(0)
            dog.speech = nil
            let v = DogView(frame: NSRect(origin: .zero, size: cell))
            v.dog = dog
            let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
            v.cacheDisplay(in: v.bounds, to: rep)
            let img = NSImage(size: cell); img.addRepresentation(rep)
            let o = NSPoint(x: CGFloat(i) * cell.width * z, y: 0)
            // kayan panelin zemine göre yeri: dog.center yükseklikle değişir
            let dy = (dog.y - dog.bodyH / 2) - dog.center.y
            img.draw(in: NSRect(x: o.x, y: o.y + dy * z, width: cell.width * z, height: cell.height * z))
            NSColor(white: 0.75, alpha: 1).setFill()
            NSRect(x: o.x + 10, y: (cell.height / 2 - dog.bodyH / 2) * z - 2, width: cell.width * z - 20, height: 2).fill()
        }
        let ts = TreeArt.size
        for (i, f) in TreeArt.frames.enumerated() {
            f.draw(in: NSRect(x: cell.width * 4 * z + 20 + CGFloat(i) * (ts.width * 2 + 20), y: 40, width: ts.width * 2, height: ts.height * 2))
        }
        out.unlockFocus()
        try png(out, "dance.png")

        // menü rehberinin benzeri
        let items: [FeatureGuide.Feature] = [
            .init(emoji: "🎾", title: "Top", text: "Atınca koşup getirir, havada yakalar. Kısayol: ⌃⌥T", action: {}),
            .init(emoji: "🦊", title: "Tilki", text: "Ağzında taşır, ona sarılıp yatar,\ngece tilkisini yatağına götürür. Çekiştirilebilir.", action: {}),
            .init(emoji: "🤲", title: "Okşama", text: "Fareyi üstünde yavaşça gezdir:\nkuyruk sallar, kalpler çıkar.", action: {}, tryIt: false),
        ]
        let menuImg = NSImage(size: NSSize(width: 420, height: 230))
        menuImg.lockFocus()
        NSColor(white: 0.96, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 420, height: 230), xRadius: 10, yRadius: 10).fill()
        var y: CGFloat = 230 - 14
        for f in items {
            let t = FeatureGuide.title(f)
            let h = t.boundingRect(with: NSSize(width: 390, height: 200), options: [.usesLineFragmentOrigin]).height
            y -= h + 14
            t.draw(with: NSRect(x: 18, y: y, width: 390, height: h), options: [.usesLineFragmentOrigin])
        }
        menuImg.unlockFocus()
        try png(menuImg, "menu.png")
    }

    private func label(_ s: String, at p: NSPoint) {
        NSAttributedString(string: s, attributes: [
            .font: NSFont.systemFont(ofSize: 20, weight: .semibold),
            .foregroundColor: NSColor(white: 0.2, alpha: 1),
        ]).draw(at: p)
    }
}
