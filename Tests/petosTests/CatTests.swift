import XCTest
#if canImport(AppKit)
import AppKit
#endif
@testable import petos

/// Reçel: uyur, güneşlenir, sevilir (fazlası pati), Karamel yaklaşınca tıslar
final class CatTests: XCTestCase {
    var world: World!
    var dog: Dog!
    var cat: Cat!
    var sounds: [BarkKind] = []
    var pets = 0
    let win = CGRect(x: 400, y: 640, width: 500, height: 200)

    override func setUp() {
        Dog.hourOverride = 12
        world = World()
        world.load(screens: [WorldTests.screen], windows: [], primaryHeight: 900)
        dog = Dog(world: world)
        dog.x = 200; dog.y = 860
        dog.fall()
        cat = Cat(world: world)
        cat.dog = dog
        cat.dice = { 0.99 }
        cat.onSound = { [unowned self] in sounds.append($0) }
        cat.onPetted = { [unowned self] in pets += 1 }
        cat.x = 700; cat.y = 860
        cat.fall()
        run(1)
        dog.state = .idle; dog.timer = 100; dog.goal = nil
        cat.state = .sleeping; cat.timer = 100
        sounds = []
    }

    override func tearDown() { Dog.hourOverride = 12 }

    @discardableResult
    private func run(_ seconds: Double, until: (() -> Bool)? = nil) -> Bool {
        for _ in 0..<Int(seconds * 60) {
            dog.update(1.0 / 60)
            cat.update(1.0 / 60)
            if until?() == true { return true }
        }
        return false
    }

    func testLandsOnGround() {
        XCTAssertEqual(cat.platformID, WorldTests.screen.groundID)
        XCTAssertEqual(cat.y, 860)
    }

    func testHissesWhenDogWalksIntoSleepingCat() {
        dog.walk(to: 690, run: false)
        XCTAssertTrue(run(20) { self.cat.state == .hissing }, "Karamel yaklaşınca tıslar")
        XCTAssertEqual(sounds.last, .hiss)
        XCTAssertEqual(dog.diary.log().catHisses, 1)
        XCTAssertEqual(cat.facing, -1, "Karamel'e döner")
        // Karamel geri çekilir
        XCTAssertEqual(dog.state, .walking)
        XCTAssertLessThan(dog.walkTarget, dog.x)
        // tıslama biter, yeniden dinlenir (uyuyorduysa ekmek pozunda)
        run(2.5)
        XCTAssertTrue([.loafing, .swatting].contains(cat.state))
    }

    func testDoesNotHissInQuietMode() {
        dog.focusing = true
        dog.walk(to: 690, run: false)
        run(15)
        XCTAssertNotEqual(cat.state, .hissing)
        XCTAssertEqual(dog.diary.log().catHisses, 0)
    }

    func testHissCooldown() {
        cat.hiss(at: dog)
        let first = cat.lastHiss
        run(2)
        dog.x = cat.x - 30; dog.state = .walking; dog.walkTarget = cat.x - 30
        run(1)
        XCTAssertEqual(cat.lastHiss, first, "hemen tekrar tıslamaz")
    }

    func testPettingPurrsThenSwats() {
        cat.state = .sitting; cat.timer = 100
        cat.pet()
        XCTAssertEqual(cat.state, .petted)
        XCTAssertEqual(pets, 1)
        XCTAssertTrue(sounds.contains(.purr))
        if case .purr = cat.frame {} else { XCTFail("gözleri kapalı mırlar") }
        // sevmeye devam: sabrı tükenince pati atar
        var swatted = false
        for _ in 0..<12 {
            run(0.8)
            cat.pet()
            if cat.state == .swatting { swatted = true; break }
        }
        XCTAssertTrue(swatted)
        XCTAssertEqual(pets, 1, "aynı sevme bir kez sayılır")
        XCTAssertEqual(sounds.last, .hiss)
    }

    func testPettingStopsWhenCursorLeaves() {
        cat.state = .sitting; cat.timer = 100
        cat.pet()
        run(2)
        XCTAssertEqual(cat.state, .loafing)
    }

    func testPokeSleepingCat() {
        cat.poke()
        XCTAssertEqual(cat.state, .loafing)
        XCTAssertEqual(sounds, [.mew])
        XCTAssertNotNil(cat.speech)
    }

    func testPokeAwakeCatMeows() {
        cat.state = .sitting; cat.timer = 100
        cat.poke()
        XCTAssertEqual(sounds, [.meow])
    }

