import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

// Karamel'in davranışı dört dosyaya bölünmüş durumda:
//   Dog.swift             durum, ana döngü, platform takibi, fizik
//   DogBrain.swift        karar verme, hedefler, yol bulma
//   DogCare.swift         mama ve yatak
//   DogInteraction.swift  fare, okşama, tıklama, numaralar, komutlar, Mac olayları
//   DogPlay.swift         oyuncaklar: getirme, kemirme, gömme, çekiştirme, sarılma, ödül

enum DogState {
    case idle, walking, sitting, sleeping, airborne, climbing, held, inBed, eating, petted, trick
    /// yerde yatıyor (komut ya da oyuncağına sarılmış)
    case lying
    /// kemik kemiriyor
    case chewing
    /// toprak kazıyor (kemik gömüyor / çıkarıyor)
    case digging
    /// ödül mamasını yiyor
    case snacking
    /// oyuncağı fareyle çekiştiriyorlar
    case tugging
    /// müzik çalıyor: dans ediyor
    case dancing
    /// banyo yapıyor / taranıyor
    case grooming
    /// saklambaç: bir pencerenin ya da ekran kenarının arkasında saklanıyor
    case hiding
}

/// Sahibinin komutları
enum Command: CaseIterable {
    case sit, lie, come, stay
    var title: String {
        switch self {
        case .sit: return "Otur"
        case .lie: return "Yat"
        case .come: return "Gel"
        case .stay: return "Bekle"
        }
    }
}

/// Yataktayken ne yapıyor
enum BedMode { case sleep, lie, sit, happy }

/// Kısa numaralar
enum Trick: CaseIterable {
    case scratch, stretch, yawn, alert, tailChase, roll
    /// Komutla yapılan gösteri numaraları (öğretilir)
    case highFive, playDead, beg, bow
    /// yeri koklayıp hazine arar
    case treasure
    /// "… yapınca" cümleleri için
    var title: String {
        switch self {
        case .scratch: return "kaşınma"
        case .stretch: return "gerinme"
        case .yawn: return "esneme"
        case .alert: return "dikkat kesilme"
        case .tailChase: return "kuyruk kovalama"
        case .roll: return "yuvarlanma"
        case .highFive: return "beşlik çakma"
        case .playDead: return "ölü taklidi"
        case .beg: return "arka ayaklarına kalkma"
        case .bow: return "selam verme"
        case .treasure: return "hazine arama"
        }
    }
}

enum Plan {
    /// offset: hedef x'in pencerenin sol kenarına göre konumu (pencere hareket ederse hedef de kayar)
    case jump(platform: Int, offset: CGFloat)
    case climb(window: Int, side: CGFloat)
    /// havadaki bir noktaya (yatak, mama kabı) atla
    case leap(CGPoint)
    /// pencerenin kenarından sarkıp biraz bekle, sonra geri tırman
    case hang(window: Int, side: CGFloat)
}

/// Gitmek istediği yer
enum Goal: Equatable {
    case fetch(ToyKind)  // oyuncağı / ödülü kap
    case bringBall       // topu sahibine getir
    case bowl            // mama kabına
    case bed             // kendi isteğiyle yatağına
    case chase           // imleci kovala
    case visit(String)   // imlecin yanına gel, bir şey söyle
    case come            // "Gel" komutu
    case digUp           // gömdüğü kemiği çıkarmaya
    case greet           // sahibi geldi: koşup karşıla
    case laser           // lazer noktasını kovala
    case hide            // saklambaç: saklanacağı yere git (yer: Dog.hideSpot)

    var limit: Double {
        switch self {
        case .fetch: return 45
        case .bringBall: return 40
        case .bowl: return 70
        case .bed: return 40
        case .chase: return 14
        case .laser: return Dog.laserPlayTime
        case .visit, .come, .greet: return 30
        case .digUp: return 50
        case .hide: return 40
        }
    }
    /// Hedef hareket ediyor mu (sık sık yeniden planla)
    var dynamic: Bool {
        switch self {
        case .fetch, .bringBall, .chase, .visit, .come, .greet, .laser: return true
        default: return false
        }
    }
    /// Koşarak mı gider. Ziyarette yarı yarıya: hedef konulurken bir kez seçilir (bkz. Dog.goalRuns).
    func chooseRuns() -> Bool {
        switch self {
        case .fetch, .bringBall, .chase, .come, .greet, .laser, .hide: return true
        case .visit: return Bool.random()
        default: return false
        }
    }
    /// Oyuncak peşinde mi
    var isPlay: Bool {
        switch self {
        case .fetch, .bringBall: return true
        default: return false
        }
    }
}

