import XCTest
@testable import petos

/// Köpeği sahte bir dünyada saniyelerce çalıştırıp davranışını kontrol eder
final class DogBehaviorTests: XCTestCase {
    var world: World!
    var dog: Dog!
    var barks: [BarkKind] = []
    var food = 0

    override func setUp() {
        Dog.hourOverride = 12   // öğlen: uyku vakti değil
        world = World()
        world.load(screens: [WorldTests.screen], windows: [], primaryHeight: 900)
        dog = Dog(world: world)
        dog.onBark = { [unowned self] in barks.append($0) }
        dog.bowlRect = { CGRect(x: 600, y: 830, width: 52, height: 30) }   // yerde, Dock'un üstünde
        dog.bowlFood = { [unowned self] in food }
        dog.eatFood = { [unowned self] in food = max(0, food - 1) }
        dog.x = 200
        dog.y = 860
        dog.fall()
        barks = []
    }

    private func run(seconds: Double, every: ((Dog) -> Void)? = nil) {
        for _ in 0..<Int(seconds * 60) {
            dog.update(1.0 / 60)
            every?(dog)
        }
    }

    /// Eskiden boş kabın yanında 6 saniyede bir inliyordu
    func testEmptyBowlDoesNotWhineRepeatedly() {
        food = 0
        dog.hunger = 0.95
        dog.lastAttention = 0
        run(seconds: 120)
        let whines = barks.filter { $0 == .whine }.count
        XCTAssertLessThanOrEqual(whines, 2, "acıktım + kap boş: en çok iki inleme")
        XCTAssertNil(dog.speech == "Mamaya ulaşamıyorum..." ? "yanlış mesaj" : nil)
    }

    /// Kap boşken doldurulunca gelip yer
    func testEatsAfterBowlIsFilled() {
        food = 0
        dog.hunger = 0.95
        run(seconds: 30)
        food = 3
        dog.bowlFilled()
        run(seconds: 20)
        XCTAssertLessThan(food, 3, "kap doldurulunca yemeliydi")
        XCTAssertLessThan(dog.hunger, 0.95)
    }

    /// Bir öğün kabı boşaltmaz: dolu kap birkaç öğün yeter
    func testOneMealLeavesFoodInBowl() {
        food = 3
        dog.hunger = 0.75
        run(seconds: 40)
        XCTAssertEqual(food, 2)
        XCTAssertLessThanOrEqual(dog.hunger, Needs.fullAt + 0.01)
    }

    /// Eskiden yanına gelirken her çeyrek saniyede yürüme ile koşma arasında rastgele geçiş yapıyordu
    func testVisitKeepsOneGait() {
        food = 3
        dog.hunger = 0
        run(seconds: 2)   // yere insin
        dog.cursor = { CGPoint(x: 1300, y: 800) }
        dog.setGoal(.visit("Merhaba"))
        var gaits = Set<Bool>()
        run(seconds: 4) { d in if d.state == .walking { gaits.insert(d.running) } }
        XCTAssertEqual(gaits.count, 1)
    }

    /// İki monitör (sol 1x Dock'lu, sağ Retina biraz yukarıda): eskiden sınırın dibinde
    /// sağa sola zıplayıp dakikada birkaç kez ekran değiştiriyordu
    func testTwoMonitorsNoHoppingAtBoundary() {
        let left = ScreenArea(groundID: -1, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), groundY: 990, topY: 30)
        let right = ScreenArea(groundID: -2, frame: CGRect(x: 1920, y: 59, width: 1440, height: 900), groundY: 959, topY: 59)
        world.load(screens: [left, right], windows: [], primaryHeight: 1080)
        dog.bowlRect = { nil }
        dog.cursor = { CGPoint(x: 600, y: 500) }   // imleç solda: ziyaretler sol ekrana
        dog.x = 1800; dog.y = 990; dog.fall()
        var crossings = 0, wasLeft = true, landedNearEdge = 0, prevState = dog.state
        var crossedSinceLanding = false
        for _ in 0..<(60 * 60 * 20) {   // 20 dakika
            dog.update(1.0 / 60)
            let isLeft = dog.x < 1920
            if isLeft != wasLeft { crossings += 1; wasLeft = isLeft; crossedSinceLanding = true }
            if prevState == .airborne, dog.state != .airborne, crossedSinceLanding {
                crossedSinceLanding = false
                if abs(dog.x - 1920) < 100 { landedNearEdge += 1 }
            }
            prevState = dog.state
        }
        XCTAssertGreaterThan(crossings, 0, "öbür ekrana da gitmeli")
        XCTAssertLessThanOrEqual(crossings, 16, "20 dakikada \(crossings) kez ekran değiştirdi")
        XCTAssertEqual(landedNearEdge, 0, "ekran değiştirince sınırın dibine konmamalı")
    }
}
