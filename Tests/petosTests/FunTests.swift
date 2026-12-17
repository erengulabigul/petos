import XCTest
#if canImport(AppKit)
import AppKit
#endif
@testable import petos

final class HolidayTests: XCTestCase {
    private func date(_ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: m, day: d, hour: 12))!
    }

    func testSeason() {
        XCTAssertFalse(Holiday.inSeason(date(12, 14)))
        XCTAssertTrue(Holiday.inSeason(date(12, 15)))
        XCTAssertTrue(Holiday.inSeason(date(12, 31)))
        XCTAssertTrue(Holiday.inSeason(date(1, 6)))
        XCTAssertFalse(Holiday.inSeason(date(1, 7)))
        XCTAssertFalse(Holiday.inSeason(date(7, 1)))
        XCTAssertTrue(Holiday.isNewYearsDay(date(1, 1)))
        XCTAssertFalse(Holiday.isNewYearsDay(date(12, 31)))
    }

    func testModes() {
        XCTAssertEqual(HolidayMode.on.season(on: date(7, 1)), .winter)
        XCTAssertNil(HolidayMode.off.season(on: date(12, 24)))
        XCTAssertEqual(HolidayMode.auto.season(on: date(12, 24)), .winter)
        XCTAssertNil(HolidayMode.auto.season(on: date(3, 1)))
        XCTAssertEqual(HolidayMode.halloween.season(on: date(3, 1)), .halloween)
    }
}

final class FunTests: XCTestCase {
    var world: World!
    var dog: Dog!
    var cursor = CGPoint(x: 900, y: 700)

    override func setUp() {
        Dog.hourOverride = 12
        world = World()
        world.load(screens: [WorldTests.screen], windows: [], primaryHeight: 900)
        dog = Dog(world: world)
        dog.cursor = { [unowned self] in cursor }
        dog.x = 300
        dog.y = 860
        dog.fall()
        run(seconds: 1)
        if dog.state != .airborne { dog.state = .idle; dog.timer = 1 }
    }

    override func tearDown() { Dog.hourOverride = 12 }

    @discardableResult
    private func run(seconds: Double, until: (() -> Bool)? = nil) -> Bool {
        for _ in 0..<Int(seconds * 60) {
            dog.update(1.0 / 60)
            if until?() == true { return true }
        }
        return false
    }

    func testDancesWhileMusicPlaysAndStopsWithIt() {
        dog.musicChanged(true)
        XCTAssertEqual(dog.state, .dancing)
        var maxLift: CGFloat = 0, turned = false
        let start = dog.facing
        run(seconds: 4) {
            maxLift = max(maxLift, self.dog.lift)
            if self.dog.facing != start { turned = true }
            return false
        }
        XCTAssertGreaterThan(maxLift, 8, "dans ederken zıplamalı")
        XCTAssertTrue(turned, "dans ederken dönmeli")
        XCTAssertEqual(dog.state, .dancing)
        dog.musicChanged(false)
        XCTAssertEqual(dog.state, .sitting, "müzik bitince durmalı")
        XCTAssertEqual(dog.lift, 0)
        XCTAssertEqual(dog.center.y, dog.y - dog.bodyH / 2)
    }

    func testDanceEndsByItselfAfterAWhile() {
        dog.musicChanged(true)
        XCTAssertTrue(run(seconds: 30) { self.dog.state != .dancing }, "bir süre sonra kendiliğinden bırakmalı")
        XCTAssertTrue(dog.musicOn)
    }

    func testDemoDanceFromBed() {
        dog.bedRect = { CGRect(x: 600, y: 820, width: 148, height: 56) }
        dog.enterBed(auto: false)
        dog.demoDance()
        XCTAssertTrue(run(seconds: 5) { self.dog.state == .dancing }, "yataktan inip dans etmeli")
        XCTAssertTrue(run(seconds: 15) { self.dog.state != .dancing }, "müzik yokken deneme dansı kısa sürer")
    }

    func testWelcomeRunsToCursorAndCelebrates() {
        cursor = CGPoint(x: 1100, y: 700)
        dog.welcome(away: 2 * 3600)
        XCTAssertEqual(dog.goal, .greet)
        var celebrated = false
        XCTAssertTrue(run(seconds: 20) {
            if self.dog.goal == nil && !self.dog.hearts.isEmpty { celebrated = true }
            return celebrated
        }, "imlecin yanına koşup karşılamalı")
        XCTAssertLessThan(abs(dog.x - cursor.x), 90)
        XCTAssertEqual(dog.speech, dog.greeting)
    }

    func testSleepyWelcomeAtNightInBed() {
        Dog.hourOverride = 2
        dog.bedRect = { CGRect(x: 600, y: 820, width: 148, height: 56) }
        dog.enterBed(auto: true)
        dog.welcome(away: 600)
        XCTAssertEqual(dog.state, .inBed, "gece uykusundan kalkmamalı")
        XCTAssertNil(dog.goal)
    }

    func testNewYearGreeting() {
        dog.welcome(away: 600, newYear: true)
        XCTAssertEqual(dog.greeting, "Mutlu yıllar! 🎉")
    }

    func testHatImageIsTallerButSameWidthAndBottom() {
        let plain = Sprites.image(.stand(0)), hat = Sprites.image(.stand(0), look: Look(hat: .santa))
        XCTAssertEqual(plain.size.width, hat.size.width)
        XCTAssertEqual(hat.size.height - plain.size.height, CGFloat(Sprites.hatRows) * Sprites.scale)
        XCTAssertEqual(Sprites.rect(for: hat).minY, Sprites.rect(for: plain).minY, "alt kenar aynı yerde kalmalı")
    }

    #if canImport(AppKit)  // yalnızca Mac
    func testPhotoRenders() {
        dog.look.hat = .santa; dog.season = .winter
        dog.say("Hav!")
        let img = Photo.render(dog: dog, name: "Karamel", bed: nil, bowl: nil, decor: .tree, snow: true)
        XCTAssertEqual(img.size, NSSize(width: Photo.size.width * Photo.zoom, height: Photo.size.height * Photo.zoom))
        XCTAssertEqual(dog.speech, "Hav!", "fotoğraf çekerken balonu geri koymalı")
        XCTAssertNotNil(img.tiffRepresentation)
    }
    #endif

    #if canImport(AppKit)  // yalnızca Mac
    func testFeatureGuideMenuRunsActions() {
        var ran = 0
        let guide = FeatureGuide()
        let m = guide.menu([
            .init(title: "A", features: [
                .init(emoji: "🎾", title: "Top", text: "Atınca getirir", action: { ran += 1 }),
                .init(emoji: "🤲", title: "Okşama", text: "Yavaşça gezdir", action: { ran += 10 }, tryIt: false),
            ]),
        ])
        let items = m.items.filter { $0.action != nil }
        XCTAssertEqual(items.count, 2)
        XCTAssertTrue(items[0].attributedTitle!.string.contains("Atınca getirir"), "açıklama menüde okunmalı")
        XCTAssertTrue(items[0].attributedTitle!.string.contains("dene"))
        XCTAssertFalse(items[1].attributedTitle!.string.contains("dene"))
        for i in items { _ = (i.target as? NSObject)?.perform(i.action!, with: i) }
        XCTAssertEqual(ran, 11)
    }
    #endif
}