struct Heart { var dx: CGFloat; var age: Double }

final class Dog {
    let world: World

    // Konum = ayakların orta noktası, CG koordinatları
    var x: CGFloat = 0, y: CGFloat = 0
    var vx: CGFloat = 0, vy: CGFloat = 0
    var facing: CGFloat = 1
    var state: DogState = .airborne
    var platformID: Int?
    var rideFrame: CGRect?
    var timer: Double = 0
    var walkTarget: CGFloat = 0
    var plan: Plan?
    var climbWin = 0
    var climbSide: CGFloat = -1   // -1: pencerenin sol duvarı, +1: sağ duvarı
    var anim: Double = 0
    /// Uygulama açıldığından beri geçen süre
    private(set) var clock: Double = 0
    /// Konuşma balonu
    var speech: String?
    var speechTimer: Double = 0
    static let defaultName = "Karamel"
    var name = Dog.defaultName

    let gravity: CGFloat = 1900
    let walkSpeed: CGFloat = 40
    let runSpeed: CGFloat = 165
    let climbSpeed: CGFloat = 32
    let maxJumpUp: CGFloat = 230
    let maxJumpDX: CGFloat = 420
    /// Yürürken mi koşuyor
    var running = false

    // MARK: Dış dünya (AppDelegate bağlar)

    /// Ses çalma
    var onBark: ((BarkKind) -> Void)?
    /// Yatağın ekrandaki yeri (CG); yatak gizliyse nil
    var bedRect: (() -> CGRect?)?
    var onBedChange: ((Bool) -> Void)?
    /// Mama kabının yeri (CG); gizliyse nil
    var bowlRect: (() -> CGRect?)?
    var bowlFood: (() -> Int)?
    var eatFood: (() -> Void)?
    var onEating: ((Bool) -> Void)?
    /// Bir şey söylemek istediğinde (ör. öğrendi): uygulama kaydeder
    var onLearned: (() -> Void)?
    /// Oyuncaklar (AppDelegate verir)
    var toys: [Toy] = []
    func toy(_ k: ToyKind) -> Toy? { toys.first { $0.kind == k } }
    var ball: Toy? { toy(.ball) }
    /// Ağzındaki (ya da sarıldığı) oyuncak
    var carriedToy: Toy? { toys.first { $0.carried } }
    /// Fare imleci (CG)
    var cursor: () -> CGPoint = { .zero }
    /// Reçel nerede (gizliyse nil)
    var catSpot: (() -> CatSpot?)?
    /// Reçel Karamel'in yatağında mı
    var catInBed: (() -> Bool)?
    /// Karamel yatağına gelip Reçel'i orada buldu
    var onClaimBed: (() -> Void)?
    /// Reçel yatağını kaptı: o zamana kadar yatağa gitmeyi denemez
    var catBedUntil = -100.0

    // MARK: İç durum (diğer Dog dosyaları da kullanır)

    var bedMode: BedMode = .sleep
    /// Yatağa kendi mi gitti (sabah kendi kalkar); sahibi koyduysa orada kalır
    var bedAuto = false
    var morningOut = false
    var trick: Trick = .scratch
    var trickTime: Double = 0
    var trickDuration: Double = 1
    var goal: Goal?
    /// Hedefe koşarak mı gidiyor (hedef konulurken seçilir)
    var goalRuns = false
    var goalTime: Double = 0
    var replan: Double = 0
    var goalSide: CGFloat = -1
    var leapTarget: CGPoint?
    var bowlCooldown: Double = 0
    var eatTime: Double = 0
    var eatStart: CGRect?
    var nextBite: Double = 0
    var bites = 0
    var finishEatingAt: Double?
    var hungryTalk: Double = 60

