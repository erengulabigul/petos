import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Fare, komutlar, okşama, tıklama, numaralar ve Mac olayları
extension Dog {

    // MARK: - Komutlar

    /// Menüden verilen komut
    func command(_ c: Command) {
        lastAttention = clock
        diary.add(\.commands)
        lastCommand = (c, clock)
        switch state {
        case .held, .airborne, .climbing, .eating, .snacking:
            say("Hav?", for: 1)
            return
        case .inBed:
            commandInBed(c)
            return
        case .hiding:
            comeOut(found: false, text: "Tamam, çıktım!")
            return
        case .tugging:
            endTug(dogKeeps: true)
        default:
            break
        }
        goal = nil; plan = nil; running = false; leapTarget = nil
        if c != .lie { cuddling = false }
        switch c {
        case .sit:
            state = .sitting; timer = 8
            say(["Oturdum!", "Tamam!", "Hav! Oturdum."].randomElement()!, for: 1.6)
        case .lie:
            lieDown(cuddle: carriedToy?.kind == .fox, for: 12)
            say(["Yattım!", "Tamam, yatıyorum."].randomElement()!, for: 1.6)
        case .come:
            stayUntil = -1
            say(["Geliyorum!", "Hav! Geliyorum!"].randomElement()!, for: 1.4)
            state = .idle
            setGoal(.come)
        case .stay:
            stayUntil = clock + 45
            state = .sitting; timer = 4
            say(["Bekliyorum!", "Buradayım, beklerim."].randomElement()!, for: 1.8)
        }
        onBark?(.small)
    }

    private func commandInBed(_ c: Command) {
        switch c {
        case .sit:
            bedMode = .sit; timer = 6
            say("Oturdum!", for: 1.4)
        case .lie:
            bedMode = .lie; timer = 10
            say("Yattım!", for: 1.4)
        case .stay:
            timer = max(timer, 30)
            say("Zaten yatağımdayım", for: 1.6)
        case .come:
            leaveBed()
            vx = facing * 140; vy = -480
            state = .airborne
            stayUntil = -1
            say("Geliyorum!", for: 1.4)
            setGoal(.come)
        }
        onBark?(.small)
    }

    // MARK: - İmleç

    /// İmleç köpeğe yakın mı (okşama ve sallama algısı için akıcı döngü gerekir)
    func cursorNear(_ m: CGPoint) -> Bool {
        let c = center
        return hypot(m.x - c.x, m.y - c.y) < 340
    }

