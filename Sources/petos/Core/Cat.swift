import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

// Reçel: Karamel'in ev arkadaşı, uykucu ve nazlı bir İran kedisi.
// Çok uyur, pencerelerin üstüne çıkıp güneşlenir, kendini yalar, ağır ağır yürür.
// Biraz huysuzdur: Karamel dinlenirken üstüne gelirse tıslar, gerekirse pati atar.
// Uzun süre sevilince de "yeter" deyip pati atar.

enum CatState {
    case idle, walking, sitting, loafing, sleeping, grooming, stretching, yawning
    case hissing, swatting, petted, airborne, held
    case eating, inBed, brushed
}

/// Reçel inince yapılacak bakım
enum CatCare { case brush, treat }

final class Cat {
    let world: World
    /// Karamel (tıslayınca tepki verir; gece / sessiz mod onun ayarlarından okunur)
    weak var dog: Dog?
    /// Karamel gizlendi (ekranda yok): onunla ilgilenmez
    var dogAway = false
    static let name = "Reçel"

    // Konum = ayakların orta noktası, CG koordinatları
    var x: CGFloat = 0, y: CGFloat = 0
    var vx: CGFloat = 0, vy: CGFloat = 0
    var facing: CGFloat = -1
    var state: CatState = .airborne
    var platformID: Int?
    var rideFrame: CGRect?
    var timer: Double = 0
    var walkTarget: CGFloat = 0
    var walkPhase = 0.0
    var anim = 0.0
    private(set) var clock = 0.0
    var speech: String?
    var speechTimer = 0.0
    var hearts: [Heart] = []
    var heartTimer = 0.0

    /// Pencerenin üstünde güneşleniyor
    var sunning = false
    /// Varınca bu pencereye zıplayacak (platform, iniş x'i)
    var jumpPlan: (platform: Int, x: CGFloat)?
    /// Karamel'in yanına gidiyor (varınca yanına kıvrılır / oturur)
    var toDog = false
    /// En son ne zaman tısladı / pati attı
    var lastHiss: Double = -100
    /// Tıslayınca dinlenmeye döneceği hâl
    var afterHiss: CatState = .loafing
    var swatAfterHiss = false
    /// Sevme
    var petAccum: CGFloat = 0
    var lastPet: Double = -10
    var petStart: Double = 0
    var lastPurr: Double = -10
    var lastMouse: CGPoint?
    /// Uyuduğu toplam süre bitince gerinir
    var sleptLong = false

    // bakım
    var needs = CatNeeds()
    var goal: CatGoal?
    /// Koşuyor (lazer)
    var running = false
    var bowlCooldown = 0.0
    var eatingTreat = false
    var eatStart: CGRect?
    var eatTime = 0.0, nextBite = 0.0, bites = 0
    var finishEatingAt: Double?
    /// Hangi yatakta (nil = yatakta değil)
    var inBed: CatBedKind?
    /// Zıplayıp bu yatağa iniyor
    var bedLanding: CatBedKind?
    /// Yatakta gözleri açık dinleniyor
    var bedAwake = false
    var pendingCare: CatCare?
    var brushTime = 0.0, brushDone = false
    /// Taranırken uçuşan tüyler
    var tufts: [Heart] = []
    var tuftTimer = 0.0
    var laserSince: Double?
    var laserRestUntil = -100.0
    var lastNag = -1000.0

    var dice: () -> Double = { Double.random(in: 0..<1) }
    var onSound: ((BarkKind) -> Void)?
    /// Sevildi (günlük için)
    var onPetted: (() -> Void)?
    /// Günlüğe bir şey yaz (mama, tarama, ödül…)
    var onDiary: ((WritableKeyPath<DayLog, Int>) -> Void)?
    /// Minder, Karamel'in yatağı (görünür ve boşsa), kap: ekrandaki yerleri (CG)
    var bedRect: (() -> CGRect?)?
    var dogBedRect: (() -> CGRect?)?
    var bowlRect: (() -> CGRect?)?
    var bowlFood: (() -> Int)?
    var eatFood: (() -> Void)?
    var onEating: ((Bool) -> Void)?
    var onBedChange: (() -> Void)?
    /// Lazer noktası (açıksa)
    var laserPoint: (() -> CGPoint?)?
    var onLaserPounce: ((CGFloat) -> Void)?

