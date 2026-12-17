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

    /// Kir seviyeleri, banyo, tarama, saklambaç
    func testRenderCare() throws {
        guard let dir = ProcessInfo.processInfo.environment["PETOS_PREVIEW_DIR"] else {
            throw XCTSkip("önizleme istenmedi")
        }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let win = CGRect(x: 520, y: 500, width: 500, height: 362)
        let world = World()
        world.load(screens: [WorldTests.screen], windows: [WindowInfo(id: 9, frame: win)], primaryHeight: 900)
        typealias Setup = (Dog) -> Void
        func groom(_ g: Groom, _ t: Double) -> Setup {
            { d in d.platformID = -1; d.startGroom(g); d.groomTime = t; d.anim = t; d.speech = nil
                if g == .bath, t >= Dog.bathShake { d.needs.dirt = 0 } }
        }
        func hide(_ dir: CGFloat, edge: Bool = false) -> Setup {
            { d in
                d.platformID = -1
                let spot = edge
                    ? HideSpot(window: nil, frame: WorldTests.screen.frame, dir: dir, edgeX: dir > 0 ? 1440 : 0, groundID: -1, groundY: 860)
                    : HideSpot(window: 9, frame: win, dir: dir, edgeX: dir > 0 ? win.minX : win.maxX, groundID: -1, groundY: 860)
                d.hideSpot = spot
                d.enterHide()
                d.x = d.hideX
                d.speech = nil
            }
        }
        let scenes: [(String, Setup)] = [
            ("temiz", { d in d.needs.dirt = 0 }), ("tozlu", { d in d.needs.dirt = 0.4 }),
            ("kirli", { d in d.needs.dirt = 0.7 }), ("çok kirli", { d in d.needs.dirt = 0.95 }),
            ("banyo: köpük", groom(.bath, 2.6)), ("banyo: silkelenme", groom(.bath, 4.7)),
            ("banyo: parıltı", groom(.bath, 6.3)), ("tarama", groom(.brush, 1.4)),
            ("pencere arkası →", hide(1)), ("pencere arkası ←", hide(-1)),
            ("ekran kenarı ←", hide(-1, edge: true)), ("ekran kenarı →", hide(1, edge: true)),
        ]
        let cell = NSSize(width: 280, height: 200), z: CGFloat = 2, cols = 4
        let rows = (scenes.count + cols - 1) / cols
        let out = NSImage(size: NSSize(width: cell.width * CGFloat(cols) * z, height: cell.height * CGFloat(rows) * z))
        out.lockFocus()
        NSColor(srgbRed: 0.93, green: 0.95, blue: 0.97, alpha: 1).setFill()
        NSRect(origin: .zero, size: out.size).fill()
        NSGraphicsContext.current?.imageInterpolation = .none
        for (i, sc) in scenes.enumerated() {
            let dog = Dog(world: world)
            dog.x = 400; dog.y = 860
            dog.needs.dirt = 0.7
            dog.state = .idle; dog.platformID = -1
            sc.1(dog)
            let o = NSPoint(x: CGFloat(i % cols) * cell.width * z, y: CGFloat(rows - 1 - i / cols) * cell.height * z)
            // örtüyü (pencere) gri kutu olarak göster
            if let cv = dog.hideCover {
                let c = dog.center
                let r = NSRect(x: cell.width / 2 + cv.minX - c.x, y: cell.height / 2 - (cv.maxY - c.y), width: cv.width, height: cv.height)
                    .intersection(NSRect(origin: .zero, size: cell))
                NSColor(white: 0.82, alpha: 1).setFill()
                NSRect(x: o.x + r.minX * z, y: o.y + r.minY * z, width: r.width * z, height: r.height * z).fill()
            }
            let v = DogView(frame: NSRect(origin: .zero, size: cell))
            v.dog = dog
            let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
            v.cacheDisplay(in: v.bounds, to: rep)
            let img = NSImage(size: cell); img.addRepresentation(rep)
            img.draw(in: NSRect(x: o.x, y: o.y, width: cell.width * z, height: cell.height * z))
            label(sc.0, at: NSPoint(x: o.x + 10, y: o.y + 10))
        }
        out.unlockFocus()
        let data = NSBitmapImageRep(data: out.tiffRepresentation!)!.representation(using: .png, properties: [:])!
        try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("care.png"))
    }

    /// Gösteri numaraları, hazine kazma, sıcakta soluma, havaya göre giyinme
    func testRenderTricks() throws {
        guard let dir = ProcessInfo.processInfo.environment["PETOS_PREVIEW_DIR"] else {
            throw XCTSkip("önizleme istenmedi")
        }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let world = World()
        world.load(screens: [WorldTests.screen], windows: [], primaryHeight: 900)
        typealias Setup = (Dog) -> Void
        func trick(_ t: Trick, _ time: Double, anim: Double = 0) -> Setup {
            { d in d.startTrick(t); d.trickTime = time; d.anim = anim; d.speech = nil }
        }
        func found(_ id: String) -> Setup {
            { d in trick(.treasure, Dog.digEnd + 0.4)(d); d.foundTreasure = (TreasureBook.item(id)!, d.clock - 0.6) }
        }
        let scenes: [(String, Setup)] = [
            ("beşlik", trick(.highFive, 0.5)), ("beşlik 2", trick(.highFive, 0.5, anim: 0.35)),
            ("arka ayaklar", trick(.beg, 0.5)), ("arka ayaklar 2", trick(.beg, 0.5, anim: 0.3)),
            ("selam", trick(.bow, 0.5)), ("ölü: devriliyor", trick(.playDead, Dog.deadFall + 0.12)),
            ("ölü taklidi", trick(.playDead, 2)), ("koklama", trick(.treasure, 0.5)),
            ("kazma", trick(.treasure, 2, anim: 0.2)), ("hazine: çorap", found("sock")),
            ("hazine: fosil", found("fossil")), ("sıcak", { d in d.weather = WeatherNow(sky: .clear, temp: 33) }),
            ("sıcak 2", { d in d.weather = WeatherNow(sky: .clear, temp: 33); d.anim = 0.2 }),
            ("yağmurluk", { d in d.look = Look(cloth: .raincoat, clothColor: .yellow) }),
            ("kazak", { d in d.look = Look(cloth: .sweater, clothColor: .red) }),
        ]
        let cell = NSSize(width: 280, height: 200), z: CGFloat = 2, cols = 4
        let rows = (scenes.count + cols - 1) / cols
        let out = NSImage(size: NSSize(width: cell.width * CGFloat(cols) * z, height: cell.height * CGFloat(rows) * z))
        out.lockFocus()
        NSColor(srgbRed: 0.93, green: 0.95, blue: 0.97, alpha: 1).setFill()
        NSRect(origin: .zero, size: out.size).fill()
        NSGraphicsContext.current?.imageInterpolation = .none
        for (i, sc) in scenes.enumerated() {
            let dog = Dog(world: world)
            dog.x = 400; dog.y = 860
            dog.state = .idle; dog.platformID = -1
            sc.1(dog)
            let o = NSPoint(x: CGFloat(i % cols) * cell.width * z, y: CGFloat(rows - 1 - i / cols) * cell.height * z)
            // zemin çizgisi
            NSColor(white: 0.75, alpha: 1).setFill()
            NSRect(x: o.x, y: o.y + (cell.height / 2 - dog.bodyH / 2) * z - 2, width: cell.width * z, height: 2).fill()
            let v = DogView(frame: NSRect(origin: .zero, size: cell))
            v.dog = dog
            let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
            v.cacheDisplay(in: v.bounds, to: rep)
            let img = NSImage(size: cell); img.addRepresentation(rep)
            img.draw(in: NSRect(x: o.x, y: o.y, width: cell.width * z, height: cell.height * z))
            label(sc.0, at: NSPoint(x: o.x + 10, y: o.y + 10))
        }
        out.unlockFocus()
        let data = NSBitmapImageRep(data: out.tiffRepresentation!)!.representation(using: .png, properties: [:])!
        try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("tricks.png"))
    }

    /// Yatak ve kap dolabı: renkler, desenler, yatağa yazılan ad
    func testRenderFurniture() throws {
        guard let dir = ProcessInfo.processInfo.environment["PETOS_PREVIEW_DIR"] else {
            throw XCTSkip("önizleme istenmedi")
        }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let beds: [BedStyle] = [
            BedStyle(), BedStyle(color: .blue, pattern: .plain, name: "Karamel"),
            BedStyle(color: .red, pattern: .dots, name: "Pamuk"), BedStyle(color: .green, pattern: .stripes, name: "Çiğdem"),
            BedStyle(color: .pink, pattern: .bones, name: "Şöförİğ"), BedStyle(color: .purple, pattern: .dots, name: "Max"),
            BedStyle(color: .yellow, pattern: .bones, name: "Boncuk 2"),
        ]
        let bowls: [BowlStyle] = WearColor.allCases.enumerated().map { i, c in
            BowlStyle(color: c, mark: BowlMark.allCases[i % BowlMark.allCases.count])
        }
        let z: CGFloat = 3
        let out = NSImage(size: NSSize(width: 4 * (74 * z + 20) + 20, height: 2 * (28 * z + 20) + 15 * z * 2 + 60))
        out.lockFocus()
        NSColor(srgbRed: 0.93, green: 0.95, blue: 0.97, alpha: 1).setFill()
        NSRect(origin: .zero, size: out.size).fill()
        NSGraphicsContext.current?.imageInterpolation = .none
        for (i, b) in beds.enumerated() {
            let r = NSRect(x: 10 + CGFloat(i % 4) * (74 * z + 20), y: out.size.height - CGFloat(i / 4 + 1) * (28 * z + 20),
                           width: 74 * z, height: 28 * z)
            let imgs = BedArt.images(b)
            imgs.back.draw(in: r)
            imgs.front.draw(in: r)
        }
        for (i, b) in bowls.enumerated() {
            let r = NSRect(x: 10 + CGFloat(i) * (26 * z + 30), y: 10, width: 26 * z, height: 15 * z)
            BowlArt.image(i % 4, style: b).draw(in: r)
        }
        out.unlockFocus()
        let data = NSBitmapImageRep(data: out.tiffRepresentation!)!.representation(using: .png, properties: [:])!
        try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("furniture.png"))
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
