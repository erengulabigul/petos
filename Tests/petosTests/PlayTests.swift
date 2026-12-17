import XCTest
@testable import petos

final class UpdaterTests: XCTestCase {
    #if canImport(AppKit)  // yalnızca Mac (güncelleyici)
    func testVersionCompare() {
        XCTAssertTrue(Updater.isNewer("1.2.0", than: "1.1.0"))
        XCTAssertTrue(Updater.isNewer("v1.10", than: "1.9.9"))
        XCTAssertTrue(Updater.isNewer("2", than: "1.99"))
        XCTAssertFalse(Updater.isNewer("1.2.0", than: "1.2"))
        XCTAssertFalse(Updater.isNewer("1.1.9", than: "1.2.0"))
        XCTAssertFalse(Updater.isNewer("v1.2.0", than: "1.2.0"))
    }
    #endif

    #if canImport(AppKit)  // yalnızca Mac (güncelleyici)
    func testParseRelease() throws {
        let json = """
        {"tag_name": "v1.2.0", "body": "Yenilikler",
         "assets": [{"name": "petos.dmg", "browser_download_url": "https://example.com/petos.dmg"},
                    {"name": "petos.zip", "browser_download_url": "https://example.com/petos.zip"}]}
        """
        let r = try XCTUnwrap(Updater.parse(Data(json.utf8)))
        XCTAssertEqual(r.version, "1.2.0")
        XCTAssertEqual(r.zipURL.absoluteString, "https://example.com/petos.zip")
        XCTAssertEqual(r.notes, "Yenilikler")
        XCTAssertNil(Updater.parse(Data(#"{"tag_name": "v1.2.0", "assets": []}"#.utf8)), "zip yoksa sürüm yok sayılır")
        XCTAssertNil(Updater.parse(Data("bozuk".utf8)))
    }
    #endif
}

final class LearningTests: XCTestCase {
    func testRewardRaisesLevelUpToMax() {
        var l = Learning()
        XCTAssertNil(l.favorite)
        for _ in 0..<(Learning.maxLevel + 2) { l.reward(.roll) }
        XCTAssertEqual(l.level(.roll), Learning.maxLevel)
        XCTAssertFalse(l.reward(.roll))
        l.reward(.yawn)
        XCTAssertEqual(l.favorite?.0, .roll)
        XCTAssertGreaterThan(l.weight(.roll), l.weight(.scratch))
    }

    func testSaveAndLoad() {
        let d = scratchDefaults("play")
        var l = Learning()
        l.reward(.tailChase)
        l.save(to: d)
        XCTAssertEqual(Learning.load(from: d), l)
    }
}

/// Oyuncaklar, komutlar ve ödül: köpeği sahte dünyada çalıştırır
final class PlayTests: XCTestCase {
    var world: World!
    var dog: Dog!
    var toys: [Toy] = []
    var cursor = CGPoint(x: 900, y: 700)

    override func setUp() {
        Dog.hourOverride = 12
        world = World()
        world.load(screens: [WorldTests.screen], windows: [], primaryHeight: 900)
        dog = Dog(world: world)
        toys = ToyKind.allCases.map { Toy($0, world: world) }
        dog.toys = toys
        for t in toys { t.onThrown = { [unowned self] in dog.toyThrown($0) } }
        dog.cursor = { [unowned self] in cursor }
        dog.x = 200
        dog.y = 860
        dog.fall()
        run(seconds: 1)
        // rastgelelik testleri bozmasın: uyanık, numara yapmamış, yerde bekliyor
        if dog.state != .airborne { dog.state = .idle; dog.timer = 1 }
        dog.lastTrick = nil
    }

    override func tearDown() { Dog.hourOverride = 12 }

    func toy(_ k: ToyKind) -> Toy { toys.first { $0.kind == k }! }

    /// until doğru olunca durur; doğru olduysa true
    @discardableResult
    private func run(seconds: Double, until: (() -> Bool)? = nil) -> Bool {
        for _ in 0..<Int(seconds * 60) {
            for t in toys { t.update(1.0 / 60) }
            dog.update(1.0 / 60)
            if until?() == true { return true }
        }
        return false
    }

    func testFetchesBoneChewsThenBuriesOrDropsIt() {
        let bone = toy(.bone)
        bone.throwFrom(CGPoint(x: 500, y: 800), velocity: .zero)
        XCTAssertTrue(run(seconds: 30) { self.dog.state == .chewing }, "kemiği alıp kemirmeliydi")
        XCTAssertTrue(bone.carried)
        dog.chewLeft = 0
        XCTAssertTrue(run(seconds: 10) { !bone.carried }, "kemirmeyi bitirince bırakmalı ya da gömmeli")
        if bone.buried {
            XCTAssertLessThan(dog.digUpAt, .infinity, "gömdüğü kemiği sonra hatırlamalı")
            // hatırlama zamanı geldi: gidip çıkarır
            dog.digUpAt = 0
            XCTAssertTrue(run(seconds: 120) { !bone.buried }, "gömdüğü kemiği çıkarmalıydı")
        }
    }

    func testTakesFoxToBedAtNight() {
        Dog.hourOverride = 23
        dog.bedRect = { CGRect(x: 1000, y: 820, width: 80, height: 40) }
        let fox = toy(.fox)
        fox.throwFrom(CGPoint(x: 600, y: 800), velocity: .zero)
        dog.timer = 0
        XCTAssertTrue(run(seconds: 180) { self.dog.state == .inBed }, "gece yatağına gitmeliydi")
        XCTAssertTrue(fox.carried, "tilkisini yatağa götürmeliydi")
        XCTAssertTrue(dog.cuddling)
        XCTAssertEqual(dog.carry, .none, "sarılırken ağzı boş çizilir")
    }

    func testCuddlesFoxAndKeepsIt() {
        let fox = toy(.fox)
        fox.exists = true
        fox.carried = true
        dog.carryTime = 30
        dog.lieDown(cuddle: true, for: 5)
        XCTAssertEqual(dog.state, .lying)
        XCTAssertTrue(dog.cuddling)
        run(seconds: 3)
        XCTAssertEqual(dog.carryTime, 30, "sarılırken taşıma süresi azalmaz")
        XCTAssertNotNil(dog.carriedToyRect())
        XCTAssertTrue(run(seconds: 3) { self.dog.state != .lying })
        XCTAssertFalse(dog.cuddling)
        XCTAssertTrue(fox.carried, "kalkınca tilki hâlâ ağzında")
    }

    func testComeCommandWalksToCursor() {
        cursor = CGPoint(x: 1100, y: 700)
        dog.command(.come)
        XCTAssertTrue(run(seconds: 30) { self.dog.goal == nil && self.dog.state == .sitting }, "gelip oturmalıydı")
        XCTAssertLessThan(abs(dog.x - cursor.x), 80)
    }

    func testStayCommandKeepsHimInPlace() {
        dog.command(.stay)
        let x0 = dog.x
        run(seconds: 30)
        XCTAssertEqual(dog.x, x0, accuracy: 1, "beklerken yerinden ayrılmamalı")
        // bekle süresinde atılan topa gitmez
        toy(.ball).throwFrom(CGPoint(x: 600, y: 800), velocity: .zero)
        XCTAssertNil(dog.goal)
    }

    func testSitAndLieCommands() {
        dog.command(.sit)
        XCTAssertEqual(dog.state, .sitting)
        dog.command(.lie)
        XCTAssertEqual(dog.state, .lying)
        guard case .lie = dog.frame else { return XCTFail("yatma karesi bekleniyordu") }
    }

    func testTreatAfterTrickTeachesIt() {
        dog.startTrick(.roll)
        run(seconds: 1)
        dog.treatGiven()
        toy(.treat).throwFrom(CGPoint(x: dog.x + 60, y: 800), velocity: .zero)
        XCTAssertTrue(run(seconds: 20) { self.dog.learning.level(.roll) == 1 }, "ödülü yiyince numarayı öğrenmeliydi")
        XCTAssertFalse(toy(.treat).exists, "ödül yendi")
    }

    func testTreatWithoutTrickTeachesNothing() {
        let before = dog.needs.hunger
        dog.treatGiven()
        toy(.treat).throwFrom(CGPoint(x: dog.x + 60, y: 800), velocity: .zero)
        XCTAssertTrue(run(seconds: 20) { !self.toy(.treat).exists })
        XCTAssertEqual(dog.state, .snacking)
        run(seconds: 2)
        XCTAssertNil(dog.learning.favorite)
        XCTAssertLessThanOrEqual(dog.needs.hunger, before)
    }

    func testHardTugMakesHimLetGo() {
        let rope = toy(.rope)
        rope.exists = true
        rope.carried = true
        dog.carryTime = 30
        dog.state = .idle
        XCTAssertTrue(dog.startTug(cursor: dog.mouth))
        XCTAssertEqual(dog.state, .tugging)
        let won = run(seconds: 10) {
            self.dog.tugMove(to: CGPoint(x: self.dog.mouth.x + 220, y: self.dog.mouth.y))
            return self.dog.tugUserWon
        }
        XCTAssertTrue(won, "çok sert çekilince bırakmalı")
        XCTAssertFalse(rope.carried)
        XCTAssertTrue(rope.held, "halat artık imleçte")
    }

    func testGentleTugDogWins() {
        let rope = toy(.rope)
        rope.exists = true
        rope.carried = true
        dog.state = .idle
        XCTAssertTrue(dog.startTug(cursor: dog.mouth))
        let done = run(seconds: 15) {
            self.dog.tugMove(to: CGPoint(x: self.dog.mouth.x + 40, y: self.dog.mouth.y))
            return self.dog.state != .tugging
        }
        XCTAssertTrue(done)
        XCTAssertTrue(rope.carried, "hafif çekişte Karamel kazanır")
    }

    // MARK: - Pencereler

    private func standOnWindow() -> CGRect {
        let f = CGRect(x: 500, y: 400, width: 400, height: 300)
        world.load(screens: [WorldTests.screen], windows: [WindowInfo(id: 999_001, frame: f)], primaryHeight: 900)
        dog.x = 700
        dog.y = 380
        dog.fall()
        XCTAssertTrue(run(seconds: 3) { self.dog.platformID == 999_001 }, "pencerenin üstüne konmalıydı")
        return f
    }

    func testHangsFromWindowEdgeThenClimbsBack() {
        let f = standOnWindow()
        dog.plan = .hang(window: 999_001, side: 1)
        dog.arrived()
        XCTAssertEqual(dog.state, .climbing)
        XCTAssertEqual(dog.x, f.maxX)
        let y0 = dog.y
        run(seconds: 2)
        XCTAssertEqual(dog.state, .climbing, "bir süre sarkmalı")
        XCTAssertEqual(dog.y, y0, accuracy: 0.5)
        XCTAssertTrue(run(seconds: 15) { self.dog.platformID == 999_001 }, "sonra geri tırmanmalı")
    }

    func testJumpsWhenWindowCloses() {
        _ = standOnWindow()
        dog.state = .sitting
        dog.timer = 10
        world.load(screens: [WorldTests.screen], windows: [], primaryHeight: 900)
        dog.update(1.0 / 60)
        XCTAssertEqual(dog.state, .airborne)
        XCTAssertLessThan(dog.vy, 0, "pencere kapanınca ürküp zıplamalı")
        XCTAssertTrue(run(seconds: 5) { self.dog.platformID.map(World.isGround) == true }, "yere inmeli")
    }
}