    let gravity: CGFloat = 1900
    let walkSpeed: CGFloat = 24
    let runSpeed: CGFloat = 105
    let maxJumpUp: CGFloat = 260
    /// Karamel bu kadar yaklaşırsa huysuzlanır
    static let personalSpace: CGFloat = 58
    static let hissCooldown: Double = 15
    /// Bu kadar saniyeden uzun sevilince pati atar
    static let petPatience: Double = 7

    var bodyW: CGFloat { CGFloat(Sprites.gridW) * Sprites.scale }
    var bodyH: CGFloat { CGFloat(Sprites.gridH) * Sprites.scale }
    /// Görünen gövdenin yarı genişliği
    let half: CGFloat = 32

    init(world: World) { self.world = world }

    var quiet: Bool { dog?.quiet ?? false }
    var isNight: Bool { dog?.isNight ?? false }

    // MARK: - Çizim için

    var center: CGPoint { CGPoint(x: x, y: y - bodyH / 2) }

    var hitBox: CGRect {
        let tall = [.sitting, .grooming, .yawning, .petted, .swatting, .brushed].contains(state)
        let h: CGFloat = tall ? 58 : state == .inBed ? 38 : 48
        return CGRect(x: x - half, y: y - h, width: half * 2, height: h)
    }

    var isLively: Bool {
        if !hearts.isEmpty || !tufts.isEmpty || speech != nil { return true }
        switch state {
        case .walking, .airborne, .held, .hissing, .swatting, .grooming, .petted, .stretching, .yawning,
             .eating, .brushed: return true
        default: return false
        }
    }

    var frame: CatFrame {
        switch state {
        case .walking: return .walk(Int(walkPhase * Double(CatArt.walkFrames)) % CatArt.walkFrames)
        case .idle:
            if anim.truncatingRemainder(dividingBy: 4.3) < 0.15 { return .blink }
            return .stand(Int(anim / 0.7) % 2)
        case .sitting: return .sit(Int(anim / 0.9) % 2)
        case .loafing: return .loaf(sunning || anim.truncatingRemainder(dividingBy: 6) > 3.5 ? 1 : 0)
        case .sleeping: return .sleep(Int(anim / 1.6) % 2)
        case .grooming: return .groom(Int(anim / 0.32) % 2)
        case .stretching: return .stretch
        case .yawning: return .yawn
        case .hissing: return .hiss
        case .swatting: return .swat(Int(anim / 0.16) % 2)
        case .petted: return .purr(Int(anim / 0.6) % 2)
        case .airborne: return .jump
        case .held: return .held
        case .eating: return .eat(Int(anim / (eatingTreat ? 0.26 : 0.34)) % 2)
        case .brushed: return .purr(Int(anim / 0.6) % 2)
        case .inBed:
            if purringInBed { return .loaf(1) }
            if bedAwake { return .loaf(anim.truncatingRemainder(dividingBy: 5) < 0.2 ? 1 : 0) }
            return .sleep(Int(anim / 1.6) % 2)
        }
    }

    /// Yatakta sevilirken
    var purringInBed: Bool { state == .inBed && clock - lastPet < 1.2 }
    /// Uyuyor (Zz çizilir)
    var asleep: Bool { state == .sleeping || (state == .inBed && !bedAwake && !purringInBed) }

    // MARK: - Döngü

    /// Ekranın üstünden düşerek gelir (Karamel'in biraz uzağına)
    func spawn(near px: CGFloat? = nil) {
        let a = world.area(at: px ?? world.screen.midX)
        let base = px ?? a.frame.midX
        let side: CGFloat = base + 160 < a.frame.maxX - half ? 1 : -1
        x = min(max(base + side * 160, a.frame.minX + half), a.frame.maxX - half)
        y = a.topY + bodyH + 10
        vx = 0; vy = 0
        jumpPlan = nil
        toDog = false
        goal = nil
        running = false
        if inBed != nil { inBed = nil; onBedChange?() }
        bedLanding = nil
        if state == .eating, !eatingTreat { onEating?(false) }
        fall()
    }

