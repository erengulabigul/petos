import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

// Reçel'in bakımı: acıkınca kabına gider (boşsa söylenir), uykusu gelince minderine kıvrılır,
// arada bir Karamel'in yatağına kurulur. Lazer noktasını kovalar, taranmayı sever, balık ödülüne bayılır.

/// Reçel'in ihtiyaçları: açlık, keyif ve tüy bakımı. Uygulama kapanınca kaydedilir, açılınca geçen süre kadar ilerler.
struct CatNeeds: Equatable {
    /// ~100 dakikada tamamen acıkır
    static let hungerPerSecond = 1.0 / 6000
    static let hungryAt = 0.65
    static let portion = 0.5
    static let fullAt = 0.25
    /// ilgilenilmezse ~30 dakikada keyfi kaçar
    static let moodPerSecond = 1.0 / 1800
    static let offlineMoodFloor = 0.35
    /// Uzun tüyleri ~2 günde keçeleşir (kendini yalamak biraz düzeltir, taramak çok)
    static let messPerSecond = 1.0 / (2 * 86400)

    /// 0 tok … 1 çok aç
    var hunger = 0.3
    /// 0 huysuz … 1 çok mutlu
    var mood = 0.6
    /// 0 ipek gibi … 1 keçeleşmiş
    var mess = 0.0
    var lastMeal: Date?

    var isHungry: Bool { hunger > CatNeeds.hungryAt }
    var isGrumpy: Bool { mood < 0.3 }
    /// Çizimdeki keçe seviyesi: 0 bakımlı … 2 çok dağınık
    var messLevel: Int { mess < 0.45 ? 0 : mess < 0.75 ? 1 : 2 }

    mutating func advance(_ dt: Double) {
        guard dt > 0 else { return }
        hunger = min(1, hunger + dt * CatNeeds.hungerPerSecond)
        mood = max(0, mood - dt * CatNeeds.moodPerSecond)
        mess = min(1, mess + dt * CatNeeds.messPerSecond)
    }

    /// Kapalıyken geçen süre: acıkır, tüyleri dağılır ama keyfi çok kaçmaz
    mutating func catchUp(elapsed: Double) {
        guard elapsed > 0 else { return }
        hunger = min(1, hunger + elapsed * CatNeeds.hungerPerSecond)
        mood = max(min(mood, CatNeeds.offlineMoodFloor), mood - elapsed * CatNeeds.moodPerSecond)
        mess = min(1, mess + elapsed * CatNeeds.messPerSecond)
    }

    mutating func eat(_ amount: Double) {
        hunger = max(0, hunger - amount)
        lastMeal = Date()
    }

    mutating func cheer(_ amount: Double) { mood = min(1, max(0, mood + amount)) }
    mutating func tidy(_ amount: Double) { mess = min(1, max(0, mess - amount)) }

    func save(to d: UserDefaults, now: Date = Date()) {
        d.set(hunger, forKey: "catHunger")
        d.set(mood, forKey: "catMood")
        d.set(mess, forKey: "catMess")
        d.set(now.timeIntervalSince1970, forKey: "catSavedAt")
        d.set(lastMeal?.timeIntervalSince1970, forKey: "catLastMeal")
    }

    static func load(from d: UserDefaults, now: Date = Date()) -> CatNeeds {
        var n = CatNeeds()
        n.lastMeal = (d.object(forKey: "catLastMeal") as? Double).map { Date(timeIntervalSince1970: $0) }
        guard let h = d.object(forKey: "catHunger") as? Double, let t = d.object(forKey: "catSavedAt") as? Double else { return n }
        n.hunger = min(1, max(0, h))
        n.mood = min(1, max(0, d.object(forKey: "catMood") as? Double ?? n.mood))
        n.mess = min(1, max(0, d.object(forKey: "catMess") as? Double ?? 0))
        n.catchUp(elapsed: now.timeIntervalSince1970 - t)
        return n
    }
}

enum CatBedKind { case own, dog }

