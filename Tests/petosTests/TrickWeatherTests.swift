import XCTest
#if canImport(AppKit)
import AppKit
#endif
@testable import petos

/// Gösteri numaraları, hazine avı, toplantı modu, gerçek hava durumu
final class TrickWeatherTests: XCTestCase {
    var world: World!
    var dog: Dog!
    var cursor = CGPoint(x: 900, y: 700)

    override func setUp() {
        Dog.hourOverride = 12
        world = World()
        world.load(screens: [WorldTests.screen], windows: [], primaryHeight: 900)
        dog = makeDog()
    }

    override func tearDown() { Dog.hourOverride = 12 }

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

    @discardableResult
    private func run(seconds: Double, until: (() -> Bool)? = nil) -> Bool {
        for _ in 0..<Int(seconds * 60) {
            dog.update(1.0 / 60)
            if until?() == true { return true }
        }
        return false
    }

    // MARK: Numaralar

    func testShowTrickOnCommand() {
        dog.dice = { 0 }
        dog.perform(.highFive)
        XCTAssertEqual(dog.state, .trick)
        XCTAssertEqual(dog.trick, .highFive)
        if case .paw = dog.frame {} else { XCTFail("patisini kaldırır") }
        XCTAssertEqual(dog.diary.log().shows, 1)
        XCTAssertEqual(dog.diary.log().commands, 1)
    }

    func testUnknownTrickConfusesHim() {
        dog.dice = { 0.99 }
        dog.perform(.beg)
        XCTAssertEqual(dog.state, .sitting)
        XCTAssertTrue(dog.speech?.contains("🤔") ?? false)
        XCTAssertEqual(dog.diary.log().shows, 0)
    }

    func testLearnedTrickAlwaysWorks() {
        XCTAssertLessThan(Trick.successChance(level: 0), 0.5)
        for _ in 0..<4 { dog.learning.reward(.bow) }
        XCTAssertEqual(Trick.successChance(level: dog.learning.level(.bow)), 1)
        dog.dice = { 0.999 }
        dog.perform(.bow)
        XCTAssertEqual(dog.state, .trick)
        XCTAssertEqual(dog.trick, .bow)
    }

    func testTreatAfterTrickTeachesIt() {
        dog.dice = { 0 }
        dog.perform(.playDead)
        dog.treatGiven()
        XCTAssertEqual(dog.rewardFor, .playDead)
    }

    func testHighFiveClick() {
        dog.dice = { 0 }
        dog.perform(.highFive)
        run(seconds: 0.5)
        dog.poke()
        XCTAssertTrue(dog.highFived)
        XCTAssertEqual(dog.diary.log().highFives, 1)
        XCTAssertFalse(dog.hearts.isEmpty)
        XCTAssertTrue(dog.speech?.contains("✋") ?? false)
        XCTAssertTrue(run(seconds: 2) { self.dog.state != .trick }, "beşlikten sonra kısa sürede biter")
    }

    func testHighFiveLeftHanging() {
        dog.dice = { 0 }
        dog.perform(.highFive)
        XCTAssertTrue(run(seconds: 5) { self.dog.state != .trick })
        XCTAssertTrue(dog.speech?.contains("🥺") ?? false)
        XCTAssertEqual(dog.diary.log().highFives, 0)
    }

    func testPlayDeadFallsOverAndGetsUp() {
        dog.dice = { 0 }
        dog.perform(.playDead)
        run(seconds: 0.2)
        XCTAssertEqual(dog.bodyRotation, 0)
        XCTAssertEqual(dog.frame, .alert)
        run(seconds: 1.3)
        XCTAssertEqual(dog.bodyRotation, 180)
        XCTAssertEqual(dog.frame, .dead)
        XCTAssertTrue(dog.speech?.contains("😵") ?? false)
        XCTAssertTrue(run(seconds: 4) { self.dog.state != .trick })
        XCTAssertEqual(dog.bodyRotation, 0)
        XCTAssertTrue(dog.speech?.contains("🎉") ?? false)
    }

    func testTrickRequestedInAirHappensOnLanding() {
        dog.dice = { 0 }
        dog.vy = -300
        dog.state = .airborne
        dog.platformID = nil
        dog.perform(.bow)
        XCTAssertEqual(dog.pendingTrick, .bow)
        XCTAssertTrue(run(seconds: 3) { self.dog.state == .trick && self.dog.trick == .bow })
        XCTAssertEqual(dog.diary.log().commands, 1, "komut bir kez sayılır")
        XCTAssertEqual(dog.diary.log().shows, 1)
    }

