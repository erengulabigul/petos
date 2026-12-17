import XCTest
#if canImport(AppKit)
import AppKit
#endif
@testable import petos

final class SeasonTests: XCTestCase {
    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    func testSeasonsByCalendar() {
        XCTAssertEqual(Season.current(date(2026, 12, 20)), .winter)
        XCTAssertEqual(Season.current(date(2027, 1, 6)), .winter)
        XCTAssertNil(Season.current(date(2027, 1, 7)))
        XCTAssertNil(Season.current(date(2026, 10, 19)))
        XCTAssertEqual(Season.current(date(2026, 10, 31)), .halloween)
        XCTAssertEqual(Season.current(date(2026, 11, 1)), .halloween)
        XCTAssertNil(Season.current(date(2026, 11, 2)))
        XCTAssertNil(Season.current(date(2026, 3, 20)))
        XCTAssertEqual(Season.current(date(2026, 3, 21)), .spring)
        XCTAssertEqual(Season.current(date(2026, 5, 31)), .spring)
        XCTAssertEqual(Season.current(date(2026, 6, 1)), .summer)
        XCTAssertEqual(Season.current(date(2026, 8, 31)), .summer)
        XCTAssertNil(Season.current(date(2026, 9, 1)))
    }

    func testBirthday() {
        let b = date(2026, 12, 17)
        XCTAssertFalse(Birthday.isToday(b, date(2026, 12, 17)), "kurulduğu gün doğum günü sayılmaz")
        XCTAssertTrue(Birthday.isToday(b, date(2027, 12, 17)))
        XCTAssertFalse(Birthday.isToday(b, date(2027, 12, 18)))
        XCTAssertEqual(Birthday.age(b, on: date(2027, 12, 17)), 1)
        XCTAssertEqual(Birthday.age(b, on: date(2029, 12, 17)), 3)
        XCTAssertEqual(Birthday.age(b, on: date(2027, 12, 16)), 0)
        // 29 Şubat'ta doğanlar artık yıllarda 28 Şubat'ta kutlar
        let leap = date(2024, 2, 29)
        XCTAssertTrue(Birthday.isToday(leap, date(2025, 2, 28)))
        XCTAssertTrue(Birthday.isToday(leap, date(2028, 2, 29)))
        XCTAssertFalse(Birthday.isToday(leap, date(2028, 2, 28)))
    }

    func testOldHolidayPrefStillMeansWinter() {
        XCTAssertEqual(HolidayMode(rawValue: "on")?.season(on: date(2026, 7, 1)), .winter)
        XCTAssertEqual(HolidayMode.summer.season(on: date(2026, 12, 24)), .summer)
    }
}