    func update(_ dt: Double) {
        anim += dt
        clock += dt
        if speechTimer > 0 {
            speechTimer -= dt
            if speechTimer <= 0 { speech = nil }
        }
        updateHearts(dt)
        needs.advance(dt)
        if bowlCooldown > 0 { bowlCooldown -= dt }
        let d = CGFloat(min(dt, 0.05))
        switch state {
        case .held:
            return
        case .airborne:
            physics(d)
            return
        case .inBed:
            updateBed(dt)
            return
        default:
            break
        }
        guard followPlatform() else {
            if state == .eating { stopEating() }
            goal = nil; running = false
            fall(); return
        }
        if state == .eating { updateEating(dt); return }
        if state == .brushed { updateBrush(dt) }
        if state == .petted, clock - lastPet > 1.2 {
            state = .loafing; timer = .random(in: 6...14)
        }
        if state == .walking {
            followLaser()
        }
        if state == .walking {
            let dx = walkTarget - x
            if abs(dx) < 2 {
                arrived()
            } else {
                facing = dx > 0 ? 1 : -1
                let step = min(abs(dx), (running ? runSpeed : walkSpeed) * d)
                x += facing * step
                walkPhase = (walkPhase + Double(step / CatArt.cycleDistance)).truncatingRemainder(dividingBy: 1)
            }
        } else if state != .petted {
            timer -= dt
            if timer <= 0 { finished() }
        }
        watchDog()
    }

    /// Bir hâlin süresi doldu
    private func finished() {
        switch state {
        case .hissing:
            if swatAfterHiss, let dog, abs(dog.x - x) < Cat.personalSpace + 10 { swat(); return }
            settle(afterHiss)
        case .swatting:
            if Bool.random() { say(["Hıh. 😒", "Hıh! 😼"].randomElement()!, for: 1.4) }
            settle(afterHiss)
        case .sleeping where sleptLong:
            sleptLong = false
            state = Bool.random() ? .stretching : .yawning
            timer = 1.6
        case .brushed:
            settle(.loafing)
        default:
            decide()
        }
    }

    func settle(_ s: CatState) {
        state = s
        timer = s == .sleeping ? .random(in: 20...50) : .random(in: 6...14)
    }

    // MARK: - Karar

    func decide() {
        guard let seg = currentSegment() else { fall(); return }
        jumpPlan = nil
        toDog = false
        goal = nil
        running = false
        let night = isNight
        let onWindow = platformID.map { !World.isGround($0) } ?? false

        if quiet {
            // Karamel sessizken o da kıpırdamaz
            state = Bool.random() ? .sleeping : .loafing
            timer = .random(in: 30...60)
            return
        }
        // kırmızı nokta!
        if laserActive, chaseLaser(seg) { return }
        // acıktı: kabına gider
        if needs.isHungry, bowlCooldown <= 0, bowlRect?() != nil, go(.bowl, from: seg) {
            if goal == .bowl {
                say(["Mama vakti 😺", "Acıktım, miyav! 😿", "Karnım aç 😾"].randomElement()!, for: 1.8)
                onSound?(.meow)
            }
            return
        }
        // güneşlenirken pek kalkmak istemez; kalkarsa aşağı atlar
        if onWindow {
            if dice() < (sunning ? 0.7 : 0.35) {
                rest(sun: true)
            } else {
                hopDown(seg)
            }
            return
        }
        // keyfi kaçtı: ilgi ister (kendi usulünce)
        if needs.isGrumpy, clock - lastNag > 300, dice() < 0.35 {
            lastNag = clock
            say(["Kimse benimle ilgilenmiyor 😿", "Sev beni. Hemen. 😾", "Miyaaav! (ilgi istiyor)", "Canım sıkıldı 😾"].randomElement()!, for: 2.4)
            onSound?(.meow)
            state = .sitting; timer = .random(in: 6...10)
            return
        }
        let choice = weighted([
            ("sleep", night ? 0.6 : 0.24), ("loaf", 0.2), ("sit", 0.1), ("groom", 0.12 + 0.15 * needs.mess),
            ("walk", night ? 0.04 : 0.14), ("sun", night ? 0 : 0.1), ("steal", night ? 0 : 0.035), ("dog", 0.08),
        ])
        switch choice {
        case "steal":
            if !go(.bed(.dog), from: seg) { rest(sun: false) }
        case "sun":
            if !planSunbath(from: seg) { walk(to: randomX(in: seg)) }
        case "dog":
            if !goToDog(seg) { rest(sun: false) }
        case "walk":
            walk(to: randomX(in: seg))
        case "groom":
            state = .grooming; timer = .random(in: 3...6)
            needs.tidy(0.03)
        case "sit":
            state = .sitting; timer = .random(in: 5...10)
        case "loaf":
            state = .loafing; timer = .random(in: 10...25)
        default:
            // uykusu geldi: çoğunlukla minderine gider
            if bedRect?() != nil, dice() < (night ? 0.9 : 0.6), go(.bed(.own), from: seg) { return }
            state = .sleeping
            timer = night ? .random(in: 90...240) : .random(in: 25...70)
            sleptLong = true
        }
    }