    func testSpontaneousShowTricksOnlyWhenLearned() {
        // öğrenilmemiş gösteri numaraları kendiliğinden yapılmaz
        var seen: Set<String> = []
        for _ in 0..<3000 {
            dog.state = .idle; dog.goal = nil; dog.timer = 0
            dog.decide()
            if dog.state == .trick { seen.insert("\(dog.trick)") }
        }
        XCTAssertFalse(seen.contains("highFive"))
        for _ in 0..<2 { dog.learning.reward(.highFive) }
        for _ in 0..<3000 {
            dog.state = .idle; dog.goal = nil; dog.timer = 0
            dog.decide()
            if dog.state == .trick { seen.insert("\(dog.trick)") }
        }
        XCTAssertTrue(seen.contains("highFive"), "iyi öğrendiği numarayı kendiliğinden de yapar")
    }

    // MARK: Hazine

    func testTreasureDigFindsSomething() {
        dog.dice = { 0 }
        XCTAssertTrue(dog.startTreasureDig())
        if case .eat = dog.frame {} else { XCTFail("önce koklar") }
        run(seconds: 2)
        if case .dig = dog.frame {} else { XCTFail("sonra kazar") }
        run(seconds: 2)
        let found = try! XCTUnwrap(dog.foundTreasure)
        XCTAssertEqual(found.item.rarity, .common)
        XCTAssertEqual(dog.treasures.kinds, 1)
        XCTAssertEqual(dog.diary.log().treasures, 1)
        XCTAssertEqual(dog.diary.log().newTreasures, 1)
        XCTAssertTrue(dog.speech?.contains(found.item.emoji) ?? false)
        XCTAssertGreaterThan(dog.needs.dirt, 0.05, "kazarken tozlanır")
        XCTAssertTrue(run(seconds: 5) { self.dog.state != .trick })
    }

    func testMenuDigTooSoonOftenFindsNothing() {
        dog.dice = { 0 }
        dog.startTreasureDig(fromMenu: true)
        run(seconds: 6)
        XCTAssertEqual(dog.treasures.counts.values.reduce(0, +), 1)
        dog.dice = { 0.9 }
        dog.state = .idle
        dog.startTreasureDig(fromMenu: true)
        run(seconds: 4)
        XCTAssertEqual(dog.treasures.counts.values.reduce(0, +), 1, "az önce bulduysa çoğu zaman bir şey çıkmaz")
        XCTAssertTrue(dog.speech?.contains("🤷") ?? false)
    }

    func testTreasurePicking() {
        var rolls: [Double] = []
        func roll() -> Double { rolls.removeFirst() }
        rolls = [0.0, 0.0]
        XCTAssertEqual(TreasureBook.pick(box: TreasureBox(), roll: roll).rarity, .common)
        rolls = [0.99, 0.0]
        XCTAssertEqual(TreasureBook.pick(box: TreasureBox(), roll: roll).rarity, .rare)
        rolls = [0.8, 0.0]
        XCTAssertEqual(TreasureBook.pick(box: TreasureBox(), roll: roll).rarity, .uncommon)
        // bulunmamışlar daha olası: ilki bulunduysa aynı zar ikinciye düşer
        var box = TreasureBox()
        box.add("sock")
        rolls = [0.0, 0.1]
        XCTAssertNotEqual(TreasureBook.pick(box: box, roll: roll).id, "sock")
        XCTAssertEqual(Set(TreasureBook.all.map(\.id)).count, TreasureBook.all.count)
    }