/// Reçel'in yürüyerek gittiği hedefler
enum CatGoal: Equatable { case bowl, bed(CatBedKind), laser }

extension Cat {
    /// Yerken kabın ortasından bu kadar geride durur (kafası kabın üstüne gelir)
    static let eatOffset: CGFloat = 22
    static let brushEnd = 4.6
    static let treatTime = 3.2
    /// Lazeri bu kadar kovalayınca sıkılır
    static let laserPlayTime = 30.0

    // MARK: - Hedefler

    func rect(_ k: CatBedKind) -> CGRect? { k == .own ? bedRect?() : dogBedRect?() }
    func surface(_ k: CatBedKind) -> CGFloat { k == .own ? CatBedArt.surfaceY : BedArt.surfaceY }

    /// Hedefin ayak hizasındaki noktası (CG)
    func target(_ g: CatGoal) -> CGPoint? {
        switch g {
        case .bowl:
            guard let r = bowlRect?() else { return nil }
            let side: CGFloat = x < r.midX ? -1 : 1
            return CGPoint(x: r.midX + side * Cat.eatOffset, y: r.maxY)
        case .bed(let k):
            guard let r = rect(k) else { return nil }
            return CGPoint(x: r.midX, y: r.maxY)
        case .laser:
            guard let p = laserPoint?() else { return nil }
            let dir: CGFloat = p.x >= x ? 1 : -1
            return CGPoint(x: p.x - dir * 18, y: y)
        }
    }

    /// Hedef aynı zeminde mi (pencereden inmek gerekiyorsa false)
    func reachable(_ t: CGPoint, on seg: Platform) -> Bool {
        abs(seg.y - t.y) < 36 && t.x >= seg.x0 - 10 && t.x <= seg.x1 + 10
    }

    /// Hedefe yürümeye başla. Pencerenin üstündeyse ve hedef aşağıdaysa önce atlar.
    @discardableResult
    func go(_ g: CatGoal, from seg: Platform) -> Bool {
        guard let t = target(g) else { return false }
        if g != .laser, !reachable(t, on: seg) {
            guard !World.isGround(seg.id), t.y > seg.y else { return false }
            hopDown(seg)
            return true
        }
        goal = g
        running = g == .laser
        let tx = min(max(t.x, seg.x0 + half), seg.x1 - half)
        if abs(tx - x) < 2 { arrived() } else { walk(to: tx) }
        return true
    }

    /// Hedefe vardı
    func reach(_ g: CatGoal) {
        goal = nil
        running = false
        switch g {
        case .bowl:
            if let r = bowlRect?() { facing = r.midX >= x ? 1 : -1 }
            if (bowlFood?() ?? 0) > 0 {
                startEating()
            } else {
                // kap boş: söylenir, yanında bekler; doldurulunca gelip yer
                bowlCooldown = 120
                say(["Kabım boş! 😾", "Mama! Miyaav! 😾", "Hani mamam? 😿"].randomElement()!, for: 2.2)
                onSound?(.meow)
                state = .sitting; timer = 10
            }
        case .bed(let k):
            guard let r = rect(k) else { state = .idle; timer = 1; return }
            bedLanding = k
            launch(to: CGPoint(x: r.midX, y: r.minY + surface(k)))
        case .laser:
            pounce()
        }
    }

    // MARK: - Mama

    func startEating() {
        state = .eating
        eatingTreat = false
        eatTime = 0
        nextBite = 1.4
        bites = 0
        finishEatingAt = nil
        eatStart = bowlRect?()
        onDiary?(\.catMeals)
        onEating?(true)
    }

    func stopEating() {
        guard state == .eating else { return }
        if !eatingTreat { onEating?(false) }
        state = .idle
        timer = 1
    }