    func testDragAndDropLandsOnFeet() {
        cat.grab()
        XCTAssertEqual(cat.state, .held)
        cat.hold(at: CGPoint(x: 500, y: 500))
        cat.release(velocity: CGVector(dx: 100, dy: 0))
        XCTAssertTrue(run(3) { self.cat.platformID != nil })
        XCTAssertEqual(cat.y, 860)
    }

    func testJumpsOntoWindowToSunbathe() {
        world.load(screens: [WorldTests.screen], windows: [WindowInfo(id: 9, frame: win)], primaryHeight: 900)
        cat.state = .idle
        XCTAssertTrue(cat.planSunbath(from: cat.currentSegment()!))
        XCTAssertTrue(run(15) { self.cat.platformID == 9 })
        XCTAssertTrue(cat.sunning)
        XCTAssertEqual(cat.y, win.minY)
        // pencere kayarsa onunla gider
        let x0 = cat.x
        run(0.2)
        world.load(screens: [WorldTests.screen], windows: [WindowInfo(id: 9, frame: win.offsetBy(dx: 40, dy: 0))],
                   primaryHeight: 900)
        run(0.1)
        XCTAssertEqual(cat.x, x0 + 40, accuracy: 1)
    }

    func testFallsWhenWindowCloses() {
        world.load(screens: [WorldTests.screen], windows: [WindowInfo(id: 9, frame: win)], primaryHeight: 900)
        cat.x = 600; cat.y = 600; cat.fall()
        XCTAssertTrue(run(2) { self.cat.platformID == 9 })
        world.load(screens: [WorldTests.screen], windows: [], primaryHeight: 900)
        XCTAssertTrue(run(3) { self.cat.platformID == WorldTests.screen.groundID })
        XCTAssertFalse(cat.sunning)
    }

    func testCurlsUpNextToSleepingDog() {
        dog.state = .sleeping; dog.timer = 100
        cat.state = .idle
        XCTAssertTrue(cat.goToDog(cat.currentSegment()!))
        XCTAssertTrue(run(30) { self.cat.state == .sleeping })
        XCTAssertEqual(abs(cat.x - dog.x), 82, accuracy: 2)
        XCTAssertEqual(cat.facing, -1, "Karamel'e dönük")
    }

    func testDogVisitsCat() {
        dog.catSpot = { [unowned self] in
            Dog.CatSpot(x: cat.x, y: cat.y, platformID: cat.platformID, resting: true)
        }
        XCTAssertTrue(dog.visitCat(dog.catSpot!()!, seg: dog.currentSegment()!))
        XCTAssertEqual(dog.state, .walking)
        XCTAssertEqual(dog.walkTarget, cat.x - 40)
        XCTAssertNotNil(dog.speech)
    }

