import AppKit

// Karamel'in davranışı dört dosyaya bölünmüş durumda:
//   Dog.swift             durum, ana döngü, platform takibi, fizik
//   DogBrain.swift        karar verme, hedefler, yol bulma
//   DogCare.swift         mama ve yatak
//   DogInteraction.swift  fare, top, okşama, tıklama, Mac olayları

enum DogState { case idle, walking, sitting, sleeping, airborne, climbing, held, inBed, eating, petted, trick }

/// Yataktayken ne yapıyor
enum BedMode { case sleep, lie, sit, happy }

/// Kısa numaralar
enum Trick { case scratch, stretch, yawn, alert, tailChase, roll }

enum Plan {
    /// offset: hedef x'in pencerenin sol kenarına göre konumu (pencere hareket ederse hedef de kayar)
    case jump(platform: Int, offset: CGFloat)
    case climb(window: Int, side: CGFloat)
    /// havadaki bir noktaya (yatak, mama kabı) atla
    case leap(CGPoint)
}

/// Gitmek istediği yer
enum Goal: Equatable {
    case ball            // topu kovala
    case bringBall       // topu sahibine getir
    case bowl            // mama kabına
    case bed             // kendi isteğiyle yatağına
    case chase           // imleci kovala
    case visit(String)   // imlecin yanına gel, bir şey söyle

    var limit: Double {
        switch self {
        case .ball: return 45
        case .bringBall: return 40
        case .bowl: return 70
        case .bed: return 40
        case .chase: return 14
        case .visit: return 30
        }
    }
    /// Hedef hareket ediyor mu (sık sık yeniden planla)
    var dynamic: Bool {
        switch self {
        case .ball, .bringBall, .chase, .visit: return true
        default: return false
        }
    }
    /// Koşarak mı gider. Ziyarette yarı yarıya: hedef konulurken bir kez seçilir (bkz. Dog.goalRuns).
    func chooseRuns() -> Bool {
        switch self {
        case .ball, .bringBall, .chase: return true
        case .visit: return Bool.random()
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
    var name = Prefs.defaultName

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
    weak var ball: Ball?
    /// Fare imleci (CG)
    var cursor: () -> CGPoint = { .zero }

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
        return CGPoint(x: x, y: y - bodyH / 2)
    }

    /// Tıklanabilir alan (CG): gövdeyi kaplayan kutu, tırmanırken dikey
    var hitBox: CGRect {
        var w = bodyW - 6, h = bodyH + 6
        if state == .climbing { swap(&w, &h) }
        let c = center
        return CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)
    }

    /// Ağzın yeri (CG), top taşırken
    var mouth: CGPoint {
        if state == .climbing { return CGPoint(x: x + climbSide * 8, y: y - bodyW + 4) }
        return CGPoint(x: x + facing * 35, y: y - 36)
    }

    var carrying: Bool { ball?.carried ?? false }

    /// Akıcı animasyon gerekiyor mu (değilse uygulama döngüyü yavaşlatıp pil tasarrufu yapar)
    var isLively: Bool {
        if goal != nil || !hearts.isEmpty { return true }
        switch state {
        case .walking, .airborne, .climbing, .held, .trick, .petted: return true
        case .inBed: return bedMode == .happy
        default: return false
        }
    }

    /// Yuvarlanırken gövdenin dönüş açısı (derece)
    var bodyRotation: CGFloat {
        guard state == .trick, trick == .roll else { return 0 }
        let t = trickTime
        let a: Double
        if t < 0.5 { a = 180 * t / 0.5 } else if t < 2.7 { a = 180 } else { a = min(360, 180 + 180 * (t - 2.7) / 0.5) }
        return CGFloat((a / 45).rounded() * 45)
    }

    /// Yürüme döngüsündeki yer (0..1). Zamana değil alınan yola bağlı: patiler yerde kaymaz.
    var walkPhase: Double = 0

    var frame: Frame {
        switch state {
        case .walking where running:
            return .run(Int(walkPhase * Double(Sprites.runFrames)) % Sprites.runFrames)
        case .walking, .climbing:
            return .walk(Int(walkPhase * Double(Sprites.walkFrames)) % Sprites.walkFrames)
        case .idle:
            if anim.truncatingRemainder(dividingBy: 3.7) < 0.13 { return .blink }
            return .stand(Int(anim / 0.2) % 4)
        case .sitting: return .sit(Int(anim / 0.35) % 2)
        case .sleeping: return .sleep(Int(anim / 1.4) % 2)
        case .airborne: return vy < 0 ? .jump : .fall
        case .held: return .held
        case .eating: return .eat(Int(anim / 0.22) % 2)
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
        dropBall()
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
        bowlCooldown -= dt
        updateHearts(dt)

        if let g = goal {
            goalTime += dt
            if goalTime > g.limit { giveUp() }
        }
        catchFlyingBall()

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
                    } else if state == .sleeping && goal == nil && Double.random(in: 0..<1) < 0.6 {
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
                say("Hav?!", for: 1.4)
                onBark?(.small)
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
    }

    private func climb(_ d: CGFloat) {
        guard let f = world.window(climbWin) else { fall(); return }
        x = climbSide < 0 ? f.minX : f.maxX
        if y > f.maxY + 10 { fall(); return }   // pencere yukarı kaçtı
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