    /// Yavaş yavaş, porsiyon porsiyon yer; bitince yalanır
    func updateEating(_ dt: Double) {
        if eatingTreat {
            timer -= dt
            if timer <= 0 { treatEaten() }
            return
        }
        guard let r = bowlRect?(), let s = eatStart, abs(r.minX - s.minX) + abs(r.minY - s.minY) < 12 else {
            stopEating(); return   // kap çekildi
        }
        x = r.midX - facing * Cat.eatOffset
        eatTime += dt
        if finishEatingAt == nil, eatTime >= nextBite {
            if (bowlFood?() ?? 0) > 0 {
                eatFood?()
                needs.eat(CatNeeds.portion)
                bites += 1
            }
            if needs.hunger <= CatNeeds.fullAt || (bowlFood?() ?? 0) == 0 || bites >= 2 {
                finishEatingAt = eatTime + 1.2
            } else {
                nextBite = eatTime + 1.8
            }
        }
        guard let end = finishEatingAt, eatTime >= end else { return }
        onEating?(false)
        if needs.hunger <= CatNeeds.fullAt {
            needs.cheer(0.15)
            say(["Mmm, prrr 😌", "Doydum 😺", "Fena değildi 😼"].randomElement()!, for: 2)
        } else {
            say(["Bu kadar mı? 😾", "Biraz daha koy 😿"].randomElement()!, for: 2)
            onSound?(.mew)
        }
        // yemekten sonra yalanır
        state = .grooming
        timer = .random(in: 3...5)
    }

    /// Kap dolduruldu (ya da dolu kaba tıklandı)
    func bowlFilled() {
        bowlCooldown = 0
        guard goal == nil, [.idle, .walking, .sitting, .loafing, .sleeping, .grooming].contains(state),
              let seg = currentSegment() else { return }
        if needs.hunger > CatNeeds.fullAt {
            if state == .sleeping, dice() < 0.4 { return }    // uykucu: sonra gelir
            say(["Mama! 😺", "Miyav! Mama! 😻", "Mrrau! 🐟"].randomElement()!, for: 1.6)
            onSound?(.meow)
            go(.bowl, from: seg)
        } else if state != .sleeping {
            say(["Tokum 😼", "Hıh. Sonra yerim 😼"].randomElement()!, for: 1.8)
        }
    }

    // MARK: - Minder ve Karamel'in yatağı

    func enterBed(_ k: CatBedKind) {
        guard let r = rect(k) else { fall(); return }
        bedLanding = nil
        inBed = k
        state = .inBed
        platformID = nil
        rideFrame = nil
        vx = 0; vy = 0
        x = r.midX
        y = r.minY + surface(k)
        bedAwake = false
        sleptLong = false
        switch k {
        case .own:
            timer = isNight ? .random(in: 150...400) : .random(in: 45...120)
        case .dog:
            timer = .random(in: 35...80)
            onDiary?(\.catBedSteals)
            say(["Burası daha yumuşakmış 😼", "Karamel'in yatağı artık benim 😼", "Mrr… sıcacık 😌"].randomElement()!, for: 2.2)
        }
        onBedChange?()
    }

    func leaveBed(hop: Bool) {
        guard inBed != nil else { return }
        inBed = nil
        bedLanding = nil
        onBedChange?()
        state = .airborne
        if hop { vx = facing * 90; vy = -320 } else { vx = 0; vy = 0 }
    }

    /// Yatakta: yatak taşınırsa onunla gider; uyur, arada gözünü açar, sonra atlayıp iner
    func updateBed(_ dt: Double) {
        guard let k = inBed, let r = rect(k) else { leaveBed(hop: false); return }
        x = r.midX
        y = r.minY + surface(k)
        timer -= dt
        if quiet { timer = max(timer, 5); return }
        if needs.hunger > 0.85, bowlRect?() != nil, bowlCooldown <= 0, timer > 1 { timer = 0.5 }
        guard timer <= 0 else { return }
        if !bedAwake, dice() < 0.35 {
            bedAwake = true
            timer = .random(in: 6...14)
            return
        }
        if Bool.random() { state = .yawning; leaveBed(hop: true) } else { leaveBed(hop: true) }
    }