    func testDiaryAndBadge() {
        var l = DayLog()
        l.catPets = 3; l.catHisses = 2
        let lines = Diary.lines(l)
        XCTAssertTrue(lines.contains { $0.contains("Reçel'i 3 kez sevdin") })
        XCTAssertTrue(lines.contains { $0.contains("Reçel bana 2 kez tısladı") })
        XCTAssertTrue(BadgeBook.all.contains { $0.id == "catPets10" })
        // eski kayıtlarda yoksa 0
        let old = try! JSONDecoder().decode(DayLog.self, from: Data(#"{"pets": 2}"#.utf8))
        XCTAssertEqual(old.catPets, 0)
    }

    func testCatSoundsAreSynthesized() {
        let all = Dictionary(uniqueKeysWithValues: SoundBank.allSounds().map { ($0.0, $0.1) })
        for k in [BarkKind.meow, .mew, .purr, .hiss] {
            let s = all[k]!
            XCTAssertFalse(s.isEmpty)
            XCTAssertFalse(s.contains { $0.isNaN })
            XCTAssertGreaterThan(s.map { abs($0) }.max()!, 0.1)
        }
    }

    func testAllFramesRender() {
        let frames: [CatFrame] = [.stand(0), .blink, .walk(3), .sit(1), .loaf(0), .sleep(1), .groom(1), .hiss,
                                  .swat(0), .stretch, .yawn, .purr(1), .jump, .held]
        for f in frames {
            let img = CatArt.image(f)
            XCTAssertEqual(img.size, Sprites.imageSize)
        }
    }
}

/// Reçel'in bakımı: mama kabı, minder, Karamel'in yatağını kapma, lazer, tarama, ödül, tasma
final class CatCareTests: XCTestCase {
    var world: World!
    var dog: Dog!
    var cat: Cat!
    var sounds: [BarkKind] = []
    var diary: [WritableKeyPath<DayLog, Int>] = []
    var food = 3
    var bedChanges = 0
    let bowlR = CGRect(x: 900, y: 838, width: 40, height: 22)
    let bedR = CGRect(x: 1050, y: 816, width: 104, height: 44)
    let dogBedR = CGRect(x: 300, y: 804, width: 148, height: 56)

    override func setUp() {
        Dog.hourOverride = 12
        world = World()
        world.load(screens: [WorldTests.screen], windows: [], primaryHeight: 900)
        dog = Dog(world: world)
        dog.x = 120; dog.y = 860
        dog.fall()
        cat = Cat(world: world)
        cat.dog = dog
        cat.dice = { 0.99 }
        cat.onSound = { [unowned self] in sounds.append($0) }
        cat.onDiary = { [unowned self] in diary.append($0) }
        cat.bowlRect = { [unowned self] in bowlR }
        cat.bowlFood = { [unowned self] in food }
        cat.eatFood = { [unowned self] in food = max(0, food - 1) }
        cat.bedRect = { [unowned self] in bedR }
        cat.dogBedRect = { [unowned self] in dog.state == .inBed ? nil : dogBedR }
        cat.onBedChange = { [unowned self] in bedChanges += 1 }
        dog.bedRect = { [unowned self] in dogBedR }
        dog.catInBed = { [unowned self] in cat.inBed == .dog }
        dog.onClaimBed = { [unowned self] in cat.dogClaimsBed() }
        cat.x = 700; cat.y = 860
        cat.fall()
        run(1)
        dog.state = .idle; dog.timer = 100; dog.goal = nil
        cat.state = .sitting; cat.timer = 100
        sounds = []
    }

    override func tearDown() { Dog.hourOverride = 12 }

    @discardableResult
    private func run(_ seconds: Double, until: (() -> Bool)? = nil) -> Bool {
        for _ in 0..<Int(seconds * 60) {
            dog.update(1.0 / 60)
            cat.update(1.0 / 60)
            if until?() == true { return true }
        }
        return false
    }

    func testHungryCatEatsFromBowl() {
        cat.needs.hunger = 0.9
        cat.timer = 0
        XCTAssertTrue(run(30) { self.cat.state == .eating }, "acıkınca kabına gider")
        run(0.1)
        XCTAssertEqual(cat.x, bowlR.midX - cat.facing * Cat.eatOffset, accuracy: 1)
        XCTAssertEqual(cat.facing, 1, "kaba döner")
        XCTAssertTrue(run(10) { self.cat.state == .grooming }, "yedikten sonra yalanır")
        XCTAssertLessThan(cat.needs.hunger, 0.5)
        XCTAssertLessThan(food, 3)
        XCTAssertTrue(diary.contains(\.catMeals))
    }

    func testEmptyBowlThenFill() {
        food = 0
        cat.needs.hunger = 0.9
        cat.timer = 0
        // kaba varır, boş olduğunu görür: söylenir ve yanında oturur
        XCTAssertTrue(run(30) { self.cat.goal == nil && self.cat.state == .sitting && self.cat.bowlCooldown > 0 })
        XCTAssertEqual(cat.state, .sitting)
        XCTAssertEqual(sounds.last, .meow)
        XCTAssertGreaterThan(cat.bowlCooldown, 0)
        food = 3
        cat.bowlFilled()
        XCTAssertTrue(run(10) { self.cat.state == .eating }, "doldurunca gelip yer")
    }

    func testFullCatIgnoresFilledBowl() {
        cat.needs.hunger = 0.1
        cat.bowlFilled()
        XCTAssertNil(cat.goal)
        XCTAssertNotNil(cat.speech)
    }

    func testSleepyCatCurlsUpInOwnBed() {
        cat.dice = { 0.1 }      // uyku seçilir, minderine gider
        cat.timer = 0
        XCTAssertTrue(run(40) { self.cat.state == .inBed }, "minderine kıvrılır")
        XCTAssertEqual(cat.inBed, .own)
        XCTAssertEqual(cat.x, bedR.midX, accuracy: 0.5)
        XCTAssertEqual(cat.y, bedR.minY + CatBedArt.surfaceY, accuracy: 0.5)
        XCTAssertGreaterThan(bedChanges, 0)
        XCTAssertTrue(cat.asleep)
        // tıklayınca uyanır ama yatakta kalır
        cat.poke()
        XCTAssertEqual(cat.state, .inBed)
        XCTAssertFalse(cat.asleep)
        // süresi bitince atlayıp iner
        cat.timer = 0
        cat.dice = { 0.99 }
        XCTAssertTrue(run(5) { self.cat.state != .inBed })
        XCTAssertNil(cat.inBed)
        XCTAssertTrue(run(5) { self.cat.platformID == WorldTests.screen.groundID })
    }

    func testBedFollowsWhenMovedAndLeavesWhenHidden() {
        cat.enterBed(.own)
        var r = bedR
        cat.bedRect = { r }
        r.origin.x += 200
        run(0.2)
        XCTAssertEqual(cat.x, r.midX, accuracy: 0.5)
        cat.bedRect = { nil }
        run(0.2)
        XCTAssertNil(cat.inBed)
        XCTAssertNotEqual(cat.state, .inBed)
    }

    func testCatStealsDogBedAndDogComplains() {
        XCTAssertTrue(cat.go(.bed(.dog), from: cat.currentSegment()!))
        XCTAssertTrue(run(40) { self.cat.inBed == .dog }, "Karamel'in yatağına kurulur")
        XCTAssertTrue(diary.contains(\.catBedSteals))
        // Karamel yatağına girmek ister: giremez, söylenir; Reçel (zar 0.99) söylenip iner
        dog.enterBed()
        XCTAssertNotEqual(dog.state, .inBed)
        XCTAssertNotNil(dog.speech)
        XCTAssertGreaterThan(dog.catBedUntil, 0)
        XCTAssertNil(cat.inBed, "Reçel yatağı bırakır")
        // inince Karamel yatabilir
        run(3)
        dog.enterBed()
        XCTAssertEqual(dog.state, .inBed)
    }

    func testCatKeepsDogBedSometimes() {
        cat.enterBed(.dog)
        cat.dice = { 0.1 }
        dog.enterBed()
        XCTAssertEqual(cat.inBed, .dog, "tıslayıp yatakta kalır")
        XCTAssertEqual(sounds.last, .hiss)
        XCTAssertNotEqual(dog.state, .inBed)
    }

    func testChasesLaserAndGetsBored() {
        var dot = CGPoint(x: 1200, y: 830)
        var pounces = 0
        cat.laserPoint = { dot }
        cat.onLaserPounce = { _ in pounces += 1 }
        cat.laserStarted()
        XCTAssertTrue(run(3) { self.cat.goal == .laser }, "lazeri görünce kovalar")
        XCTAssertTrue(cat.running)
        XCTAssertTrue(run(15) { pounces > 0 }, "noktaya atlar")
        XCTAssertLessThan(abs(cat.x - dot.x), 60)
        // nokta kaçar: yine kovalar
        dot.x = 500
        XCTAssertTrue(run(15) { pounces > 1 })
        // uzun süre oynayınca sıkılır
        cat.laserSince = cat.clock - 100
        XCTAssertTrue(run(15) { self.cat.state == .loafing })
        XCTAssertGreaterThan(cat.laserRestUntil, cat.clock)
        // lazer kapanınca kovalamayı bırakır
        cat.laserRestUntil = -100
        cat.laserPoint = { nil }
        cat.state = .idle; cat.timer = 0
        run(2)
        XCTAssertNotEqual(cat.goal, .laser)
    }

    func testBrushing() {
        cat.startBrush()
        XCTAssertEqual(cat.state, .brushed)
        XCTAssertEqual(sounds.last, .purr)
        XCTAssertTrue(run(2) { !self.cat.tufts.isEmpty }, "tüyler uçuşur")
        XCTAssertTrue(run(5) { self.cat.state == .loafing })
        XCTAssertEqual(diary.filter { $0 == \.catBrushes }.count, 1)
    }

    func testBrushWhileInBedHopsOutFirst() {
        cat.enterBed(.own)
        cat.startBrush()
        XCTAssertNil(cat.inBed)
        XCTAssertTrue(run(5) { self.cat.state == .brushed }, "inince taranır")
    }

    func testTreat() {
        cat.needs.hunger = 0.5
        cat.giveTreat()
        XCTAssertEqual(cat.state, .eating)
        XCTAssertTrue(cat.eatingTreat)
        XCTAssertGreaterThan(cat.treatLeft, 0.9)
        XCTAssertTrue(run(5) { self.cat.state == .grooming })
        XCTAssertLessThan(cat.needs.hunger, 0.5)
        XCTAssertTrue(diary.contains(\.catTreats))
        XCTAssertEqual(cat.treatLeft, 0)
    }

    func testNeedsPersistAndCatchUp() {
        let d = UserDefaults(suiteName: "petos-cat-needs-test")!
        defer { d.removePersistentDomain(forName: "petos-cat-needs-test") }
        var n = CatNeeds()
        n.hunger = 0.2
        let t0 = Date()
        n.save(to: d, now: t0)
        let later = CatNeeds.load(from: d, now: t0.addingTimeInterval(3000))
        XCTAssertEqual(later.hunger, 0.2 + 3000 * CatNeeds.hungerPerSecond, accuracy: 0.001)
        XCTAssertEqual(CatNeeds.load(from: d, now: t0.addingTimeInterval(1e6)).hunger, 1)
    }

    func testMoodAndFurChangeWithCare() {
        var n = CatNeeds()
        n.mood = 0.5; n.mess = 0.5
        n.advance(600)
        XCTAssertLessThan(n.mood, 0.5, "ilgilenilmezse keyfi kaçar")
        XCTAssertGreaterThan(n.mess, 0.5, "tüyleri zamanla dağılır")
        cat.needs.mood = 0.2; cat.needs.mess = 0.8
        XCTAssertTrue(cat.needs.isGrumpy)
        XCTAssertEqual(cat.needs.messLevel, 2)
        cat.startBrush()
        run(5)
        XCTAssertLessThan(cat.needs.mess, 0.3, "tarayınca tüyleri düzelir")
        XCTAssertGreaterThan(cat.needs.mood, 0.3)
        let m = cat.needs.mood
        cat.state = .sitting; cat.timer = 100
        cat.giveTreat()
        run(4)
        XCTAssertGreaterThan(cat.needs.mood, m, "balık keyif verir")
    }

    func testGrumpyCatAsksForAttention() {
        cat.needs.mood = 0.1
        cat.dice = { 0.1 }
        cat.bedRect = { nil }
        cat.timer = 0
        run(0.2)
        XCTAssertEqual(cat.state, .sitting)
        XCTAssertEqual(sounds.last, .meow)
        XCTAssertNotNil(cat.speech)
        // hemen tekrar söylenmez
        let said = cat.lastNag
        cat.timer = 0
        run(0.2)
        XCTAssertEqual(cat.lastNag, said)
    }

    func testMoodAndFurPersist() {
        let d = UserDefaults(suiteName: "petos-cat-mood-test")!
        defer { d.removePersistentDomain(forName: "petos-cat-mood-test") }
        var n = CatNeeds()
        n.mood = 0.9; n.mess = 0.1
        let t0 = Date()
        n.save(to: d, now: t0)
        let back = CatNeeds.load(from: d, now: t0)
        XCTAssertEqual(back.mood, 0.9, accuracy: 0.001)
        XCTAssertEqual(back.mess, 0.1, accuracy: 0.001)
        let days = CatNeeds.load(from: d, now: t0.addingTimeInterval(3 * 86400))
        XCTAssertEqual(days.mood, CatNeeds.offlineMoodFloor, accuracy: 0.001, "kapalıyken keyfi en fazla tabana iner")
        XCTAssertEqual(days.mess, 1)
    }

    func testMattedFurRenders() {
        for lvl in 0...2 {
            CatArt.mess = lvl
            XCTAssertEqual(CatArt.image(.stand(0)).size, Sprites.imageSize)
            XCTAssertEqual(CatArt.image(.sleep(1)).size, Sprites.imageSize)
        }
        CatArt.mess = 0
    }

    func testCatHomeArtAndCollarRender() {
        XCTAssertEqual(CatBedArt.back.size, CatBedArt.size)
        XCTAssertEqual(CatBedArt.front.size, CatBedArt.size)
        for f in 0...3 { XCTAssertEqual(CatBowlArt.image(f).size, CatBowlArt.size) }
        XCTAssertEqual(CatBowlArt.front.size, CatBowlArt.size)
        for c in [WearColor.pink, nil] {
            CatArt.collar = c
            for f: CatFrame in [.stand(0), .walk(3), .sit(1), .eat(0), .eat(1), .sleep(0), .loaf(0)] {
                XCTAssertEqual(CatArt.image(f).size, Sprites.imageSize)
            }
        }
        CatArt.collar = nil
    }
}