final class DiaryTests: XCTestCase {
    private func date(_ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: m, day: d, hour: h))!
    }

    func testCountsPerDayAndPrunesOldDays() {
        var d = Diary()
        d.add(\.plays, on: date(12, 1))
        d.add(\.plays, 2, on: date(12, 1))
        d.add(\.meals, on: date(12, 2))
        d.addSleep(3700, on: date(12, 2))
        XCTAssertEqual(d.log(on: date(12, 1)).plays, 3)
        XCTAssertEqual(d.log(on: date(12, 2)).meals, 1)
        XCTAssertEqual(d.log(on: date(12, 3)), DayLog())
        for day in 3...20 { d.add(\.pets, on: date(12, day)) }
        XCTAssertLessThanOrEqual(d.days.count, Diary.keepDays)
        XCTAssertNil(d.days[Diary.key(date(12, 1))], "eski günler silinmeli")
    }

    func testSaveAndLoad() {
        let ud = scratchDefaults("diary")
        var d = Diary()
        d.add(\.photos, on: date(12, 5))
        d.save(to: ud)
        XCTAssertEqual(Diary.load(from: ud), d)
    }

    func testTextLines() {
        var l = DayLog()
        XCTAssertTrue(Diary.lines(l).isEmpty)
        XCTAssertTrue(Diary.note(l).contains("Sakin"))
        l.plays = 6; l.sleep = 80 * 60; l.breaks = 1
        let lines = Diary.lines(l)
        XCTAssertTrue(lines.contains("🎾 6 kez oynadık"))
        XCTAssertTrue(lines.contains("💤 1 sa 20 dk uyudum"))
        XCTAssertTrue(lines.contains("☕ 1 mola verdin"))
        XCTAssertTrue(Diary.note(l).contains("çok oynadık"))
        XCTAssertEqual(Diary.duration(120 * 60), "2 saat")
        XCTAssertEqual(Diary.dayTitle(Diary.key(date(12, 17)), today: date(12, 17)), "Bugün")
        XCTAssertEqual(Diary.dayTitle(Diary.key(date(12, 16)), today: date(12, 17)), "Dün")
        XCTAssertTrue(Diary.dayTitle(Diary.key(date(12, 10)), today: date(12, 17)).contains("10 Aralık"))
    }

    func testNoteComplainsAboutFoodOnlyWhenHungry() {
        var l = DayLog()
        l.plays = 2
        XCTAssertFalse(Diary.note(l, hour: 20, hungry: false).contains("mama"), "tokken mama istememeli")
        XCTAssertFalse(Diary.note(l, hour: 20, hungry: false).contains("yemedim"))
        XCTAssertTrue(Diary.note(l, hour: 9, hungry: true).contains("acıkt"))
    }

    #if canImport(AppKit)  // yalnızca Mac
    func testMenuShowsTodayAndPastDays() {
        var d = Diary()
        d.add(\.plays, 2, on: date(12, 15))
        d.add(\.treats, on: Date())
        let m = DiaryMenu().menu(d, name: "Karamel")
        let titles = m.items.map(\.title)
        XCTAssertTrue(titles.contains("🍪 1 ödül kazandım"))
        XCTAssertNotNil(m.items.first { $0.title == "Önceki günler" }?.submenu)
    }
    #endif
}

final class NewFunTests: XCTestCase {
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
        dog.state = .idle; dog.timer = 1; dog.goal = nil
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

    func testLaserChasedButNeverCaughtThenTired() {
        cursor = CGPoint(x: 900, y: 840)
        dog.startLaser()
        XCTAssertTrue(dog.laserOn)
        XCTAssertEqual(dog.goal, .laser)
        XCTAssertEqual(dog.diary.log().plays, 1)
        var maxDodge: CGFloat = 0
        XCTAssertTrue(run(seconds: 20) {
            maxDodge = max(maxDodge, abs(self.dog.laserOffset.dx))
            return self.dog.laserPounces >= 3
        }, "noktanın üstüne atlamalı")
        XCTAssertGreaterThan(maxDodge, 100, "atlayınca nokta kaçmalı")
        XCTAssertTrue(run(seconds: Dog.laserPlayTime + 5) { !self.dog.laserOn }, "bir süre sonra yorulmalı")
        XCTAssertNil(dog.goal)
    }

    func testLaserStopsWhenTurnedOffOrPickedUp() {
        dog.startLaser()
        run(seconds: 1)
        dog.stopLaser()
        XCTAssertFalse(dog.laserOn)
        XCTAssertNotEqual(dog.goal, .laser)
        dog.state = .idle
        dog.startLaser()
        dog.grab()
        run(seconds: 0.2)
        XCTAssertFalse(dog.laserOn, "kucağa alınınca lazer kapanmalı")
    }

    func testBreakReminderStretchesYawnsThenVisits() {
        cursor = CGPoint(x: 800, y: 700)
        dog.remindBreak()
        XCTAssertEqual(dog.state, .trick)
        XCTAssertEqual(dog.trick, .stretch)
        var yawned = false
        XCTAssertTrue(run(seconds: 6) {
            if self.dog.state == .trick && self.dog.trick == .yawn { yawned = true }
            if case .visit = self.dog.goal { return true }
            return false
        }, "gerinip esnedikten sonra yanına gelmeli")
        XCTAssertTrue(yawned)
        XCTAssertTrue(run(seconds: 20) { self.dog.goal == nil }, "imlecin yanına varmalı")
        XCTAssertTrue(dog.speech?.contains("ola") ?? false, "mola istemeli: \(dog.speech ?? "-")")
    }

    func testWelcomeAfterBreakPraises() {
        dog.welcome(away: 400, afterBreak: true)
        XCTAssertEqual(dog.diary.log().breaks, 1)
        XCTAssertEqual(dog.diary.log().greets, 1)
        XCTAssertTrue(["Aferin! Mola iyi geldi mi? 💕", "Dinlendin mi? Ben seni bekledim!", "Mola süperdi! Hadi devam!"]
            .contains(dog.greeting))
    }