    /// Karamel yatağına gelip "o benim yatağım" dedi
    func dogClaimsBed() {
        guard inBed == .dog else { return }
        if dice() < 0.5 {
            bedAwake = true
            timer = max(timer, 12)
            lastHiss = clock
            say(["Burası benim artık 😼", "Ffff! Kim kaparsa 😾", "Hıh! 😾"].randomElement()!, for: 2)
            onSound?(.hiss)
        } else {
            say(["Hıh, al yatağını 😒", "Peki peki… 😒", "Zaten sertmiş 😼"].randomElement()!, for: 2)
            onSound?(.mew)
            leaveBed(hop: true)
        }
    }

    /// Yataktayken sevildi: kıvrıldığı yerde mırlar
    func petInBed() {
        lastPet = clock
        if clock - petStart > Cat.petPatience + 2 || state != .inBed { petStart = clock }
        if !bedAwake {
            bedAwake = true
            timer = max(timer, 10)
            needs.cheer(0.08)
            onPetted?()
            say(["Mrrr… 💕", "Prrr 😌"].randomElement()!, for: 1.6)
        }
        if clock - lastPurr > 1.8 {
            lastPurr = clock
            onSound?(.purr)
        }
        if clock - petStart > Cat.petPatience {
            petStart = clock
            lastPet = -10
            say(["Yeter! 😾", "Uyuyacağım ben 😾"].randomElement()!, for: 1.6)
            onSound?(.hiss)
            petAccum = 0
        }
    }

    // MARK: - Lazer

    var laserActive: Bool { laserPoint?() != nil }

    /// Lazer açıldı
    func laserStarted() {
        laserSince = nil
        laserRestUntil = -100
        switch state {
        case .held, .airborne, .eating, .hissing, .swatting, .brushed:
            return
        case .sleeping, .inBed:
            if dice() < 0.4 { return }        // uykucu: duymazdan gelir
            if inBed != nil { leaveBed(hop: true) } else { state = .idle; timer = 0.5 }
        default:
            goal = nil; jumpPlan = nil; toDog = false
            state = .idle; timer = 0.4
        }
        say(["!!! 🔴", "Kırmızı nokta! 😼", "O ne?! 😺"].randomElement()!, for: 1.4)
        onSound?(.mew)
    }

    /// Lazere doğru koş (pencerenin üstündeyse ve nokta aşağıdaysa önce atla)
    func chaseLaser(_ seg: Platform) -> Bool {
        guard let p = laserPoint?(), clock > laserRestUntil else { return false }
        if !World.isGround(seg.id), p.y > seg.y + 40 { hopDown(seg); return true }
        if laserSince == nil { laserSince = clock }
        return go(.laser, from: seg)
    }

    /// Kovalarken her karede hedefi güncelle
    func followLaser() {
        guard goal == .laser else { return }
        guard let t = target(.laser), let seg = currentSegment() else {
            goal = nil; running = false
            state = .sitting; timer = 3
            say(["Nereye gitti? 😼", "Hıh. Kaçtı 😾"].randomElement()!, for: 1.6)
            return
        }
        walkTarget = min(max(t.x, seg.x0 + half), seg.x1 - half)
    }

    /// Noktanın üstüne atla
    func pounce() {
        if let s = laserSince, clock - s > Cat.laserPlayTime {
            laserSince = nil
            laserRestUntil = clock + 90
            say(["Hıh, sıkıldım 😼", "Yakalayamıyorum zaten 😒"].randomElement()!, for: 2)
            state = .loafing; timer = .random(in: 10...20)
            return
        }
        guard let p = laserPoint?() else { state = .idle; timer = 1; return }
        facing = p.x >= x ? 1 : -1
        if dice() < 0.35 { say(["Pat! 🐾", "Yakaladım! 😼", "Kaçtı?! 😾", "Hap! 😼"].randomElement()!, for: 1.1) }
        onLaserPounce?(facing)
        needs.cheer(0.03)
        vx = facing * 120
        vy = -400
        state = .airborne
        platformID = nil
        rideFrame = nil
    }