    /// Her karede fare konumu (CG). buttons: bir tuş basılı mı
    func trackMouse(_ m: CGPoint, buttons: Bool, dt: Double) {
        let prev = samples.last?.p ?? m
        let step = hypot(m.x - prev.x, m.y - prev.y)
        samples.append((m, clock))
        samples.removeAll { clock - $0.t > 0.7 }
        shakeCooldown -= dt

        // imleci köpeğin yanında hızlı hızlı sallamak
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
        guard !quiet, goal == nil || goal == .chase else { return }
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

    private func pet() {
        lastPet = clock
        lastAttention = clock
        needs.cheer(0.01)
        switch state {
        case .inBed:
            if bedMode != .happy {
                diary.add(\.pets)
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
            if state != .petted { diary.add(\.pets) }
            state = .petted
            say(["Ohh, çok güzel!", "Mmm...", "Kaşı kaşı!", "Daha daha!"].randomElement()!, for: 1.6)
        default:
            break
        }
    }

    func updateHearts(_ dt: Double) {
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
        case .highFive:
            trickDuration = 3.4; highFived = false
            say(["Çak bir beşlik! ✋", "Beşlik? ✋"].randomElement()!, for: 1.8)
        case .playDead: trickDuration = 4.4
        case .beg: trickDuration = 2.8; say(["Lütfen? 🥺", "Bir ödül? 🥺"].randomElement()!, for: 1.8)
        case .bow: trickDuration = 2.0; say(["Selam! 🙇", "Buyrun efendim 🙇"].randomElement()!, for: 1.6)
        case .treasure:
            trickDuration = Dog.digEnd + 1.6
            say(["Bir koku var… 👃", "Burada bir şey var! 👃"].randomElement()!, for: 1.6)
        }
        plan = nil
        running = false
        state = .trick
        lastTrick = (t, clock)
        diary.add(\.tricks)
    }

    func updateTrick(_ dt: Double) {
        let before = trickTime
        trickTime += dt
        if trick == .tailChase {
            // kendi etrafında dön
            facing = Int(trickTime / 0.3) % 2 == 0 ? 1 : -1
            let step = 90 * CGFloat(min(dt, 0.05))
            x += facing * step
            advanceWalk(step, run: true)
        }
        if trick == .roll && before < 0.6 && trickTime >= 0.6 { say("Karnımı kaşı!", for: 1.8) }
        if trick == .playDead && before < Dog.deadFall && trickTime >= Dog.deadFall {
            say(["Ahh… vuruldum! 😵", "Bam! 😵"].randomElement()!, for: 1.8)
        }
        if trick == .treasure {
            if before < Dog.sniffTime && trickTime >= Dog.sniffTime { onBark?(.small) }
            if before < Dog.digEnd && trickTime >= Dog.digEnd { revealTreasure() }
        }
        guard trickTime >= trickDuration else { return }
        switch trick {
        case .highFive where !highFived:
            say(["Çakmadın mı? 🥺", "Patim havada kaldı 🥺"].randomElement()!, for: 1.8)
            state = .sitting; timer = 1.5
        case .playDead:
            say(["Ta-daa! 🎉", "Dirildim! 🎉"].randomElement()!, for: 1.6)
            onBark?(.small)
            state = .idle; timer = 0.8
        case .treasure:
            state = .sitting; timer = 1.5
        case .tailChase:
            say(["Yakalayamadım!", "Başım döndü..."].randomElement()!, for: 1.6)
            state = .sitting; timer = 1.5
        case .roll:
            state = .sitting; timer = 1.2
        case .stretch where morningOut:
            morningOut = false
            startTrick(.yawn)
        case .stretch where pendingVisit != nil:
            startTrick(.yawn)
        case .yawn where pendingVisit != nil:
            let msg = pendingVisit!
            pendingVisit = nil
            state = .idle
            setGoal(.visit(msg))
        default:
            state = .idle; timer = 0.4
        }
    }

    // MARK: - Mac olayları

    /// Bir bildirim geldi
    func notified() {
        guard !quiet else { return }   // odaklanırken / görüşmedeyken havlamaz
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

    /// Uzun süredir bilgisayar başındasın. nth: kaçıncı hatırlatma (ilki nazik, sonrakiler ısrarcı)
    func remindBreak(nth: Int = 0) {
        let msg = nth == 0
            ? ["Uzun süredir çalışıyoruz. Mola verelim mi?", "Hadi biraz gerinelim, mola!", "Gözlerini dinlendir, biraz mola?"].randomElement()!
            : ["Hâlâ çalışıyorsun... Bir mola?", "Molaa! Lütfen? 🥺", "Biraz su iç, gerin!"].randomElement()!
        switch state {
        case .inBed:
            bedMode = .sit; timer = 4
            say(msg, for: 4); onBark?(.whine)
        case .held, .eating, .snacking, .dancing, .tugging, .airborne, .climbing, .grooming:
            say(msg, for: 3)
        case .hiding:
            comeOut(found: false, text: msg)
        default:
            if goal != nil && goal != .chase { say(msg, for: 3); return }
            // önce kendisi gerinir ve esner, sonra yanına gelip mola ister
            if platformID != nil {
                goal = nil
                cuddling = false
                pendingVisit = msg
                say("Uff, çok oturduk...", for: 1.6)
                startTrick(.stretch)
            } else {
                setGoal(.visit(msg))
            }
        }
    }

    // MARK: - Tıklama ve sürükleme

    /// Köpeğe tıklanınca: bazen havlar ve zıplar, bazen adını söyler, bazen kuyruk sallar.
    func poke() {
        lastAttention = clock
        if state == .hiding { comeOut(found: true); return }
        if focusing {
            say(["Şşş... odaklanıyoruz 🤫", "Şşş! 🤫"].randomElement()!, for: 1.8)
            return
        }
        if meeting {
            say(["Şşş... görüşmedesin 🤫", "Sessizce bekliyorum 🤫"].randomElement()!, for: 1.8)
            return
        }
        if state == .trick, trick == .highFive { highFiveHit(); return }
        needs.cheer(0.03)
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
        if state == .hiding { hideSpot = nil; diary.add(\.found) }   // kuyruğundan yakalandı
        pendingGroom = nil
        leaveBed()
        stopEating()
        if state == .tugging { endTug(dogKeeps: true) }
        dropToy()
        pendingDance = false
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
