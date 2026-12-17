import XCTest
@testable import petos

final class TurkishTests: XCTestCase {
    func testAccusative() {
        XCTAssertEqual(Turkish.accusative("Karamel"), "Karamel'i")
        XCTAssertEqual(Turkish.accusative("Boncuk"), "Boncuk'u")
        XCTAssertEqual(Turkish.accusative("Fındık"), "Fındık'ı")
        XCTAssertEqual(Turkish.accusative("Köpük"), "Köpük'ü")
        XCTAssertEqual(Turkish.accusative("Maya"), "Maya'yı")
        XCTAssertEqual(Turkish.accusative("Zeytin"), "Zeytin'i")
        XCTAssertEqual(Turkish.accusative("Lulu"), "Lulu'yu")
    }

    func testGenitive() {
        XCTAssertEqual(Turkish.genitive("Karamel"), "Karamel'in")
        XCTAssertEqual(Turkish.genitive("Boncuk"), "Boncuk'un")
        XCTAssertEqual(Turkish.genitive("Fındık"), "Fındık'ın")
        XCTAssertEqual(Turkish.genitive("Maya"), "Maya'nın")
        XCTAssertEqual(Turkish.genitive("Köpük"), "Köpük'ün")
    }
}

final class DayClockTests: XCTestCase {
    func testDefaultNight() {
        let c = DayClock()
        XCTAssertTrue(c.isNight(23))
        XCTAssertTrue(c.isNight(3))
        XCTAssertFalse(c.isNight(7))
        XCTAssertFalse(c.isNight(12))
        XCTAssertTrue(c.isEvening(21))
        XCTAssertTrue(c.isEvening(22))
        XCTAssertFalse(c.isEvening(23))
    }

    func testBedtimeAfterMidnight() {
        let c = DayClock(bedtime: 1, wake: 8)
        XCTAssertFalse(c.isNight(23))
        XCTAssertTrue(c.isNight(1))
        XCTAssertTrue(c.isEvening(23))
        XCTAssertTrue(c.isEvening(0))
        XCTAssertFalse(c.isEvening(1))
    }
}

final class NeedsTests: XCTestCase {
    func testAdvanceAndClamp() {
        var n = Needs(hunger: 0.9, mood: 0.05)
        n.advance(10_000)
        XCTAssertEqual(n.hunger, 1)
        XCTAssertEqual(n.mood, 0)
    }

    func testOfflineMoodFloor() {
        var happy = Needs(hunger: 0, mood: 0.9)
        happy.catchUp(elapsed: 24 * 3600)
        XCTAssertEqual(happy.mood, Needs.offlineMoodFloor)
        XCTAssertEqual(happy.hunger, 1)

        var sad = Needs(hunger: 0, mood: 0.1)
        sad.catchUp(elapsed: 24 * 3600)
        XCTAssertEqual(sad.mood, 0.1, "kapalıyken keyif zaten düşükse daha da düşmez")
    }

    func testSaveLoadRoundTrip() {
        let suite = "petos-tests"
        let d = UserDefaults(suiteName: suite)!
        defer { d.removePersistentDomain(forName: suite) }
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        Needs(hunger: 0.2, mood: 0.8).save(to: d, now: t0)
        let loaded = Needs.load(from: d, now: t0.addingTimeInterval(540))   // 9 dakika sonra
        XCTAssertEqual(loaded.hunger, 0.2 + 540 * Needs.hungerPerSecond, accuracy: 1e-9)
        XCTAssertLessThan(loaded.mood, 0.8)
    }

    func testOneMealIsUsuallyOnePortion() {
        var n = Needs(hunger: Needs.hungryAt + 0.05, mood: 0.5)
        n.eatPortion()
        XCTAssertLessThanOrEqual(n.hunger, Needs.fullAt)
    }
}

final class WorldTests: XCTestCase {
    static let screen = ScreenArea(groundID: -1, frame: CGRect(x: 0, y: 0, width: 1440, height: 900), groundY: 860, topY: 25)

    func testWindowTopBecomesPlatform() {
        let plats = World.makePlatforms(screens: [Self.screen],
                                        windows: [WindowInfo(id: 7, frame: CGRect(x: 100, y: 300, width: 500, height: 400))],
                                        bounds: Self.screen.frame, clearance: 50)
        XCTAssertTrue(plats.contains(Platform(id: -1, x0: 0, x1: 1440, y: 860)))
        XCTAssertTrue(plats.contains(Platform(id: 7, x0: 100, x1: 600, y: 300)))
    }

    func testFrontWindowSplitsPlatform() {
        let front = WindowInfo(id: 1, frame: CGRect(x: 250, y: 200, width: 100, height: 300))
        let back = WindowInfo(id: 2, frame: CGRect(x: 100, y: 300, width: 500, height: 400))
        let plats = World.makePlatforms(screens: [Self.screen], windows: [front, back],
                                        bounds: Self.screen.frame, clearance: 50)
        let backSegs = plats.filter { $0.id == 2 }.map { [$0.x0, $0.x1] }
        XCTAssertEqual(backSegs, [[100, 250], [350, 600]])
    }

    func testMaximizedWindowIsNotAPlatform() {
        let plats = World.makePlatforms(screens: [Self.screen],
                                        windows: [WindowInfo(id: 3, frame: CGRect(x: 0, y: 25, width: 1440, height: 835))],
                                        bounds: Self.screen.frame, clearance: 50)
        XCTAssertFalse(plats.contains { $0.id == 3 })
    }

    func testAreaPicksNearestScreen() {
        let right = ScreenArea(groundID: -2, frame: CGRect(x: 1440, y: 0, width: 1920, height: 1080), groundY: 1080, topY: 25)
        XCTAssertEqual(World.area(in: [Self.screen, right], x: 2000)?.groundID, -2)
        XCTAssertEqual(World.area(in: [Self.screen, right], x: -50)?.groundID, -1)
    }
}
