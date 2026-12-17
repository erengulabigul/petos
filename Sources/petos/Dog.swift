import AppKit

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
    var runs: Bool {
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
    let name = "Karamel"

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

    // MARK: İç durum

    var bedMode: BedMode = .sleep
    /// Yatağa kendi mi gitti (sabah kendi kalkar); sahibi koyduysa orada kalır
    private var bedAuto = false
    private var morningOut = false
    var trick: Trick = .scratch
    private(set) var trickTime: Double = 0
    private var trickDuration: Double = 1
    var goal: Goal?
    private var goalTime: Double = 0
    private var replan: Double = 0
    private var goalSide: CGFloat = -1
    private var leapTarget: CGPoint?
    private var bowlCooldown: Double = 0
    private var eatTime: Double = 0
    private var eatStart: CGRect?
    private var hungryTalk: Double = 60

    /// 0 tok … 1 çok aç
    var hunger: Double = 0.3
    /// 0 sıkılmış … 1 çok mutlu
    var mood: Double = 0.6
    private var lastAttention: Double = 0

    var hearts: [Heart] = []
    private var heartTimer: Double = 0

    var bodyW: CGFloat { CGFloat(Sprites.gridW) * Sprites.scale }
    var bodyH: CGFloat { CGFloat(Sprites.gridH) * Sprites.scale }
    var half: CGFloat { bodyW / 2 }

    init(world: World) { self.world = world }

    // MARK: - Zaman

    static var hourOverride = ProcessInfo.processInfo.environment["PETOS_HOUR"].flatMap(Int.init)
    var hour: Int { Dog.hourOverride ?? Calendar.current.component(.hour, from: Date()) }
    var isNight: Bool { hour >= 23 || hour < 7 }
    var isEvening: Bool { hour >= 21 && hour < 23 }

    // MARK: - Çizim için

    var center: CGPoint {
        if state == .climbing { return CGPoint(x: x + climbSide * bodyH / 2, y: y - bodyW / 2) }
        return CGPoint(x: x, y: y - bodyH / 2)
    }

    /// Ağzın yeri (CG), top taşırken
    var mouth: CGPoint {
        if state == .climbing { return CGPoint(x: x + climbSide * 8, y: y - bodyW + 4) }
        return CGPoint(x: x + facing * 35, y: y - 36)
    }

    var carrying: Bool { ball?.carried ?? false }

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

    private func advanceWalk(_ distance: CGFloat, run: Bool? = nil) {
        let r = run ?? (running && state == .walking)
        let cycle = r ? Sprites.runCycleDistance : Sprites.cycleDistance
        walkPhase = (walkPhase + Double(distance / cycle)).truncatingRemainder(dividingBy: 1)
    }

    // MARK: - Döngü

    func spawn() {
        if state == .inBed { leaveBed() }
        stopEating()
        dropBall()
        goal = nil
        x = world.screen.midX
        y = world.topLimit + bodyH + 10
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
        hunger = min(1, hunger + dt / 2700)          // ~45 dakikada acıkır
        mood = max(0, mood - dt / 1500)              // ilgilenilmezse ~25 dakikada sıkılır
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
    private func followPlatform() -> Bool {
        guard let pid = platformID else { return false }
        if World.isGround(pid) {
            guard let g = world.ground(pid) else { return false }
            y = g.y
            let b = world.bounds
            x = min(max(x, b.minX + half), b.maxX - half)
            return world.segment(for: pid, at: x) != nil
        }
        guard let f = world.window(pid) else {
            // üstünde durduğu pencere kapandı
            say("Hav?!", for: 1.4)
            onBark?(.small)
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

    private func currentSegment() -> Platform? {
        guard let pid = platformID else { return nil }
        return world.segment(for: pid, at: x)
    }

    // MARK: - Karar verme

    private func decide() {
        if goal != nil { pursue(); return }
        guard let seg = currentSegment() else { fall(); return }

        // ihtiyaçlar
        if hunger > 0.7, bowlCooldown <= 0, bowlRect?() != nil {
            say(["Acıktım!", "Mama vakti!", "Karnım guruldadı..."].randomElement()!)
            onBark?(.whine)
            setGoal(.bowl)
            return
        }
        if isNight, bedRect?() != nil, Double.random(in: 0..<1) < 0.9 {
            say(["Uykum geldi...", "Yatma vakti", "Hıııh... uykum var"].randomElement()!)
            setGoal(.bed)
            return
        }
        let bored = clock - lastAttention > 600 && mood < 0.35
        if bored, Double.random(in: 0..<1) < 0.3 {
            setGoal(.visit(["Benimle oyna!", "Sıkıldım...", "Top atar mısın?", "Hey! Buradayım!"].randomElement()!))
            return
        }

        // numaralar
        let r0 = Double.random(in: 0..<1)
        if r0 < 0.07 + mood * 0.08 {
            let tricks: [(Trick, Double)] = [(.scratch, 3), (.stretch, 2), (.yawn, isEvening || isNight ? 3 : 1.5),
                                             (.tailChase, bored ? 3 : 1 + mood * 2), (.roll, 0.5 + mood * 2)]
            startTrick(weighted(tricks))
            return
        }

        let sleepy = isNight ? 0.55 : isEvening ? 0.2 : 0.07
        let choice = weighted([("adventure", 0.40 * (1 - sleepy)), ("walk", 0.12), ("run", 0.06 + 0.12 * mood),
                               ("idle", 0.15), ("sit", 0.13), ("sleep", sleepy)])
        switch choice {
        case "adventure":
            if tryAdventure(from: seg) { return }
            walk(to: randomX(in: seg))
        case "walk":
            walk(to: randomX(in: seg))
        case "run":
            // coşku anı: segmentin uzak ucuna koş
            let far = abs(seg.x1 - half - x) > abs(x - (seg.x0 + half)) ? seg.x1 - half : seg.x0 + half
            if abs(far - x) > 160 { walk(to: far, run: true) } else { walk(to: randomX(in: seg)) }
        case "idle":
            state = .idle; timer = .random(in: 1...3)
        case "sit":
            state = .sitting; timer = .random(in: 3...7)
        default:
            state = .sleeping; timer = isNight ? .random(in: 30...90) : .random(in: 8...16)
        }
    }

    private func weighted<T>(_ items: [(T, Double)]) -> T {
        let total = items.reduce(0) { $0 + $1.1 }
        var r = Double.random(in: 0..<total)
        for (v, w) in items {
            if r < w { return v }
            r -= w
        }
        return items.last!.0
    }

    private func randomX(in seg: Platform) -> CGFloat {
        let a = seg.x0 + half, b = seg.x1 - half
        return a < b ? .random(in: a...b) : (seg.x0 + seg.x1) / 2
    }

    private func walk(to target: CGFloat, run: Bool? = nil) {
        walkTarget = target
        // uzak hedeflere bazen koşarak gider
        running = run ?? (abs(target - x) > 280 && Double.random(in: 0..<1) < 0.3 + 0.4 * mood)
        if state != .walking { walkPhase = 0 }
        state = .walking
    }

    private struct Option { let plan: Plan; let launchX: CGFloat; let landing: CGPoint }

    /// Bulunduğu yerden yapılabilecek zıplama ve tırmanmalar
    private func adventureOptions(from seg: Platform) -> [Option] {
        var options: [Option] = []
        func inSeg(_ v: CGFloat) -> Bool { v >= seg.x0 + 4 && v <= seg.x1 - 4 }
        func originX(_ id: Int) -> CGFloat { World.isGround(id) ? 0 : (world.window(id)?.minX ?? 0) }

        // Zıplama seçenekleri
        for p in world.platforms where !(p.id == seg.id && p.x0 == seg.x0) && p.x1 - p.x0 >= 50 {
            let up = y - p.y   // pozitif = hedef daha yukarıda
            var pairs: [(CGFloat, CGFloat)] = []   // (kalkış x, iniş x)
            if up > 0 {
                guard up <= maxJumpUp else { continue }
                pairs = [(p.x0 - 35, p.x0 + 30), (p.x1 + 35, p.x1 - 30)]
                if p.x0 < x - 60 && p.x1 > x + 60 && up > 70 {
                    // tam üstümüzde: alt kenarından yukarı zıpla
                    pairs.append((x, min(max(x, p.x0 + 30), p.x1 - 30)))
                }
            } else {
                // kendi kenarımızdan aşağı atla
                let l = min(max(seg.x0 - 45, p.x0 + 20), p.x1 - 20)
                let r = min(max(seg.x1 + 45, p.x0 + 20), p.x1 - 20)
                if l < seg.x0 - 20 { pairs.append((seg.x0 + 8, l)) }
                if r > seg.x1 + 20 { pairs.append((seg.x1 - 8, r)) }
            }
            for (lx, tx) in pairs where inSeg(lx) && abs(tx - lx) <= maxJumpDX
                && tx >= p.x0 && tx <= p.x1 {
                options.append(Option(plan: .jump(platform: p.id, offset: tx - originX(p.id)), launchX: lx,
                                      landing: CGPoint(x: tx, y: p.y)))
            }
        }

        // Tırmanma seçenekleri: önümüzde yükselen bir pencere duvarı
        for (id, f) in world.windows where id != platformID {
            guard y - f.minY > 60, f.maxY >= y - 10 else { continue }
            let lx = f.minX - half - 2
            if inSeg(lx), f.minX > world.bounds.minX + 20,
               world.segment(for: id, at: f.minX + half + 4) != nil {
                options.append(Option(plan: .climb(window: id, side: -1), launchX: lx,
                                      landing: CGPoint(x: f.minX + half + 4, y: f.minY)))
            }
            let rx = f.maxX + half + 2
            if inSeg(rx), f.maxX < world.bounds.maxX - 20,
               world.segment(for: id, at: f.maxX - half - 4) != nil {
                options.append(Option(plan: .climb(window: id, side: 1), launchX: rx,
                                      landing: CGPoint(x: f.maxX - half - 4, y: f.minY)))
            }
        }
        return options
    }

    /// Başka bir pencereye zıplama ya da tırmanma planı yap.
    private func tryAdventure(from seg: Platform) -> Bool {
        guard let pick = adventureOptions(from: seg).randomElement() else { return false }
        take(pick)
        return true
    }

    private func take(_ o: Option, run: Bool? = nil) {
        plan = o.plan
        if abs(o.launchX - x) < 2 { arrived() } else { walk(to: o.launchX, run: run) }
    }

    private func arrived() {
        running = false
        guard let p = plan else {
            if goal != nil {
                state = .idle; timer = 0.05   // hemen bir sonraki adıma
            } else {
                state = .idle; timer = .random(in: 0.5...2)
            }
            return
        }
        plan = nil
        switch p {
        case let .jump(id, offset):
            if World.isGround(id), let g = world.ground(id) {
                launch(to: CGPoint(x: offset, y: g.y))
            } else if let f = world.window(id) {
                launch(to: CGPoint(x: f.minX + offset, y: f.minY))
            } else {
                state = .idle; timer = 0.5
            }
        case let .climb(id, side):
            guard world.window(id) != nil else { state = .idle; timer = 0.5; return }
            climbWin = id
            climbSide = side
            facing = -side
            state = .climbing
            platformID = nil
            rideFrame = nil
        case let .leap(t):
            let target = goal.flatMap { goalPoint($0) } ?? t
            launch(to: target)
            leapTarget = target
        }
    }

    // MARK: - Hedefe gitme

    private func setGoal(_ g: Goal) {
        goal = g
        goalTime = 0
        replan = 0
        leapTarget = nil
        if case .bowl = g, let r = bowlRect?() { goalSide = x < r.midX ? -1 : 1 }
        switch state {
        case .idle, .sitting, .sleeping, .petted, .trick, .walking:
            plan = nil
            state = .idle
            pursue()
        default:
            break   // havada / tırmanırken: inince devam eder
        }
    }

    /// Hedefin ayak hizasındaki noktası (CG)
    private func goalPoint(_ g: Goal) -> CGPoint? {
        switch g {
        case .ball:
            guard let b = ball, b.exists, !b.carried else { return nil }
            return CGPoint(x: b.x, y: b.floorY)
        case .bringBall, .chase, .visit:
            let c = cursor()
            let p = world.platformBelow(c)
            return CGPoint(x: c.x, y: p?.y ?? world.area(at: c.x).groundY)
        case .bowl:
            guard let r = bowlRect?() else { return nil }
            return CGPoint(x: r.midX + goalSide * 32, y: r.maxY)
        case .bed:
            guard let r = bedRect?() else { return nil }
            return CGPoint(x: r.midX, y: r.minY + BedArt.surfaceY)
        }
    }

    /// Hedefe bir adım daha yaklaş
    private func pursue() {
        guard let g = goal else { decide(); return }
        guard let t = goalPoint(g) else { endGoal(); return }
        guard let seg = currentSegment() else { fall(); return }
        let run = g.runs
        let tp = world.platform(at: t)
        let ballFlying = g == .ball && !(ball?.resting ?? false)
        let lo = seg.x0 + 10, hi = seg.x1 - 10

        // 1) aynı yüzeydeyiz (ya da top hâlâ havada): oraya yürü
        if ballFlying || (tp.map { $0.id == seg.id && abs($0.x0 - seg.x0) < 1 } ?? false) {
            let dir: CGFloat = t.x >= x ? 1 : -1
            let stand: CGFloat
            switch g {
            case .ball: stand = t.x - dir * 31
            case .bowl: stand = t.x
            default: stand = t.x - dir * 50
            }
            let sx = min(max(stand, lo), hi)
            if abs(sx - x) < (g == .bowl ? 6 : 12) && !ballFlying {
                reached(g, at: t)
            } else if abs(sx - x) >= 4 {
                plan = nil
                walk(to: sx, run: run)
            } else {
                facing = dir
                state = .idle; timer = 0.15
            }
            return
        }

        // 2) havadaki hedefe (yatak, yükseğe konmuş kap) doğrudan atla
        if tp == nil, let lx = leapLaunchX(to: t, seg: seg) {
            take(Option(plan: .leap(t), launchX: lx, landing: t), run: run)
            return
        }

        // 3) hedefin olduğu yüzeye zıpla, yoksa en çok yaklaştıran hamleyi yap
        let opts = adventureOptions(from: seg)
        func h(_ p: CGPoint) -> CGFloat { abs(p.x - t.x) + 1.7 * abs(p.y - t.y) }
        if let tp, let direct = opts.filter({ abs($0.landing.y - tp.y) < 2 && $0.landing.x >= tp.x0 && $0.landing.x <= tp.x1 })
            .min(by: { h($0.landing) < h($1.landing) }) {
            take(direct, run: run)
            return
        }
        let here = h(CGPoint(x: x, y: y))
        if let best = opts.min(by: { h($0.landing) < h($1.landing) }), h(best.landing) < here - 40 {
            take(best, run: run)
            return
        }
        // 4) yaklaşamıyor: hedefe en yakın yerde bekle, sonra yeniden dene
        let sx = min(max(t.x, lo + half / 2), hi - half / 2)
        if abs(sx - x) > 8 {
            plan = nil
            walk(to: sx, run: run)
        } else {
            facing = t.x >= x ? 1 : -1
            state = .sitting; timer = 1.2
        }
    }

    private func leapLaunchX(to t: CGPoint, seg: Platform) -> CGFloat? {
        let up = y - t.y
        guard up <= maxJumpUp else { return nil }
        let lo = seg.x0 + 10, hi = seg.x1 - 10
        guard lo < hi else { return nil }
        if t.y > y + 8 {
            // hedef aşağıda: kendi kenarımızdan dışarı doğru atlamalıyız
            if t.x < seg.x0 - 20 { return abs(t.x - lo) <= maxJumpDX ? lo : nil }
            if t.x > seg.x1 + 20 { return abs(t.x - hi) <= maxJumpDX ? hi : nil }
            return nil
        }
        let side: CGFloat = t.x >= x ? -1 : 1
        let lx = min(max(t.x + side * 70, lo), hi)
        return abs(t.x - lx) <= 300 ? lx : nil
    }

    private func reached(_ g: Goal, at t: CGPoint) {
        switch g {
        case .ball:
            facing = t.x >= x ? 1 : -1
            pickUpBall()
        case .bringBall:
            facing = cursor().x >= x ? 1 : -1
            if let b = ball, b.carried {
                b.drop(at: mouth, vx: facing * 70)
            }
            goal = nil
            mood = min(1, mood + 0.15)
            lastAttention = clock
            say(["Yine at!", "Bir daha!", "Getirdim!", "Hav! Al bakalım!"].randomElement()!, for: 2)
            onBark?(.double)
            state = .sitting; timer = 3
        case .bowl:
            if let r = bowlRect?() { facing = r.midX >= x ? 1 : -1 }
            if (bowlFood?() ?? 0) > 0 {
                startEating()
            } else {
                say(["Mama?", "Kabım boş...", "Doldurur musun?"].randomElement()!, for: 2.2)
                onBark?(.whine)
                state = .sitting; timer = 6
            }
        case .bed:
            enterBed(auto: true)
        case .chase:
            facing = cursor().x >= x ? 1 : -1
            goal = nil
            mood = min(1, mood + 0.1)
            lastAttention = clock
            say(["Hav!", "Yakaladım!", "Hav hav!"].randomElement()!, for: 1.2)
            onBark?(.small)
            state = .sitting; timer = 2.5
        case let .visit(msg):
            facing = cursor().x >= x ? 1 : -1
            goal = nil
            say(msg, for: 3.5)
            onBark?(.whine)
            state = .sitting; timer = 3.5
        }
    }

    private func endGoal() {
        goal = nil
        leapTarget = nil
        if [.idle, .walking, .sitting].contains(state) {
            plan = nil
            state = .idle; timer = 0.6
        }
    }

    private func giveUp() {
        guard let g = goal else { return }
        switch g {
        case .ball, .bringBall:
            dropBall()
            say("Ulaşamıyorum...", for: 2); onBark?(.whine)
        case .bowl:
            bowlCooldown = 120
            say("Mamaya ulaşamıyorum...", for: 2); onBark?(.whine)
        case .bed:
            say("Yatağıma gidemiyorum...", for: 2)
        case let .visit(msg):
            say(msg, for: 3)
        case .chase:
            break
        }
        endGoal()
    }

    // MARK: - Top

    /// Top atıldı
    func ballThrown() {
        lastAttention = clock
        switch state {
        case .inBed:
            if bedMode != .sleep { say("Hav! Top!", for: 1.2); onBark?(.small) }
            return
        case .held, .eating:
            return
        case .sleeping:
            if Bool.random() { return }   // bazen duymaz
        default:
            break
        }
        if goal == .ball || goal == .bringBall { return }
        mood = min(1, mood + 0.05)
        say(["Top!", "Hav hav!", "Benim!"].randomElement()!, for: 1.2)
        onBark?(.double)
        setGoal(.ball)
    }

    private func pickUpBall() {
        guard let b = ball, b.exists, !b.carried, !b.held else { endGoal(); return }
        b.carried = true
        say(["Buldum!", "Hap!"].randomElement()!, for: 1)
        goal = .bringBall
        goalTime = 0
        state = .idle; timer = 0.25
    }

    /// Havadaki topu ağzıyla yakala
    private func catchFlyingBall() {
        guard goal == .ball, let b = ball, b.exists, !b.carried, !b.held, !b.resting else { return }
        guard [.walking, .idle, .airborne, .sitting].contains(state) else { return }
        let m = mouth
        if hypot(b.x - m.x, b.y - m.y) < 24 {
            b.carried = true
            say("Yakaladım!", for: 1.2)
            goal = .bringBall
            goalTime = 0
            if state != .airborne { state = .idle; timer = 0.3 }
        }
    }

    /// Ağzındaki topu düşür
    func dropBall() {
        guard let b = ball, b.carried else { return }
        b.drop(at: mouth, vx: facing * 40)
    }

    // MARK: - İmleç

    private var samples: [(p: CGPoint, t: Double)] = []
    private var stillTime: Double = 0
    private var petAccum: CGFloat = 0
    private var lastPet: Double = -10
    private var shakeCooldown: Double = 0

    /// Her karede fare konumu (CG). buttons: bir tuş basılı mı
    func trackMouse(_ m: CGPoint, buttons: Bool, dt: Double) {
        let prev = samples.last?.p ?? m
        let step = hypot(m.x - prev.x, m.y - prev.y)
        samples.append((m, clock))
        samples.removeAll { clock - $0.t > 0.7 }
        stillTime = step < 1.5 ? stillTime + dt : 0
        shakeCooldown -= dt

        // imleci dog'un yanında hızlı hızlı sallamak
        if shakeCooldown <= 0, samples.count > 8, !buttons {
            var path: CGFloat = 0, rev = 0, lastDir: CGFloat = 0
            for i in 1..<samples.count {
                let dx = samples[i].p.x - samples[i - 1].p.x
                path += hypot(dx, samples[i].p.y - samples[i - 1].p.y)
                if abs(dx) > 3 {
                    let d: CGFloat = dx > 0 ? 1 : -1
                    if lastDir != 0 && d != lastDir { rev += 1 }
                    lastDir = d
                }
            }
            let c = center
            if path > 650, rev >= 3, hypot(m.x - c.x, m.y - c.y) < 320 {
                shakeCooldown = 6
                cursorShaken()
            }
        }

        // yavaşça üstünde gezdirmek = okşamak
        let c = center
        let over = abs(m.x - c.x) < 46 && abs(m.y - (c.y + 4)) < 34
        let speed = step / CGFloat(max(dt, 0.001))
        if over && !buttons && speed > 15 && speed < 1100 {
            petAccum += step
        } else {
            petAccum = max(0, petAccum - CGFloat(dt) * 80)
        }
        if petAccum > 140 {
            petAccum = 120
            pet()
        }
        if clock - lastPet > 1.0 {
            if state == .petted { state = .sitting; timer = 1.5 }
            if state == .inBed && bedMode == .happy { bedMode = .lie; timer = 4 }
        }
    }

    private func cursorShaken() {
        guard goal == nil || goal == .chase else { return }
        switch state {
        case .idle, .walking, .sitting, .petted, .trick: break
        case .sleeping: if Bool.random() { return }
        default: return
        }
        lastAttention = clock
        if goal == nil {
            say(["Hav hav!", "Yakalayacağım!", "Oyun!"].randomElement()!, for: 1.2)
            onBark?(.double)
        }
        setGoal(.chase)
    }

    /// Kovalarken imleç durdu mu
    var cursorStill: Bool { stillTime > 0.7 }

    private func pet() {
        lastPet = clock
        lastAttention = clock
        mood = min(1, mood + 0.01)
        switch state {
        case .inBed:
            if bedMode != .happy {
                bedMode = .happy
                say(["Ohh...", "Mmm...", "Çok güzel!"].randomElement()!, for: 1.6)
            }
            timer = max(timer, 3)
        case .idle, .sitting, .walking, .sleeping, .trick:
            if let g = goal {
                switch g {
                case .chase, .visit: break
                default: return          // top / mama peşindeyken okşanmayı umursamaz
                }
            }
            goal = nil
            plan = nil
            running = false
            state = .petted
            say(["Ohh, çok güzel!", "Mmm...", "Kaşı kaşı!", "Daha daha!"].randomElement()!, for: 1.6)
        default:
            break
        }
    }

    private func updateHearts(_ dt: Double) {
        for i in hearts.indices { hearts[i].age += dt }
        hearts.removeAll { $0.age > 1.4 }
        let happy = state == .petted || (state == .inBed && bedMode == .happy)
        guard happy else { return }
        heartTimer -= dt
        if heartTimer <= 0 {
            heartTimer = 0.45
            hearts.append(Heart(dx: .random(in: -22...22), age: 0))
        }
    }

    // MARK: - Mama

    /// Kap dolduruldu
    func bowlFilled() {
        lastAttention = clock
        mood = min(1, mood + 0.05)
        if goal == .bowl, state == .sitting {
            timer = 0.1          // kabın yanında bekliyordu
        } else if hunger > 0.35, goal == nil, [.idle, .walking, .sitting, .sleeping].contains(state) {
            say(["Mama!", "Hav! Mama!"].randomElement()!, for: 1.2)
            onBark?(.single)
            setGoal(.bowl)
        }
    }

    private func startEating() {
        goal = nil
        state = .eating
        eatTime = 0
        eatStart = bowlRect?()
        onEating?(true)
    }

    private func stopEating() {
        guard state == .eating else { return }
        onEating?(false)
        state = .idle
    }

    private func updateEating(_ dt: Double) {
        guard let r = bowlRect?(), let s = eatStart, abs(r.minX - s.minX) + abs(r.minY - s.minY) < 12 else {
            onEating?(false); fall(); return   // kap çekildi
        }
        x = r.midX - facing * 32
        y = r.maxY
        let before = Int(eatTime / 1.6)
        eatTime += dt
        if Int(eatTime / 1.6) > before {
            eatFood?()
            hunger = max(0, hunger - 0.35)
        }
        if eatTime > 5 || (bowlFood?() ?? 0) == 0 {
            onEating?(false)
            hunger = (bowlFood?() ?? 0) == 0 && eatTime < 4.8 ? hunger : 0
            mood = min(1, mood + 0.2)
            say(["Mmm! Çok güzeldi!", "Doydum!", "Teşekkürler!"].randomElement()!, for: 2)
            onBark?(.small)
            let p = world.platform(at: CGPoint(x: x, y: y))
            if let p {
                platformID = p.id
                rideFrame = World.isGround(p.id) ? nil : world.window(p.id)
                state = .sitting; timer = 2
            } else {
                fall()
            }
        }
    }

    // MARK: - Numaralar

    func startTrick(_ t: Trick) {
        guard platformID != nil else { return }
        trick = t
        trickTime = 0
        switch t {
        case .scratch: trickDuration = 2.2
        case .stretch: trickDuration = 1.8
        case .yawn: trickDuration = 1.5; say("Haaaauuu...", for: 1.4)
        case .alert: trickDuration = 1.6
        case .tailChase: trickDuration = 2.6; say(["Kuyruğum!", "Dur yakalayacağım!"].randomElement()!, for: 1.4)
        case .roll: trickDuration = 3.2
        }
        plan = nil
        running = false
        state = .trick
    }

    private func updateTrick(_ dt: Double) {
        trickTime += dt
        if trick == .tailChase {
            // kendi etrafında dön
            facing = Int(trickTime / 0.3) % 2 == 0 ? 1 : -1
            let step = 90 * CGFloat(dt)
            x += facing * step
            advanceWalk(step, run: true)
        }
        if trick == .roll && abs(trickTime - 0.6) < dt { say("Karnımı kaşı!", for: 1.8) }
        guard trickTime >= trickDuration else { return }
        switch trick {
        case .tailChase:
            say(["Yakalayamadım!", "Başım döndü..."].randomElement()!, for: 1.6)
            state = .sitting; timer = 1.5
        case .roll:
            state = .sitting; timer = 1.2
        case .stretch where morningOut:
            morningOut = false
            startTrick(.yawn)
        default:
            state = .idle; timer = 0.4
        }
    }

    // MARK: - Mac olayları

    /// Bir bildirim geldi
    func notified() {
        switch state {
        case .inBed:
            guard bedMode != .sleep else { return }
            bedMode = .sit; timer = 3
        case .idle, .walking, .sitting, .petted, .sleeping:
            guard goal == nil else { break }
            startTrick(.alert)
            facing = 1          // bildirimler sağ üstten gelir
        case .trick:
            break
        default:
            return
        }
        say(["Hav! Bildirim!", "Hav! Bir şey geldi!", "Hav hav!"].randomElement()!, for: 1.6)
        onBark?(.single)
    }

    /// Uzun süredir bilgisayar başındasın
    func remindBreak() {
        let msg = ["Mola ver, oynayalım!", "Biraz dinlen!", "Hadi mola!"].randomElement()!
        switch state {
        case .inBed:
            bedMode = .sit; timer = 4
            say(msg, for: 4); onBark?(.whine)
        case .held, .eating:
            say(msg, for: 3)
        default:
            if goal == .ball || goal == .bringBall { say(msg, for: 3); return }
            setGoal(.visit(msg))
        }
    }

    // MARK: - Fizik

    private func launch(to t: CGPoint) {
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

    // MARK: - Yatak

    /// Bırakıldığı yer yatağın üstündeyse yatağa girer
    func tryEnterBed() -> Bool {
        guard let r = bedRect?() else { return false }
        let c = CGPoint(x: x, y: y - bodyH / 2)
        guard r.insetBy(dx: -12, dy: -45).contains(c) else { return false }
        enterBed(auto: false)
        return true
    }

    func enterBed(auto: Bool = false) {
        guard bedRect?() != nil else { return }
        stopEating()
        dropBall()
        goal = nil
        leapTarget = nil
        state = .inBed
        bedAuto = auto
        plan = nil; running = false
        platformID = nil; rideFrame = nil
        vx = 0; vy = 0
        bedMode = auto ? .sleep : .lie
        timer = auto ? .random(in: 30...60) : .random(in: 2...4)
        if !auto { say(["Yatağım!", "Ohh, rahat...", "Burası benim yerim"].randomElement()!, for: 1.6) }
        onBedChange?(true)
    }

    func leaveBed() {
        guard state == .inBed else { return }
        state = .idle
        bedAuto = false
        onBedChange?(false)
    }

    private func updateBed(_ dt: Double) {
        // yatakta kalır; yatak taşınırsa onunla gider
        guard let r = bedRect?() else { leaveBed(); fall(); return }
        x = r.midX + facing * 4
        y = r.minY + BedArt.surfaceY
        timer -= dt

        // sabah: kendi geldiyse kalkar
        if bedAuto && !isNight && !isEvening && bedMode != .sit && timer > 3 {
            bedMode = .sit; timer = 2.5
            say(["Günaydın!", "Sabah oldu!", "Hav! Günaydın!"].randomElement()!, for: 2)
            morningOut = true
            return
        }
        if hunger > 0.8 && bedMode != .sleep {
            hungryTalk -= dt
            if hungryTalk <= 0 {
                hungryTalk = 90
                say("Acıktım...", for: 2); onBark?(.whine)
            }
        }
        guard timer <= 0 else { return }
        if morningOut && bedMode == .sit {
            // yataktan zıplayıp çık
            leaveBed()
            morningOut = true
            vx = facing * 160; vy = -520
            state = .airborne
            return
        }
        pickBedMode()
    }

    private func pickBedMode() {
        let r = Double.random(in: 0..<1)
        let sleepP = isNight ? 0.85 : isEvening ? 0.65 : 0.5
        if r < sleepP {
            bedMode = .sleep; timer = isNight ? .random(in: 40...120) : .random(in: 10...24)
        } else if r < sleepP + (1 - sleepP) * 0.7 {
            bedMode = .lie; timer = .random(in: 4...10)
        } else {
            bedMode = .sit; timer = .random(in: 3...6)
        }
    }

    /// Yataktayken tıklanınca: tepki verir ama yatakta kalır
    private func pokeInBed() {
        lastAttention = clock
        if bedMode == .sleep {
            say(["Hı? Uyuyordum...", "Grrr... uyuyordum", "Hmmrrr"].randomElement()!)
            onBark?(.growl)
            bedMode = .lie; timer = .random(in: 3...6)
            return
        }
        switch Int.random(in: 0..<10) {
        case 0..<4:
            let barks: [(String, BarkKind)] = [("Hav!", .single), ("Hav hav!", .double), ("Arf!", .small)]
            let (text, kind) = barks.randomElement()!
            say(text, for: 1.2); onBark?(kind)
            bedMode = .sit; timer = 2
        case 4..<7:
            say(["Ben \(name)!", "Burası çok rahat!", "\(name) dinleniyor 🐾"].randomElement()!)
        default:
            say([hunger > 0.6 ? "Mama?" : "Kaşı beni!", "Uykum geldi...", "Kaşı beni!"].randomElement()!, for: 2)
            onBark?(.whine)
        }
    }

    // MARK: - Etkileşim

    func say(_ text: String, for seconds: Double = 1.8) {
        speech = text
        speechTimer = seconds
    }

    /// Köpeğe tıklanınca: bazen havlar ve zıplar, bazen adını söyler, bazen kuyruk sallar.
    func poke() {
        lastAttention = clock
        mood = min(1, mood + 0.03)
        if state == .inBed { pokeInBed(); return }
        if state == .sleeping {
            say(["Hı? Uyuyordum...", "Grrr... uyuyordum", "Hmmrrr"].randomElement()!)
            onBark?(.growl)
            state = .idle; timer = 1.5
            return
        }
        guard goal == nil, [.idle, .walking, .sitting, .petted].contains(state) else {
            say(["Hav!", "Wuuu!"].randomElement()!, for: 1)
            onBark?(.small)
            return
        }
        plan = nil
        running = false
        switch Int.random(in: 0..<10) {
        case 0..<4:
            let barks: [(String, BarkKind)] = [("Hav!", .single), ("Hav hav!", .double), ("HAV!", .loud), ("Arf!", .small)]
            let (text, kind) = barks.randomElement()!
            say(text, for: 1.2)
            onBark?(kind)
            vx = 0; vy = -380
            state = .airborne
            platformID = nil
            rideFrame = nil
        case 4..<7:
            say(["Ben \(name)!", "\(name) 🐾", "Adım \(name)!", "\(name) burada!"].randomElement()!)
            state = .sitting; timer = 2
        default:
            // istekler: üzgün inleme
            say([hunger > 0.6 ? "Mama?" : "Oyna benimle!", "Oyna benimle!", "Top atar mısın?", "Sıkıldım...", "Kaşı beni!"].randomElement()!, for: 2)
            onBark?(.whine)
            state = .sitting; timer = 2.2
        }
    }

    func grab() {
        lastAttention = clock
        leaveBed()
        stopEating()
        dropBall()
        goal = nil
        leapTarget = nil
        morningOut = false
        // kucağa alınınca bazen hırlar, bazen inler
        if Bool.random() {
            say("Grrr...", for: 1.4); onBark?(.growl)
        } else {
            say(["Bırak beni!", "Iıııh..."].randomElement()!, for: 1.4); onBark?(.whine)
        }
        state = .held
        plan = nil
        platformID = nil
        rideFrame = nil
    }

    func hold(at p: CGPoint) {
        x = p.x
        y = p.y + bodyH / 2
    }

    func release(velocity v: CGVector) {
        vx = max(-1500, min(1500, v.dx))
        vy = max(-1500, min(1500, v.dy))
        if abs(vx) > 20 { facing = vx > 0 ? 1 : -1 }
        state = .airborne
        _ = tryEnterBed()
    }
}