    // oyun
    /// Oyuncağı ne kadar daha taşıyacak (sonra bırakır)
    var carryTime: Double = 0
    /// Yatakta / yerde oyuncağına sarılmış
    var cuddling = false
    /// Kemik: kemirme süresi, gömdüğü kemiği çıkarma zamanı
    var chewLeft: Double = 0
    var digUpAt: Double = .infinity
    /// Kazıyor: bitince ne olacak
    var digPurpose: DigPurpose = .bury
    /// Çekiştirme
    var tugCursor: CGPoint = .zero
    var tugTime: Double = 0
    var tugDogWinsAt: Double = 6
    var growlTimer: Double = 0
    /// Kendi kendine sallıyor (kimse çekmiyor)
    var tugSolo = false
    /// Çekiştirmeyi kullanıcı kazandı: oyuncak fareye geçti
    var tugUserWon = false
    /// Son verilen komut ve zamanı
    var lastCommand: (Command, Double)?
    /// Pencere kenarından sarkıyor: bu zamana kadar tırmanmaz
    var hangUntil: Double = -1
    /// En son kendi isteğiyle yan ekrana geçtiği zaman
    var screenHopAt: Double = -1000

    // eğlence (DogFun.swift)
    /// Başka bir uygulama müzik çalıyor
    var musicOn = false
    var danceTime: Double = 0
    var danceLength: Double = 20
    var danceDir: CGFloat = 1
    var lastDanceEnd: Double = -1000
    /// Menüden denendi (müzik çalmıyor)
    var danceDemo = false
    /// Yere inince dans edecek
    var pendingDance = false
    /// Karşılarken söyleyeceği söz
    var greeting = "Hoş geldin!"
    /// Üstündekiler: şapka, boyun aksesuarı, gözlük (uygulama mevsime / dolaba göre ayarlar)
    var look = Look.plain
    /// Şu an hangi mevsim süsleri açık (yoksa nil)
    var season: Season?
    /// Lazer noktası açık; nokta kaçarken imleçten ne kadar uzakta
    var laserOn = false
    var laserOffset = CGVector.zero
    var laserPounces = 0
    /// Mola hatırlatırken: gerinip esnedikten sonra yanına gelip söyleyeceği söz
    var pendingVisit: String?
    /// Doğum günü dansı: bitince kaç yaşında olduğunu söyler
    var partyAge: Int?
    /// Günlük: bugün neler yaptı
    var diary = Diary()
    var sleepAccum: Double = 0
    /// Banyo / tarama
    var groom: Groom = .bath
    var groomTime: Double = 0
    var groomStage = 0
    /// Havadayken istendi: inince yapar
    var pendingGroom: Groom?
    /// Saklambaç
    var hideSpot: HideSpot?
    var hideTime: Double = 0
    var hideHinted = false
    var lastHide: Double = -1200
    /// Odak modu: uyur, havlamaz, mola hatırlatmaz
    var focusing = false
    /// Görüşmede (kamera / mikrofon açık): kenara çekilip sessizce yatar
    var meeting = false
    /// Görüşme başladığında zaten yataktaydı (bitince kalkmaz)
    var meetingFromBed = false
    /// Sessiz olmalı mı (odak ya da görüşme)
    var quiet: Bool { focusing || meeting }
    /// Komutla istenen numara: havadaysa / yataktaysa inince yapar
    var pendingTrick: Trick?
    /// Beşlik: tıklandı mı
    var highFived = false
    /// Hazine: bu kazıda bir şey çıkacak mı, en son ne zaman buldu, bulduğu (çizim için) ve koleksiyonu
    var treasureLuck = true
    var lastTreasure: Double = -600
    var foundTreasure: (item: Treasure, at: Double)?
    var treasures = TreasureBox()
    /// Gerçek hava durumu (kapalıysa nil)
    var weather: WeatherNow?
    /// Rastgele sayı (testlerde sabitlenir)
    var dice: () -> Double = { Double.random(in: 0..<1) }
    /// "Bekle" komutu: bu zamana kadar yerinden ayrılmaz
    var stayUntil: Double = -1
    /// Ödül: hangi numaraya verildi
    var learning = Learning()
    var lastTrick: (Trick, Double)?
    var rewardFor: Trick?
    var needs = Needs()
    /// 0 tok … 1 çok aç
    var hunger: Double { get { needs.hunger } set { needs.hunger = newValue } }
    /// 0 sıkılmış … 1 çok mutlu
    var mood: Double { get { needs.mood } set { needs.mood = newValue } }
    var lastAttention: Double = 0