    func testBirthdayDanceEndsWithAge() {
        dog.celebrateBirthday(age: 2)
        XCTAssertEqual(dog.state, .dancing)
        XCTAssertEqual(dog.speech, "Bugün benim doğum günüm! 🎂")
        XCTAssertTrue(run(seconds: 15) { self.dog.state != .dancing })
        XCTAssertEqual(dog.speech, "Artık 2 yaşındayım! 🎉")
        XCTAssertNil(dog.partyAge)
    }

    func testDiaryCountsCommandsDancesAndSleep() {
        dog.command(.sit)
        XCTAssertEqual(dog.diary.log().commands, 1)
        dog.state = .idle
        dog.demoDance()
        XCTAssertEqual(dog.diary.log().dances, 1)
        dog.state = .sleeping; dog.timer = 200
        run(seconds: 65)
        XCTAssertGreaterThanOrEqual(dog.diary.log().sleep, 60)
    }

    func testFillingFullBowlWhenFullSaysSoAndWhenPeckishEats() {
        let bowl = CGRect(x: 700, y: 830, width: 48, height: 30)
        var food = 3
        dog.bowlRect = { bowl }
        dog.bowlFood = { food }
        dog.eatFood = { food -= 1 }
        dog.hunger = 0.1
        dog.bowlFilled()
        XCTAssertNil(dog.goal, "tokken kaba gitmemeli")
        XCTAssertTrue(dog.speech?.contains("ok") ?? false, "tok olduğunu söylemeli: \(dog.speech ?? "-")")
        dog.hunger = 0.4
        dog.bowlFilled()
        XCTAssertEqual(dog.goal, .bowl, "biraz acıktıysa davet edilince gelmeli")
        XCTAssertTrue(run(seconds: 30) { self.dog.state == .eating }, "gelip yemeli")
        XCTAssertEqual(dog.diary.log().meals, 1)
    }

    func testLooksKeepImageSize() {
        let plain = Sprites.image(.stand(0))
        for look in [Look(neck: .collar), Look(neck: .bandana, color: .blue), Look(neck: .bowtie), Look(eyes: .round), Look(eyes: .sun),
                     Look(cloth: .sweater), Look(cloth: .tshirt), Look(cloth: .raincoat), Look(cloth: .cape)] {
            let img = Sprites.image(.stand(0), look: look)
            XCTAssertEqual(img.size, plain.size)
            XCTAssertNotEqual(img.tiffRepresentation, plain.tiffRepresentation, "\(look) görünmeli")
        }
        for hat in [HatStyle.santa, .witch, .party, .flower] {
            let img = Sprites.image(.sit(0), look: Look(hat: hat))
            XCTAssertEqual(img.size.height - plain.size.height, CGFloat(Sprites.hatRows) * Sprites.scale)
        }
    }

    #if canImport(AppKit)  // yalnızca Mac
    func testEveryClothTakesTheChosenColor() {
        for cloth in Cloth.allCases where cloth != .none {
            XCTAssertTrue(cloth.colorable)
            let blue = Sprites.image(.stand(0), look: Look(cloth: cloth, clothColor: .blue))
            let red = Sprites.image(.stand(0), look: Look(cloth: cloth, clothColor: .red))
            XCTAssertNotEqual(blue.tiffRepresentation, red.tiffRepresentation, "\(cloth) seçilen rengi kullanmalı")
        }
    }
    #endif

    #if canImport(AppKit)  // yalnızca Mac
    func testDecorArtAndPhotoWithCake() {
        for k in [DecorKind.tree, .pumpkin, .flowers, .cake] {
            XCTAssertEqual(k.frames.count, 2)
            XCTAssertNotEqual(k.frames[0].tiffRepresentation, k.frames[1].tiffRepresentation, "\(k) kıpırdamalı")
        }
        dog.look = Look(hat: .party, neck: .bowtie)
        let img = Photo.render(dog: dog, name: "Karamel", decor: .cake)
        XCTAssertNotNil(img.tiffRepresentation)
    }
    #endif
}
