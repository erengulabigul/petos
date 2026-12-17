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
        ]

        let cell = NSSize(width: 240, height: 150)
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

    private func label(_ s: String, at p: NSPoint) {
        NSAttributedString(string: s, attributes: [
            .font: NSFont.systemFont(ofSize: 20, weight: .semibold),
            .foregroundColor: NSColor(white: 0.2, alpha: 1),
        ]).draw(at: p)
    }
}