    // MARK: - Tarama

    /// Menüden: tara
    func startBrush() {
        switch state {
        case .held, .airborne:
            pendingCare = .brush
            return
        case .inBed:
            pendingCare = .brush
            leaveBed(hop: true)
            return
        case .eating:
            stopEating()
        default:
            break
        }
        guard platformID != nil else { pendingCare = .brush; fall(); return }
        pendingCare = nil
        goal = nil; running = false; jumpPlan = nil; toDog = false
        state = .brushed
        brushTime = 0
        brushDone = false
        timer = Cat.brushEnd
        say(needs.messLevel >= 1 ? ["Tüylerim keçe oldu, iyi ki taradın 😿", "Düğümlere dikkat! 😼"].randomElement()!
                                 : ["Mrr… tüylerimi tara 😌", "Prrr… 🪮", "Ancak nazikçe 😼"].randomElement()!, for: 1.8)
        onSound?(.purr)
        lastPurr = clock
    }

    func updateBrush(_ dt: Double) {
        brushTime += dt
        tuftTimer -= dt
        if tuftTimer <= 0, !brushDone {
            tuftTimer = 0.3
            tufts.append(Heart(dx: .random(in: -22...22), age: 0))
        }
        if clock - lastPurr > 1.8, !brushDone {
            lastPurr = clock
            onSound?(.purr)
        }
        if !brushDone, brushTime > Cat.brushEnd - 1.2 {
            brushDone = true
            needs.tidy(0.6)
            needs.cheer(0.12)
            onDiary?(\.catBrushes)
            if dice() < 0.25 {
                say(["Tamam, yeter 😾", "Bu kadar yeter 😼"].randomElement()!, for: 1.6)
                onSound?(.mew)
            } else {
                say(["Tüylerim ipek gibi ✨", "Prrr… çok güzeldi 😻"].randomElement()!, for: 2)
                hearts.append(Heart(dx: .random(in: -12...12), age: 0))
                hearts.append(Heart(dx: .random(in: -12...12), age: 0.3))
            }
        }
    }

    // MARK: - Balık ödülü

    func giveTreat() {
        switch state {
        case .held, .airborne:
            pendingCare = .treat
            return
        case .inBed:
            pendingCare = .treat
            leaveBed(hop: true)
            return
        case .eating:
            if eatingTreat { timer += Cat.treatTime * 0.6; return }   // bir tane daha
            stopEating()
        case .sleeping:
            say("Mrr? 🐟", for: 1.2)
        default:
            break
        }
        guard platformID != nil else { pendingCare = .treat; fall(); return }
        pendingCare = nil
        goal = nil; running = false; jumpPlan = nil; toDog = false
        state = .eating
        eatingTreat = true
        timer = Cat.treatTime
        onSound?(.meow)
        if speech == nil { say(["Balık! 😻", "Mrrau! 🐟"].randomElement()!, for: 1.2) }
    }

    /// Ödülün ne kadarı kaldı (çizim için: 1 … 0)
    var treatLeft: Double { state == .eating && eatingTreat ? max(0, min(1, timer / Cat.treatTime)) : 0 }

    private func treatEaten() {
        needs.eat(0.12)
        needs.cheer(0.15)
        onDiary?(\.catTreats)
        say(["Mmm, balık! 😻", "Prrr… bir tane daha? 😺", "En sevdiğim! 😻"].randomElement()!, for: 2)
        onSound?(.purr)
        for i in 0..<3 { hearts.append(Heart(dx: CGFloat(i - 1) * 12, age: Double(i) * -0.2)) }
        state = .grooming
        timer = .random(in: 2.5...4)
    }

    /// İnince yapılacak bakım
    func runPendingCare() {
        guard let c = pendingCare else { return }
        pendingCare = nil
        switch c {
        case .brush: startBrush()
        case .treat: giveTreat()
        }
    }
}