    #if canImport(AppKit)  // yalnızca Mac
    func testTreasureBoxSaves() {
        let d = scratchDefaults("treasure")
        var b = TreasureBox()
        XCTAssertTrue(b.add("fossil"))
        XCTAssertFalse(b.add("fossil"))
        b.add("sock")
        b.save(to: d)
        let l = TreasureBox.load(from: d)
        XCTAssertEqual(l.count("fossil"), 2)
        XCTAssertEqual(l.kinds, 2)
        XCTAssertNotNil(l.first["sock"])
        let m = TreasureMenu().menu(l, target: self, dig: #selector(NSObject.copy))
        XCTAssertTrue(m.items.contains { $0.title.contains("Dinozor fosili ×2") })
        XCTAssertTrue(m.items.contains { $0.title.contains("Hazine aramaya") })
    }
    #endif

    // MARK: Toplantı modu

    func testMeetingWithoutBedRetreatsToEdgeAndStaysQuiet() {
        dog.startMeeting()
        XCTAssertTrue(dog.meeting)
        XCTAssertTrue(dog.speech?.contains("🤫") ?? false)
        XCTAssertTrue(run(seconds: 40) { self.dog.state == .sleeping }, "kenara gidip yatar")
        let seg = try! XCTUnwrap(dog.currentSegment())
        XCTAssertLessThan(min(abs(dog.x - (seg.x0 + dog.half)), abs(dog.x - (seg.x1 - dog.half))), 30, "bulunduğu yerin kenarında")
        var barked = false
        dog.onBark = { _ in barked = true }
        dog.notified()
        run(seconds: 120)
        XCTAssertFalse(barked)
        XCTAssertEqual(dog.state, .sleeping, "görüşmede uyanıp gezmez")
        dog.poke()
        XCTAssertTrue(dog.speech?.contains("🤫") ?? false, "görüşmede sessiz olduğunu söyler")
        dog.endMeeting()
        XCTAssertFalse(dog.meeting)
        XCTAssertEqual(dog.state, .trick, "görüşme bitince gerinir")
        XCTAssertEqual(dog.diary.log().meetings, 1)
    }

    func testMeetingGoesToBedAndLeavesAfter() {
        let bed = CGRect(x: 500, y: 804, width: BedArt.size.width, height: BedArt.size.height)
        dog.bedRect = { bed }
        dog.startMeeting()
        XCTAssertTrue(run(seconds: 30) { self.dog.state == .inBed }, "yatağına gider")
        run(seconds: 60)
        XCTAssertEqual(dog.state, .inBed)
        dog.endMeeting()
        XCTAssertNotEqual(dog.state, .inBed, "kendi gittiyse kalkar")
    }

    func testMeetingKeepsHimInBedIfAlreadyThere() {
        let bed = CGRect(x: 500, y: 804, width: BedArt.size.width, height: BedArt.size.height)
        dog.bedRect = { bed }
        dog.enterBed()
        dog.speech = nil
        dog.startMeeting()
        XCTAssertNil(dog.speech, "zaten yatıyorsa bir şey demez")
        dog.endMeeting()
        XCTAssertEqual(dog.state, .inBed, "sahibi yatırdıysa kalkmaz")
    }

    // MARK: Hava durumu

    func testSkyCodes() {
        XCTAssertEqual(Sky(code: 0), .clear)
        XCTAssertEqual(Sky(code: 3), .cloudy)
        XCTAssertEqual(Sky(code: 45), .fog)
        XCTAssertEqual(Sky(code: 53), .drizzle)
        XCTAssertEqual(Sky(code: 63), .rain)
        XCTAssertEqual(Sky(code: 81), .rain)
        XCTAssertEqual(Sky(code: 73), .snow)
        XCTAssertEqual(Sky(code: 95), .storm)
        XCTAssertTrue(Sky.drizzle.wet && Sky.storm.wet && !Sky.snow.wet)
        XCTAssertFalse(WeatherNow(sky: .rain, temp: 30).hot, "yağmurda soluymaz")
        XCTAssertTrue(WeatherNow(sky: .clear, temp: 30).hot)
        XCTAssertTrue(WeatherNow(sky: .cloudy, temp: 2).cold)
    }

    func testParsesForecastAndPlaces() {
        let f = #"{"latitude":41.0,"current":{"time":"2026-12-17T14:00","interval":900,"temperature_2m":7.4,"weather_code":61,"wind_speed_10m":12.5,"is_day":1}}"#
        let w = try! XCTUnwrap(WeatherNow.parse(Data(f.utf8)))
        XCTAssertEqual(w.sky, .rain)
        XCTAssertEqual(w.temp, 7.4)
        XCTAssertEqual(w.summary, "🌧 Yağmurlu, 7°C")
        XCTAssertNil(WeatherNow.parse(Data("{}".utf8)))
        let g = #"{"results":[{"name":"İzmir","latitude":38.4,"longitude":27.1,"country":"Türkiye","admin1":"İzmir"},{"name":"Izmir","latitude":1,"longitude":2}]}"#
        let places = Place.parse(Data(g.utf8))
        XCTAssertEqual(places.count, 2)
        XCTAssertEqual(places[0].title, "İzmir, Türkiye", "il adı şehirle aynıysa tekrar yazılmaz")
        XCTAssertEqual(places[1].title, "Izmir")
        XCTAssertTrue(Place.parse(Data(#"{"generationtime_ms":0.1}"#.utf8)).isEmpty)
        // ülke kodu varsa kısa Türkçe adı yazılır
        let a = #"{"results":[{"name":"Ankara","latitude":39.9,"longitude":32.8,"country_code":"TR","country":"Türkiye Cumhuriyeti","admin1":"Ankara"},{"name":"Berlin","latitude":52.5,"longitude":13.4,"country_code":"DE","country":"Almanya Federal Cumhuriyeti","admin1":"Berlin"}]}"#
        XCTAssertEqual(Place.parse(Data(a.utf8)).map(\.title), ["Ankara, Türkiye", "Berlin, Almanya"])
        XCTAssertEqual(Place.shortened("Ankara, Türkiye Cumhuriyeti"), "Ankara, Türkiye")
        XCTAssertEqual(Place.shortened("Berlin, Almanya"), "Berlin, Almanya")
        let url = WeatherAPI.forecastURL(lat: 41.0123, lon: 28.9876)!.absoluteString
        XCTAssertTrue(url.contains("latitude=41.012") && url.contains("weather_code"))
    }

    func testWeatherReactions() {
        dog.weatherChanged(from: nil, to: WeatherNow(sky: .rain, temp: 10), dressed: true)
        XCTAssertTrue(dog.speech?.contains("yağmurluğum") ?? false)
        dog.speech = nil
        dog.weatherChanged(from: WeatherNow(sky: .rain, temp: 10), to: WeatherNow(sky: .cloudy, temp: 10), dressed: false)
        XCTAssertTrue(dog.speech?.contains("🌈") ?? false)
        // fırtınada yatağına kaçar
        let bed = CGRect(x: 500, y: 804, width: BedArt.size.width, height: BedArt.size.height)
        dog.bedRect = { bed }
        dog.weatherChanged(from: nil, to: WeatherNow(sky: .storm, temp: 10), dressed: false)
        XCTAssertEqual(dog.goal, .bed)
        // görüşmedeyken bir şey demez
        dog.goal = nil; dog.speech = nil
        dog.meeting = true
        dog.weatherChanged(from: nil, to: WeatherNow(sky: .snow, temp: -2), dressed: false)
        XCTAssertNil(dog.speech)
        XCTAssertEqual(dog.weather?.sky, .snow)
    }

    func testHotWeatherPanting() {
        dog.state = .idle
        dog.weather = WeatherNow(sky: .clear, temp: 34)
        if case .pant = dog.frame {} else { XCTFail("sıcakta soluyor") }
        dog.weather = WeatherNow(sky: .clear, temp: 20)
        if case .pant = dog.frame { XCTFail("ılıkta soluymaz") }
        dog.weather = WeatherNow(sky: .clear, temp: 34)
        XCTAssertTrue(dog.weatherMood())
        XCTAssertEqual(dog.state, .lying, "sıcakta yatar")
        dog.state = .idle
        dog.weather = WeatherNow(sky: .snow, temp: -1)
        XCTAssertTrue(dog.weatherMood())
        XCTAssertEqual(dog.state, .airborne, "kar tanesi yakalamaya zıplar")
    }

    // MARK: Yazı görüntüleri

    #if canImport(AppKit)  // yalnızca Mac
    func testTextImagesAreCached() {
        let a = TextImages.bubble("Hav! Çok güzel bir gün ☀️", maxWidth: 200)
        let b = TextImages.bubble("Hav! Çok güzel bir gün ☀️", maxWidth: 200)
        XCTAssertTrue(a === b, "aynı söz yeniden dizilmez")
        XCTAssertGreaterThan(a.size.width, 40)
        XCTAssertLessThanOrEqual(a.size.width, 200)
        let long = TextImages.bubble(String(repeating: "uzun söz ", count: 20), maxWidth: 120)
        XCTAssertLessThanOrEqual(long.size.width, 120, "balon alandan geniş olmaz")
        XCTAssertGreaterThan(long.size.height, a.size.height, "uzun söz alt satıra geçer")
        XCTAssertTrue(TextImages.outlined("z", size: 11.1) === TextImages.outlined("z", size: 11.2), "yarım puntoya yuvarlanır")
        XCTAssertTrue(TextImages.emoji("🦖", size: 22) === TextImages.emoji("🦖", size: 22))
        let rep = a.representations.first as? NSBitmapImageRep
        XCTAssertEqual(rep?.pixelsWide, Int(ceil(a.size.width * TextImages.scale)), "retina çözünürlüğünde")
    }
    #endif

    // MARK: Günlük ve rozetler

    func testNewCountersAndBadges() {
        var l = DayLog()
        l.shows = 3; l.highFives = 1; l.treasures = 2; l.meetings = 1
        let lines = Diary.lines(l).joined(separator: "\n")
        XCTAssertTrue(lines.contains("3 numara gösterdim"))
        XCTAssertTrue(lines.contains("beşlik"))
        XCTAssertTrue(lines.contains("2 hazine"))
        XCTAssertTrue(lines.contains("görüşmende"))
        let data = try! JSONEncoder().encode(l)
        XCTAssertEqual(try! JSONDecoder().decode(DayLog.self, from: data), l, "yeni sayılar kaydedilir")
        var d = Diary()
        d.add(\.highFives)
        d.add(\.treasures)
        var b = Badges()
        let ids = Set(b.check(d).map(\.id))
        XCTAssertEqual(ids, ["highFive1", "treasure1"])
        XCTAssertEqual(Set(BadgeBook.all.map(\.id)).count, BadgeBook.all.count)
    }
}