    var hearts: [Heart] = []
    var heartTimer: Double = 0

    // fare takibi
    var samples: [(p: CGPoint, t: Double)] = []
    var petAccum: CGFloat = 0
    var lastPet: Double = -10
    var shakeCooldown: Double = 0

    var bodyW: CGFloat { CGFloat(Sprites.gridW) * Sprites.scale }
    var bodyH: CGFloat { CGFloat(Sprites.gridH) * Sprites.scale }
    var half: CGFloat { bodyW / 2 }

    init(world: World) { self.world = world }

    // MARK: - Zaman

    static var hourOverride = ProcessInfo.processInfo.environment["PETOS_HOUR"].flatMap(Int.init)
    var dayClock = DayClock()
    var hour: Int { Dog.hourOverride ?? Calendar.current.component(.hour, from: Date()) }
    var isNight: Bool { dayClock.isNight(hour) }
    var isEvening: Bool { dayClock.isEvening(hour) }

    // MARK: - Çizim için

    var center: CGPoint {
        if state == .climbing { return CGPoint(x: x + climbSide * bodyH / 2, y: y - bodyW / 2) }
        return CGPoint(x: x, y: y - bodyH / 2 - lift)
    }

    /// Tıklanabilir alan (CG): gövdeyi kaplayan kutu, tırmanırken dikey
    var hitBox: CGRect {
        var w = bodyW - 6, h = bodyH + 6
        if state == .climbing { swap(&w, &h) }
        let c = center
        return CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)
    }

    /// Ağzın yeri (CG), oyuncak taşırken. Sprite'taki gerçek ağız noktasından hesaplanır.
    var mouth: CGPoint {
        if state == .climbing { return CGPoint(x: x + climbSide * 8, y: y - bodyW + 4) }
        let m = Sprites.mouthPoint(frame), s = Sprites.imageSize
        let c = center
        return CGPoint(x: c.x + facing * (m.x - s.width / 2), y: c.y + (m.y - s.height / 2))
    }

    /// Ağızda ne var (sprite için). Sarılırken ağız boş.
    var carry: Carry {
        guard let t = carriedToy, !cuddling else { return .none }
        return t.kind == .ball ? .ball : .bite
    }

    /// Akıcı animasyon gerekiyor mu (değilse uygulama döngüyü yavaşlatıp pil tasarrufu yapar)
    var isLively: Bool {
        if goal != nil || !hearts.isEmpty { return true }
        switch state {
        case .walking, .airborne, .climbing, .held, .trick, .petted, .tugging, .digging, .snacking, .dancing,
             .grooming, .hiding: return true
        case .inBed: return bedMode == .happy
        default: return false
        }
    }

    /// Yuvarlanırken gövdenin dönüş açısı (derece)
    var bodyRotation: CGFloat {
        guard state == .trick else { return 0 }
        let t = trickTime
        let a: Double
        switch trick {
        case .roll:
            if t < 0.5 { a = 180 * t / 0.5 } else if t < 2.7 { a = 180 } else { a = min(360, 180 + 180 * (t - 2.7) / 0.5) }
        case .playDead:
            // önce dikilir, sonra yana devrilip sırtüstü kalır; sonunda yuvarlanıp kalkar
            let fall = Dog.deadFall, rise = trickDuration - 0.7
            if t < fall { a = 0 } else if t < fall + 0.3 { a = 180 * (t - fall) / 0.3 } else if t < rise { a = 180 }
            else { a = min(360, 180 + 180 * (t - rise) / 0.4) }
        default:
            return 0
        }
        let r = (a / 45).rounded() * 45
        return CGFloat(r >= 360 ? 0 : r)
    }

    /// Dönerken eksen: görüntünün ortasının ne kadar altında (ölü taklidinde sırtı yere değsin)
    var rotationPivot: CGFloat { state == .trick && trick == .playDead ? -12 : -20 }

    /// Yürüme döngüsündeki yer (0..1). Zamana değil alınan yola bağlı: patiler yerde kaymaz.
    var walkPhase: Double = 0

    var frame: Frame {
        switch state {
        case .walking where running:
            return .run(Int(walkPhase * Double(Sprites.runFrames)) % Sprites.runFrames)
        case .walking, .climbing:
            return .walk(Int(walkPhase * Double(Sprites.walkFrames)) % Sprites.walkFrames)
        case .idle:
            if weather?.hot == true { return .pant(Int(anim / 0.18) % 2) }   // sıcakta soluyor
            if anim.truncatingRemainder(dividingBy: 3.7) < 0.13 { return .blink }
            return .stand(Int(anim / 0.2) % 4)
        case .sitting: return .sit(Int(anim / 0.35) % 2)
        case .sleeping: return .sleep(Int(anim / 1.4) % 2)
        case .airborne: return vy < 0 ? .jump : .fall
        case .held: return .held
        case .eating, .snacking: return .eat(Int(anim / 0.22) % 2)
        case .lying:
            if cuddling && isNight { return .sleep(Int(anim / 1.4) % 2) }
            return cuddling ? .lieHappy(Int(anim / 0.5) % 2) : .lie(Int(anim / 0.3) % 2)
        case .chewing: return .chew(Int(anim / 0.28) % 2)
        case .digging: return .dig(Int(anim / 0.16) % 2)
        case .tugging: return .tug(Int(anim / 0.14) % 2)
        case .dancing: return danceHopping ? .jump : .happy(Int(anim / 0.11) % 4)
        case .grooming: return groomFrame
        case .hiding:
            return hideSneaking ? .walk(Int(walkPhase * Double(Sprites.walkFrames)) % Sprites.walkFrames)
                                : .stand(Int(anim / 0.12) % 4)
        case .petted: return .happy(Int(anim / 0.11) % 4)
        case .inBed:
            switch bedMode {
            case .sleep: return .sleep(Int(anim / 1.4) % 2)
            case .lie: return .lie(Int(anim / 0.3) % 2)
            case .sit: return .sit(Int(anim / 0.35) % 2)
            case .happy: return .lieHappy(Int(anim / 0.15) % 2)
            }
        case .trick:
            switch trick {
            case .scratch: return .scratch(Int(anim / 0.09) % 2)
            case .stretch: return .stretch
            case .yawn: return .yawn
            case .alert: return .alert
            case .tailChase: return .run(Int(walkPhase * Double(Sprites.runFrames)) % Sprites.runFrames)
            case .roll: return bodyRotation == 180 ? .lieHappy(Int(anim / 0.15) % 2) : .lie(0)
            case .highFive: return highFived ? .happy(Int(anim / 0.11) % 4) : .paw(Int(anim / 0.3) % 2)
            case .playDead:
                if bodyRotation != 0 { return .dead }
                return trickTime < Dog.deadFall ? .alert : .happy(Int(anim / 0.11) % 4)
            case .beg: return .beg(Int(anim / 0.25) % 2)
            case .bow: return .bow(Int(anim / 0.2) % 2)
            case .treasure:
                if trickTime < Dog.sniffTime { return .eat(Int(anim / 0.3) % 2) }
                if trickTime < Dog.digEnd { return .dig(Int(anim / 0.16) % 2) }
                return .happy(Int(anim / 0.11) % 4)
            }
        }
    }

    func advanceWalk(_ distance: CGFloat, run: Bool? = nil) {
        let r = run ?? (running && state == .walking)
        let cycle = r ? Sprites.runCycleDistance : Sprites.cycleDistance
        walkPhase = (walkPhase + Double(distance / cycle)).truncatingRemainder(dividingBy: 1)
    }

    // MARK: - Döngü

    /// Ekranın üstünden yere düşerek gelir. at: hangi x'e (varsayılan: ana ekranın ortası)
    func spawn(at px: CGFloat? = nil) {
        if state == .inBed { leaveBed() }
        stopEating()
        dropToy()
        goal = nil
        let a = world.area(at: px ?? world.screen.midX)
        x = min(max(px ?? a.frame.midX, a.frame.minX + half), a.frame.maxX - half)
        y = a.topY + bodyH + 10
        vx = 0; vy = 0
        fall()
    }

    func update(_ dt: Double) {
        anim += dt
        clock += dt
        if speechTimer > 0 {
            speechTimer -= dt
            if speechTimer <= 0 { speech = nil }
        }
        needs.advance(dt)
        updateLaser(dt)
        trackSleep(dt)
        bowlCooldown -= dt
        if carriedToy != nil, !cuddling, state != .tugging { carryTime -= dt }
        updateHearts(dt)

        if let g = goal {
            goalTime += dt
            if goalTime > g.limit { giveUp() }
        }
        catchFlyingToy()

        let d = CGFloat(min(dt, 0.05))
        switch state {
        case .held:
            break
        case .airborne:
            physics(d)
        case .climbing:
            climb(d)
        case .inBed:
            updateBed(dt)
        case .eating:
            updateEating(dt)
        case .petted:
            guard followPlatform() else { fall(); return }
        case .trick:
            guard followPlatform() else { fall(); return }
            updateTrick(dt)
        case .lying, .chewing, .digging, .snacking:
            guard followPlatform() else { dropToy(); fall(); return }
            updatePlay(dt)
        case .tugging:
            guard followPlatform() else { endTug(dogKeeps: true); fall(); return }
            updateTug(dt)
        case .dancing:
            guard followPlatform() else { fall(); return }
            updateDance(dt)
        case .grooming:
            guard followPlatform() else { fall(); return }
            updateGroom(dt)
        case .hiding:
            updateHide(dt)
        case .idle, .walking, .sitting, .sleeping:
            guard followPlatform() else { fall(); return }
            if state == .walking {
                if plan == nil, let g = goal, g.dynamic {
                    replan -= dt
                    if replan <= 0 {
                        replan = 0.25
                        pursue()
                        guard state == .walking else { return }
                    }
                }
                let dx = walkTarget - x
                if abs(dx) < 2 {
                    arrived()
                } else {
                    facing = dx > 0 ? 1 : -1
                    let step = min(abs(dx), (running ? runSpeed : walkSpeed) * d)
                    x += facing * step
                    advanceWalk(step)
                }
            } else {
                timer -= dt
                if timer <= 0 {
                    if state == .sleeping && goal == nil && isNight && bedRect?() != nil {
                        decide()                                         // gece yerde uyuyakaldıysa yatağına geçer
                    } else if state == .sleeping && goal == nil && !quiet && Double.random(in: 0..<1) < 0.6 {
                        startTrick(Bool.random() ? .stretch : .yawn)   // uyanınca gerinir / esner
                    } else {
                        decide()
                    }
                }
            }
        }
    }

    // MARK: - Platform takibi

    /// Üzerinde durduğu pencere hareket ettiyse onunla birlikte hareket et.
    func followPlatform() -> Bool {
        guard let pid = platformID else { return false }
        if World.isGround(pid) {
            guard let g = world.ground(pid) else { return false }
            y = g.y
            let b = world.bounds
            x = min(max(x, b.minX + half), b.maxX - half)
            return world.segment(for: pid, at: x) != nil
        }
        guard let f = world.window(pid) else {
            // Pencere gerçekten kapandıysa şaşırır. Başka masaüstüne geçildiyse, pencere küçültüldüyse
            // ya da uygulama gizlendiyse sessizce düşer.
            if !world.windowExists(pid) {
                // ayağının altındaki pencere kapandı: ürküp zıplar
                say(["Hav?!", "Hop!", "Nereye gitti?!"].randomElement()!, for: 1.4)
                onBark?(.small)
                vx = facing * 90
                vy = -460
            }
            return false
        }
        if let old = rideFrame {
            let dx = f.minX - old.minX
            x += dx
            walkTarget += dx
        }
        rideFrame = f
        y = f.minY
        return world.segment(for: pid, at: x) != nil
    }

    func currentSegment() -> Platform? {
        guard let pid = platformID else { return nil }
        return world.segment(for: pid, at: x)
    }

    // MARK: - Fizik

    func launch(to t: CGPoint) {
        let g = gravity
        let rise = max(30, y - t.y + 40)          // tepe noktası, kalkıştan ne kadar yukarıda
        let apexY = y - rise
        let tUp = sqrt(2 * rise / g)
        let tDown = sqrt(2 * max(1, t.y - apexY) / g)
        vy = -sqrt(2 * g * rise)
        vx = (t.x - x) / (tUp + tDown)
        if abs(vx) > 1 { facing = vx > 0 ? 1 : -1 }
        state = .airborne
        platformID = nil
        rideFrame = nil
    }

    func fall() {
        hangUntil = -1
        state = .airborne
        platformID = nil
        rideFrame = nil
        plan = nil
    }

    private func physics(_ d: CGFloat) {
        let prevY = y
        vy = min(vy + gravity * d, 1600)
        x += vx * d
        y += vy * d

        let b = world.bounds
        if x < b.minX + half { x = b.minX + half; vx = -vx * 0.4 }
        if x > b.maxX - half { x = b.maxX - half; vx = -vx * 0.4 }
        let a = world.area(at: x, y: y)
        if y - bodyH < a.topY { y = a.topY + bodyH; vy = max(vy, 0) }

        guard vy > 0 else { return }
        // havadaki hedefe (yatak / kap) vardı mı
        if let lt = leapTarget, hypot(x - lt.x, y - lt.y) < 30 || (y >= lt.y && abs(x - lt.x) < 40) {
            leapTarget = nil
            x = lt.x; y = lt.y
            vx = 0; vy = 0
            if goal == .bed {
                goal = nil
                enterBed(auto: true)
            } else if goal == .bowl {
                if let r = bowlRect?() { facing = r.midX >= x ? 1 : -1 }
                if (bowlFood?() ?? 0) > 0 { startEating() } else { fall() }
            }
            return
        }
        // Sadece yukarıdan inerken platforma kon (tek yönlü platformlar)
        let hit = world.platforms
            .filter { prevY <= $0.y + 0.5 && y >= $0.y && x >= $0.x0 && x <= $0.x1 }
            .min { $0.y < $1.y }
        if let p = hit {
            land(on: p)
        } else if y >= a.groundY {
            land(on: Platform(id: a.groundID, x0: a.frame.minX, x1: a.frame.maxX, y: a.groundY))
        }
    }

    private func land(on p: Platform) {
        y = p.y
        vx = 0; vy = 0
        leapTarget = nil
        platformID = p.id
        rideFrame = World.isGround(p.id) ? nil : world.window(p.id)
        state = .idle
        timer = goal != nil ? 0.15 : .random(in: 0.4...1.2)
        if morningOut { startTrick(.stretch) }
        if pendingDance { pendingDance = false; startDance(demo: true) }
        if let g = pendingGroom { startGroom(g) }
        if let t = pendingTrick { pendingTrick = nil; perform(t, counted: false) }
    }

    private func climb(_ d: CGFloat) {
        guard let f = world.window(climbWin) else { fall(); return }
        x = climbSide < 0 ? f.minX : f.maxX
        if y > f.maxY + 10 { fall(); return }   // pencere yukarı kaçtı
        if clock < hangUntil {
            y = min(y, f.minY + bodyW * 0.85)   // pencere hareket ederse kenarda kalır
            y = max(y, f.minY + bodyW * 0.6)
            return
        }
        y -= climbSpeed * d
        advanceWalk(climbSpeed * d)
        if y - bodyW <= f.minY {
            // Tepeye vardı: üstüne çık
            y = f.minY
            x -= climbSide * (half + 4)
            facing = -climbSide
            platformID = climbWin
            rideFrame = f
            state = .idle
            timer = goal != nil ? 0.15 : 0.8
            if world.segment(for: climbWin, at: x) == nil { fall() }
        }
    }

    // MARK: - Konuşma

    func say(_ text: String, for seconds: Double = 1.8) {
        speech = text
        speechTimer = seconds
    }
}