    private func rest(sun: Bool) {
        if sun, Bool.random() {
            state = .sleeping; timer = .random(in: 40...120); sleptLong = true
        } else {
            state = .loafing; timer = .random(in: 15...40)
        }
        if sun, sunning, dice() < 0.15 { say(["Güneş tam burada ☀️", "Mmm, sıcacık ☀️"].randomElement()!, for: 2) }
    }

    func weighted<T>(_ items: [(T, Double)]) -> T {
        let total = items.reduce(0) { $0 + $1.1 }
        var r = dice() * total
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

    func walk(to target: CGFloat) {
        walkTarget = target
        if state != .walking { walkPhase = 0 }
        state = .walking
    }

    /// Altındaki ya da yanındaki bir pencerenin üstüne çıkıp güneşlenmeyi planla
    func planSunbath(from seg: Platform) -> Bool {
        var best: (Platform, CGFloat, CGFloat, CGFloat)?   // platform, kalkış, iniş, mesafe
        for p in world.platforms where !World.isGround(p.id) && p.x1 - p.x0 >= 90 {
            let up = y - p.y
            guard up > 40, up <= maxJumpUp else { continue }
            let land = min(max(x, p.x0 + 40), p.x1 - 40)
            let launch = min(max(land, seg.x0 + half), seg.x1 - half)
            guard abs(launch - land) < 110 else { continue }
            let cost = abs(launch - x)
            if best == nil || cost < best!.3 { best = (p, launch, land, cost) }
        }
        guard let (p, launch, land, _) = best else { return false }
        jumpPlan = (p.id, land - (world.window(p.id)?.minX ?? 0))
        if abs(launch - x) < 2 { arrived() } else { walk(to: launch) }
        return true
    }

    /// Karamel'in yanına git: uyuyorsa yanına kıvrılır
    func goToDog(_ seg: Platform) -> Bool {
        guard let dog, !dogAway, dog.platformID == platformID, dog.x >= seg.x0, dog.x <= seg.x1 else { return false }
        let side: CGFloat = x < dog.x ? -1 : 1
        var tx = dog.x + side * 82
        if tx < seg.x0 + half || tx > seg.x1 - half { tx = dog.x - side * 82 }
        guard tx >= seg.x0 + half, tx <= seg.x1 - half else { return false }
        toDog = true
        if abs(tx - x) < 2 { arrived() } else { walk(to: tx) }
        return true
    }

    func hopDown(_ seg: Platform) {
        // yakın kenara yürü, oradan aşağı atla
        let left = abs(x - seg.x0) < abs(seg.x1 - x)
        walk(to: left ? seg.x0 + 6 : seg.x1 - 6)
        jumpPlan = (Int.min, left ? -1 : 1)
    }

    func arrived() {
        if let g = goal { reach(g); return }
        if let j = jumpPlan {
            jumpPlan = nil
            if j.platform == Int.min {
                // pencereden aşağı
                facing = j.x
                vx = facing * 70; vy = -220
                state = .airborne; platformID = nil; rideFrame = nil
                sunning = false
                return
            }
            if let f = world.window(j.platform) {
                let tx = f.minX + j.x
                launch(to: CGPoint(x: tx, y: f.minY))
                return
            }
        }
        if toDog, let dog, !dogAway {
            toDog = false
            facing = dog.x > x ? 1 : -1
            let dogResting = [.sleeping, .lying, .inBed].contains(dog.state)
            if dogResting {
                state = .sleeping; timer = .random(in: 40...90); sleptLong = true
            } else {
                state = Bool.random() ? .sitting : .loafing; timer = .random(in: 8...16)
            }
            return
        }
        state = dice() < 0.5 ? .sitting : .idle
        timer = .random(in: 2...5)
    }

    // MARK: - Karamel

    /// Karamel dinlenirken üstüne gelirse tıslar; durmazsa pati atar
    private func watchDog() {
        guard let dog, !dogAway, clock - lastHiss > Cat.hissCooldown, !quiet else { return }
        guard [.walking, .trick, .dancing, .petted, .idle].contains(dog.state), dog.platformID == platformID,
              abs(dog.y - y) < 20, abs(dog.x - x) < Cat.personalSpace else { return }
        let restful: [CatState] = [.sleeping, .loafing, .grooming]
        let moving = dog.state == .walking || dog.state == .trick || dog.state == .dancing
        if restful.contains(state) {
            guard moving || dice() < 0.02 else { return }
        } else if [.idle, .sitting].contains(state) {
            guard moving, dog.running || dice() < 0.4 else { return }
        } else {
            return
        }
        hiss(at: dog)
    }

    func hiss(at dog: Dog) {
        lastHiss = clock
        afterHiss = state == .sleeping ? .loafing : (state == .walking ? .sitting : (state == .grooming ? .loafing : state))
        swatAfterHiss = dice() < 0.5
        facing = dog.x > x ? 1 : -1
        state = .hissing
        timer = 1.3
        say(["Ffff! 😾", "Pşşşt! 😾", "Hhhh! 😾", "Uzak dur! 😾"].randomElement()!, for: 1.6)
        onSound?(.hiss)
        dog.catHissed(at: x)
    }

    private func swat() {
        state = .swatting
        timer = 0.8
        say("Pat! 🐾", for: 1.2)
        dog?.catSwatted(at: x)
    }

    // MARK: - Fare

    func trackMouse(_ m: CGPoint, buttons: Bool, dt: Double) {
        let prev = lastMouse ?? m
        lastMouse = m
        let step = hypot(m.x - prev.x, m.y - prev.y)
        let speed = step / CGFloat(max(dt, 0.001))
        let over = hitBox.insetBy(dx: -6, dy: -6).contains(m)
        if over && !buttons && speed > 15 && speed < 1100 {
            petAccum += step
        } else {
            petAccum = max(0, petAccum - CGFloat(dt) * 80)
        }
        if petAccum > 140 {
            petAccum = 120
            pet()
        }
    }

    func pet() {
        switch state {
        case .hissing, .swatting, .held, .airborne, .eating, .brushed: return
        case .inBed: petInBed(); return
        case .sleeping:
            lastPet = clock
            if dice() < 0.4 {
                say(["Mrr... 😾", "Uyuyordum...", "Hıh."].randomElement()!, for: 1.6)
                onSound?(.mew)
                state = .loafing; timer = .random(in: 5...10)
                return
            }
        default: break
        }
        lastPet = clock
        if state != .petted {
            petStart = clock
            jumpPlan = nil
            toDog = false
            goal = nil
            running = false
            state = .petted
            onPetted?()
            needs.cheer(0.08)
            say(["Mrrr... 💕", "Prrr prrr", "Mırr... 😌"].randomElement()!, for: 1.6)
        }
        if clock - lastPurr > 1.8 {
            lastPurr = clock
            onSound?(.purr)
        }
        if clock - petStart > Cat.petPatience {
            // yeterince sevildi: nazlı nazlı pati atar
            state = .swatting
            timer = 0.8
            afterHiss = .loafing
            lastHiss = clock
            say(["Yeter! 😾", "Tamam, bu kadar! 😼", "Hıh! Yeter 😾"].randomElement()!, for: 1.6)
            onSound?(.hiss)
            petAccum = 0
        }
    }

    /// Tıklandı
    func poke() {
        switch state {
        case .hissing, .swatting, .held, .airborne, .brushed: return
        case .eating:
            say(["Yiyorum! 😾", "Mmm… 😼"].randomElement()!, for: 1.2)
        case .inBed:
            if bedAwake {
                say(["Mrr? 😺", "Miyav.", "Rahatsız etme 😼"].randomElement()!, for: 1.4)
                onSound?(.meow)
            } else {
                say(["Mrr? ...uyuyordum 😾", "Hıh... 😴"].randomElement()!, for: 1.8)
                onSound?(.mew)
                bedAwake = true
            }
            timer = max(timer, .random(in: 6...12))
        case .sleeping:
            say(["Mrr? ...uyuyordum 😾", "Hıh... 😴", "Mrrrr 😾"].randomElement()!, for: 1.8)
            onSound?(.mew)
            state = .loafing; timer = .random(in: 6...12)
        default:
            if dice() < (needs.isGrumpy ? 0.6 : 0.3) {
                say(["Hıh 😼", "...", "Meşgulüm 😼"].randomElement()!, for: 1.4)
                if state == .walking { return }
                state = .grooming; timer = .random(in: 2...4)
            } else {
                say(["Miyav!", "Miyaav? 😺", "Mrraw?"].randomElement()!, for: 1.4)
                onSound?(.meow)
            }
        }
    }

    func grab() {
        jumpPlan = nil
        toDog = false
        sunning = false
        goal = nil
        running = false
        if state == .eating { stopEating() }
        if inBed != nil { inBed = nil; onBedChange?() }
        bedLanding = nil
        say(["Miyaav! 😾", "Bırak beni! 😾", "Mrrau!"].randomElement()!, for: 1.6)
        onSound?(.meow)
        state = .held
        platformID = nil
        rideFrame = nil
    }

    func hold(at p: CGPoint) {
        x = p.x
        y = p.y + bodyH / 2 - 8
    }

    func release(velocity v: CGVector) {
        vx = max(-1200, min(1200, v.dx))
        vy = max(-1200, min(1200, v.dy))
        if abs(vx) > 20 { facing = vx > 0 ? 1 : -1 }
        state = .airborne
    }

    func say(_ text: String, for seconds: Double = 1.8) {
        speech = text
        speechTimer = seconds
    }

    private func updateHearts(_ dt: Double) {
        for i in hearts.indices { hearts[i].age += dt }
        hearts.removeAll { $0.age > 1.4 }
        for i in tufts.indices { tufts[i].age += dt }
        tufts.removeAll { $0.age > 1.2 }
        guard state == .petted else { return }
        heartTimer -= dt
        if heartTimer <= 0 {
            heartTimer = 0.55
            hearts.append(Heart(dx: .random(in: -18...18), age: 0))
        }
    }

    // MARK: - Platform ve fizik

    func currentSegment() -> Platform? {
        guard let pid = platformID else { return nil }
        return world.segment(for: pid, at: x)
    }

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
            if !world.windowExists(pid) {
                say(["Mrrau?!", "Miyav?!"].randomElement()!, for: 1.4)
                onSound?(.mew)
                vx = facing * 60
                vy = -380
            }
            sunning = false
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

    func launch(to t: CGPoint) {
        let g = gravity
        let rise = max(30, y - t.y + 34)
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
        if let k = bedLanding, let r = rect(k), y >= r.minY + surface(k) - 2, abs(x - r.midX) < r.width / 2 {
            enterBed(k)
            return
        }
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
        platformID = p.id
        rideFrame = World.isGround(p.id) ? nil : world.window(p.id)
        sunning = !World.isGround(p.id)
        bedLanding = nil
        // kediler dört ayak üstüne düşer: biraz silkinir, sonra yerleşir
        state = .idle
        timer = goal == nil && laserActive ? 0.35 : .random(in: 0.6...1.4)
        if sunning, !isNight { state = .loafing; timer = .random(in: 2...4) }
        if pendingCare != nil { runPendingCare() }
    }
}
