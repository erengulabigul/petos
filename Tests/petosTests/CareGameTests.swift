import XCTest
#if canImport(AppKit)
import AppKit
#endif
@testable import petos

/// Saklambaç, odak modu, banyo / tarama, rozetler, yatak ve kap
final class CareGameTests: XCTestCase {
    var world: World!
    var dog: Dog!
    var cursor = CGPoint(x: 900, y: 700)
    let win = CGRect(x: 700, y: 500, width: 400, height: 362)

    override func setUp() {
        Dog.hourOverride = 12
        world = World()
        world.load(screens: [WorldTests.screen], windows: [], primaryHeight: 900)
        dog = makeDog()
    }

    private func makeDog(x: CGFloat = 300) -> Dog {
        let d = Dog(world: world)
        d.cursor = { [unowned self] in cursor }
        d.x = x
        d.y = 860
        d.fall()
        for _ in 0..<60 { d.update(1.0 / 60) }
        d.state = .idle; d.timer = 1; d.goal = nil
        return d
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

    // MARK: Saklambaç

    func testHidesBehindWindowWithOnlyTailOut() {
        world.load(screens: [WorldTests.screen], windows: [WindowInfo(id: 9, frame: win)], primaryHeight: 900)
        XCTAssertTrue(dog.startHide())
        XCTAssertEqual(dog.goal, .hide)
        XCTAssertTrue(run(seconds: 20) { self.dog.state == .hiding && !self.dog.hideSneaking }, "pencerenin arkasına saklanmalı")
        let cover = try! XCTUnwrap(dog.hideCover)
        XCTAssertEqual(cover, win)
        // gövde örtünün içinde, kuyruk kenarı dışarıda
        let box = dog.hitBox
        XCTAssertTrue(box.minX < cover.minX || box.maxX > cover.maxX, "kuyruk görünmeli")
        let visible = box.minX < cover.minX ? cover.minX - box.minX : box.maxX - cover.maxX
        XCTAssertLessThan(visible, box.width * 0.4, "yalnızca kuyruk görünmeli")
        XCTAssertEqual(dog.diary.log().hides, 1)
    }

    func testFoundWhenTailClicked() {
        world.load(screens: [WorldTests.screen], windows: [WindowInfo(id: 9, frame: win)], primaryHeight: 900)
        dog.startHide()
        XCTAssertTrue(run(seconds: 20) { self.dog.state == .hiding })
        dog.poke()
        XCTAssertNotEqual(dog.state, .hiding)
        XCTAssertNil(dog.hideCover)
        XCTAssertEqual(dog.diary.log().found, 1)
        XCTAssertFalse(dog.hearts.isEmpty)
    }

    func testComesOutWhenNotFound() {
        world.load(screens: [WorldTests.screen], windows: [WindowInfo(id: 9, frame: win)], primaryHeight: 900)
        dog.startHide()
        XCTAssertTrue(run(seconds: 20) { self.dog.state == .hiding })
        XCTAssertTrue(run(seconds: Dog.hideLength + 2) { self.dog.state != .hiding })
        XCTAssertEqual(dog.speech?.contains("Buradayım") ?? false || dog.speech?.contains("Ce-ee") ?? false, true)
        XCTAssertEqual(dog.diary.log().found, 0)
        XCTAssertTrue(run(seconds: 5) { self.dog.state != .airborne })
        XCTAssertTrue(world.bounds.contains(dog.center), "ekranın içine dönmeli")
    }

    func testComesOutWhenWindowCloses() {
        world.load(screens: [WorldTests.screen], windows: [WindowInfo(id: 9, frame: win)], primaryHeight: 900)
        dog.startHide()
        XCTAssertTrue(run(seconds: 20) { self.dog.state == .hiding })
        world.load(screens: [WorldTests.screen], windows: [], primaryHeight: 900)
        run(seconds: 0.2)
        XCTAssertNotEqual(dog.state, .hiding)
    }

    func testHidesBehindScreenEdgeWithoutWindows() {
        let spots = dog.hideSpots()
        XCTAssertEqual(spots.count, 2, "tek ekranda iki kenar")
        XCTAssertTrue(spots.allSatisfy { $0.window == nil })
        XCTAssertTrue(dog.startHide())
        XCTAssertTrue(run(seconds: 30) { self.dog.state == .hiding && !self.dog.hideSneaking })
        let s = try! XCTUnwrap(dog.hideSpot)
        // gövdenin çoğu ekranın dışında
        XCTAssertEqual(dog.x, s.edgeX + s.dir * (dog.half - Dog.tailOut), accuracy: 1)
    }

    func testNoEdgeSpotNextToAnotherScreen() {
        let right = ScreenArea(groundID: -2, frame: CGRect(x: 1440, y: 0, width: 1440, height: 900), groundY: 860, topY: 25)
        world.load(screens: [WorldTests.screen, right], windows: [], primaryHeight: 900)
        let edges = dog.hideSpots().map(\.edgeX)
        XCTAssertFalse(edges.contains(1440), "iki ekranın arasındaki kenar saklanma yeri olmaz")
        XCTAssertTrue(edges.contains(0) && edges.contains(2880))
    }

    // MARK: Odak modu

    func testFocusSleepsInBedAndIgnoresNotifications() {
        let bed = CGRect(x: 500, y: 804, width: BedArt.size.width, height: BedArt.size.height)
        dog.bedRect = { bed }
        dog.startFocus()
        XCTAssertTrue(run(seconds: 30) { self.dog.state == .inBed }, "yatağına gitmeli")
        XCTAssertTrue(run(seconds: 3) { self.dog.bedMode == .sleep })
        // gündüz olsa da kalkmaz, bildirimde havlamaz
        var barked = false
        dog.onBark = { _ in barked = true }
        dog.notified()
        XCTAssertFalse(barked)
        run(seconds: 120)
        XCTAssertEqual(dog.state, .inBed)
        XCTAssertEqual(dog.bedMode, .sleep)
        dog.poke()
        XCTAssertTrue(dog.speech?.contains("Şşş") ?? false)
        XCTAssertEqual(dog.bedMode, .sleep)
        // bitince uyanıp gelir
        dog.endFocus(completed: true, minutes: 25)
        XCTAssertFalse(dog.focusing)
        XCTAssertNotEqual(dog.state, .inBed)
        if case .visit = dog.goal {} else { XCTFail("mola istemeye gelmeli") }
        XCTAssertEqual(dog.diary.log().focus, 1)
        XCTAssertEqual(dog.diary.log().focusMinutes, 25)
    }

    func testFocusWithoutBedSleepsInPlace() {
        dog.startFocus()
        XCTAssertEqual(dog.state, .sleeping)
        run(seconds: 200)
        XCTAssertEqual(dog.state, .sleeping, "odaklanırken uyanıp gezmez")
        dog.endFocus(completed: false, minutes: 3)
        XCTAssertEqual(dog.diary.log().focus, 0)
        XCTAssertEqual(dog.diary.log().focusMinutes, 3)
    }

    // MARK: Banyo ve tarama

    func testDiggingAndTimeMakeHimDirty() {
        XCTAssertEqual(dog.needs.dirtLevel, 0)
        var n = Needs()
        n.advance(2 * 86400)
        XCTAssertGreaterThan(n.dirtLevel, 0, "zamanla tozlanır")
        dog.startDigging(.unbury)
        XCTAssertEqual(dog.needs.dirt, 0.12, accuracy: 0.01)
        dog.needs.dirt = 0.9
        XCTAssertEqual(dog.drawnLook.dirt, 3)
    }

    func testBathCleansWithFoamAndShake() {
        dog.needs.dirt = 0.9
        dog.startGroom(.bath)
        XCTAssertEqual(dog.state, .grooming)
        run(seconds: 2.5)
        XCTAssertEqual(dog.drawnLook.dirt, 3, "köpükteyken henüz kirli")
        XCTAssertTrue(run(seconds: 3) { self.dog.groomShake != 0 }, "silkelenmeli")
        XCTAssertTrue(run(seconds: 6) { self.dog.state != .grooming })
        XCTAssertEqual(dog.needs.dirt, 0, accuracy: 0.001)
        XCTAssertEqual(dog.drawnLook.dirt, 0)
        XCTAssertEqual(dog.diary.log().baths, 1)
    }

    func testBrushingHelpsALittle() {
        dog.needs.dirt = 0.6
        dog.startGroom(.brush)
        XCTAssertTrue(run(seconds: 8) { self.dog.state != .grooming })
        XCTAssertEqual(dog.needs.dirt, 0.25, accuracy: 0.01)
        XCTAssertEqual(dog.diary.log().brushes, 1)
    }

    func testBathRequestedInAirStartsOnLanding() {
        dog.y = 400
        dog.fall()
        dog.startGroom(.bath)
        XCTAssertNotEqual(dog.state, .grooming)
        XCTAssertTrue(run(seconds: 3) { self.dog.state == .grooming })
    }

    func testDirtIsSaved() {
        let d = scratchDefaults("care")
        var n = Needs()
        n.dirt = 0.5
        n.save(to: d)
        XCTAssertEqual(Needs.load(from: d).dirt, 0.5, accuracy: 0.01)
    }

    // MARK: Rozetler

    func testBadgesEarnedOnceAndSaved() {
        var diary = Diary()
        var b = Badges()
        XCTAssertTrue(b.check(diary).isEmpty)
        diary.add(\.treats)
        let new = b.check(diary)
        XCTAssertEqual(new.map(\.id), ["treat1"])
        XCTAssertTrue(b.check(diary).isEmpty, "bir kez kazanılır")
        for _ in 0..<10 { diary.add(\.plays) }
        XCTAssertEqual(b.check(diary).map(\.id), ["play10"])
        XCTAssertTrue(Badges.announcement(new).contains("İlk ödül"))
        XCTAssertTrue(Badges.announcement(Array(BadgeBook.all.prefix(3))).contains("3 yeni rozet"))

        let d = scratchDefaults("badges")
        b.save(to: d)
        XCTAssertEqual(Set(Badges.load(from: d).earned.keys), ["treat1", "play10"])
    }

    func testBreakStreakBadge() {
        var diary = Diary()
        let now = Date()
        for i in 0..<7 {
            diary.add(\.breaks, on: Calendar.current.date(byAdding: .day, value: -i, to: now)!)
        }
        XCTAssertEqual(diary.breakStreak(now: now), 7)
        var b = Badges()
        XCTAssertTrue(b.check(diary, now: now).contains { $0.id == "breakStreak7" })
        // bugün henüz mola yoksa dünden sayar; bir gün atlanınca seri biter
        var gap = Diary()
        for i in [1, 2, 4] { gap.add(\.breaks, on: Calendar.current.date(byAdding: .day, value: -i, to: now)!) }
        XCTAssertEqual(gap.breakStreak(now: now), 2)
    }

    func testTotalsSurvivePruningAndOldSaves() throws {
        var diary = Diary()
        let now = Date()
        for i in 0..<20 { diary.add(\.plays, on: Calendar.current.date(byAdding: .day, value: -19 + i, to: now)!) }
        XCTAssertLessThanOrEqual(diary.days.count, Diary.keepDays)
        XCTAssertEqual(diary.totals.plays, 20, "toplam silinen günleri de sayar")

        // eski sürümün kaydı: yeni alanlar ve toplam yok
        let d = scratchDefaults("old")
        let old = #"{"2026-12-16":{"plays":3,"meals":2,"treats":0,"pets":1,"sleep":120,"tricks":0,"commands":0,"dances":0,"greets":0,"breaks":1,"photos":0,"learned":0}}"#
        d.set(Data(old.utf8), forKey: "diary")
        let loaded = Diary.load(from: d)
        XCTAssertEqual(loaded.days["2026-12-16"]?.plays, 3)
        XCTAssertEqual(loaded.days["2026-12-16"]?.found, 0)
        XCTAssertEqual(loaded.totals.plays, 3)
        XCTAssertEqual(loaded.totals.breaks, 1)
        var l2 = loaded
        l2.add(\.found)
        l2.save(to: d)
        XCTAssertEqual(Diary.load(from: d).totals.found, 1)
    }

    #if canImport(AppKit)  // yalnızca Mac
    func testBadgeMenuShowsEarnedAndLocked() {
        var diary = Diary()
        diary.add(\.treats)
        var b = Badges()
        _ = b.check(diary)
        let m = BadgeMenu().menu(b, diary: diary)
        let titles = m.items.map(\.title)
        XCTAssertTrue(titles.first?.hasPrefix("🍪 İlk ödül") ?? false)
        XCTAssertTrue(titles.contains("Kilitli"))
        XCTAssertTrue(titles.contains { $0.contains("Yüz oyun") && $0.contains("(0/100)") })
    }
    #endif

    // MARK: Yatak ve kap

    func testPixelFontTurkishAndWidth() {
        let k = PixelFont.pixels("Karamel")
        XCTAssertEqual(k.width, 7 * 4 - 1 + 2, "M iki piksel daha geniş")
        let s = PixelFont.pixels("Şişkin")
        XCTAssertTrue(s.points.contains { $0.1 == 5 }, "Ş'nin altında çengel")
        XCTAssertTrue(s.points.contains { $0.1 == -1 }, "İ'nin noktası")
        XCTAssertLessThanOrEqual(PixelFont.pixels("Çok uzun bir köpek adı", maxWidth: 56).width, 56)
    }

    #if canImport(AppKit)  // yalnızca Mac
    func testBedAndBowlStylesKeepSizeAndDiffer() {
        let plain = BedArt.images(BedStyle())
        let named = BedArt.images(BedStyle(color: .pink, pattern: .bones, name: "Karamel"))
        XCTAssertEqual(plain.back.size, BedArt.size)
        XCTAssertEqual(named.front.size, BedArt.size)
        XCTAssertNotEqual(plain.front.tiffRepresentation, named.front.tiffRepresentation)
        XCTAssertNotEqual(plain.back.tiffRepresentation, named.back.tiffRepresentation)
        for m in BowlMark.allCases {
            XCTAssertEqual(BowlArt.image(2, style: BowlStyle(color: .green, mark: m)).size, BowlArt.size)
        }
        XCTAssertNotEqual(BowlArt.image(3, style: BowlStyle()).tiffRepresentation,
                          BowlArt.image(3, style: BowlStyle(color: .blue)).tiffRepresentation)
    }
    #endif

    #if canImport(AppKit)  // yalnızca Mac
    func testFurniturePrefsSaved() {
        let d = scratchDefaults("furn")
        let p = Prefs(defaults: d)
        XCTAssertEqual(p.bedStyle, BedStyle(color: .blue, pattern: .plain, name: Prefs.defaultName))
        p.bedColor = .green; p.bedPattern = .dots; p.bedName = false; p.bowlColor = .purple; p.bowlMark = .heart
        let q = Prefs(defaults: d)
        XCTAssertEqual(q.bedStyle, BedStyle(color: .green, pattern: .dots, name: nil))
        XCTAssertEqual(q.bowlStyle, BowlStyle(color: .purple, mark: .heart))
    }
    #endif
}
