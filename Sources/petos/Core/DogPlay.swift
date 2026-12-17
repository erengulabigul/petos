import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Kazmanın amacı
enum DigPurpose { case bury, unbury }

/// Oyuncaklar: getirme, kemirme ve gömme, tilkiye sarılma, çekiştirme, ödül ve öğrenme
extension Dog {

    // MARK: - Atılan oyuncak

    /// Bir oyuncak (ya da ödül) atıldı
    func toyThrown(_ t: Toy) {
        lastAttention = clock
        if t.kind == .treat { treatThrown(t); return }
        switch state {
        case .inBed:
            if bedMode != .sleep { say("Hav! \(t.kind.name)!", for: 1.2); onBark?(.small) }
            return
        case .held, .eating, .tugging, .snacking, .digging:
            return
        case .sleeping:
            if Bool.random() { return }   // bazen duymaz
        case .chewing:
            if Bool.random() { return }   // kemiğini bırakmak istemeyebilir
        default:
            break
        }
        if case let .fetch(k) = goal, k == t.kind { return }
        if goal == .bringBall, t.kind == .ball { return }
        if clock < stayUntil {
            say(["Gidebilir miyim?", "Bekliyorum ama..."].randomElement()!, for: 1.6)
            onBark?(.whine)
            return
        }
        if let c = carriedToy, c !== t { dropToy() }
        needs.cheer(0.05)
        say(["\(t.kind.name)!", "Hav hav!", "Benim!"].randomElement()!, for: 1.2)
        onBark?(.double)
        cuddling = false
        setGoal(.fetch(t.kind))
    }

    /// Ödül her zaman uyandırır, yataktan bile kaldırır
    private func treatThrown(_ t: Toy) {
        switch state {
        case .held, .eating, .snacking, .tugging: return
        case .inBed:
            leaveBed()
            vx = facing * 140; vy = -480
            state = .airborne
        default:
            break
        }
        if let c = carriedToy, c.kind != .fox || !cuddling { dropToy() }
        cuddling = false
        stayUntil = -1
        say(["Ödül!", "Hav! Ödül!", "Mmm, koku!"].randomElement()!, for: 1.2)
        onBark?(.double)
        setGoal(.fetch(.treat))
    }

    /// Ödül verilmeden hemen önce: son yapılan numaraya sayılır
    func treatGiven() {
        if let (trick, at) = lastTrick, clock - at <= Learning.window || state == .trick {
            rewardFor = trick
        } else {
            rewardFor = nil
        }
    }

    /// Menüden kaldırıldı
    func toyRemoved(_ t: Toy) {
        if case let .fetch(k) = goal, k == t.kind { endGoal() }
        if goal == .bringBall, t.kind == .ball { endGoal() }
        if goal == .digUp, t.kind == .bone { endGoal() }
        if [.chewing, .lying, .tugging, .digging].contains(state) { cuddling = false; state = .idle; timer = 0.5 }
        if state == .inBed { cuddling = false }
    }

    // MARK: - Alma, taşıma, bırakma

    func pickUp(_ t: Toy) {
        guard t.available else { endGoal(); return }
        goal = nil
        switch t.kind {
        case .ball:
            diary.add(\.plays)
            t.carried = true
            say(["Buldum!", "Hap!"].randomElement()!, for: 1)
            startBringing()
            state = .idle; timer = 0.25
        case .treat:
            t.remove()
            state = .snacking; timer = 1.5
        case .bone:
            diary.add(\.plays)
            t.carried = true
            say(["Kemik!", "Benim kemiğim!"].randomElement()!, for: 1.2)
            startChewing()
        case .rope, .fox:
            diary.add(\.plays)
            t.carried = true
            carryTime = .random(in: 25...50)
            say(t.kind == .fox ? ["Tilkim!", "Tilki arkadaşım!"].randomElement()! : "Halatım!", for: 1.4)
            state = .idle; timer = 0.5
        }
    }

    private func startBringing() {
        goal = .bringBall
        goalRuns = true
        goalTime = 0
    }

    /// Havadaki topu ağzıyla yakala
    func catchFlyingToy() {
        guard case .fetch(.ball) = goal, let b = ball, b.available, !b.resting else { return }
        guard [.walking, .idle, .airborne, .sitting].contains(state) else { return }
        let m = mouth
        if hypot(b.x - m.x, b.y - m.y) < 24 {
            b.carried = true
            say("Yakaladım!", for: 1.2)
            startBringing()
            if state != .airborne { state = .idle; timer = 0.3 }
        }
    }

    /// Ağzındaki oyuncağı bırak
    func dropToy() {
        guard let t = carriedToy else { return }
        cuddling = false
        let p = state == .lying || state == .inBed ? cuddleCG : mouth
        t.drop(at: p, vx: facing * 40)
        t.facing = facing
    }

    /// Ağzında oyuncak varken ne yapacağına karar verir. Bir şey yaptıysa true.
    func decideWithToy() -> Bool {
        guard let t = carriedToy else { return false }
        if t.kind == .ball {
            if goal == nil { dropToy() }
            return false
        }
        if t.kind == .bone { startChewing(); return true }
        if carryTime <= 0 {
            dropToy()
            say(["Al bakalım!", "Sıkıldım bundan..."].randomElement()!, for: 1.4)
            state = .sitting; timer = 2
            return true
        }
        let r = Double.random(in: 0..<1)
        switch t.kind {
        case .fox:
            if (isNight || (isEvening && r < 0.5)), bedRect?() != nil {
                say("Tilkimle yatalım...", for: 1.8)
                setGoal(.bed)
                return true
            }
            if r < 0.3 {
                lieDown(cuddle: true, for: .random(in: 15...35))
                say(["Tilkim...", "Sarılalım!"].randomElement()!, for: 1.6)
                return true
            }
        case .rope:
            if r < 0.2 {
                shakeToy()
                return true
            }
            if r < 0.35, clock - lastAttention > 45 {
                setGoal(.visit("Çekiştirelim mi?"))
                return true
            }
        default:
            break
        }
        return false
    }

    /// Yere yat (komut ya da oyuncağına sarılma)
    func lieDown(cuddle: Bool, for seconds: Double) {
        plan = nil; running = false
        cuddling = cuddle && carriedToy?.kind == .fox
        state = .lying
        timer = seconds
    }

    /// Oyuncağı ağzında hırlayarak sallar
    func shakeToy() {
        plan = nil; running = false
        tugSolo = true
        tugTime = 0
        state = .tugging
        say("Grrr!", for: 1)
        onBark?(.growl)
    }

    // MARK: - Kemik: kemirme, gömme, çıkarma

    func startChewing() {
        plan = nil; running = false
        state = .chewing
        chewLeft = .random(in: 15...30)
        timer = 0
    }

    func startDigging(_ purpose: DigPurpose) {
        plan = nil; running = false
        digPurpose = purpose
        needs.soil(0.12)          // kazarken toz toprak olur
        state = .digging
        timer = 2.2
        say(purpose == .bury ? "Saklayayım..." : "Burada bir yerde...", for: 1.6)
    }

    private func finishDigging() {
        switch digPurpose {
        case .bury:
            guard let bone = carriedToy, bone.kind == .bone, let pid = platformID else { state = .idle; return }
            bone.bury(at: x + facing * 34, floor: y, platform: pid)
            digUpAt = clock + .random(in: 600...1500)
            say(["Sakladım!", "Kimse bulamaz!"].randomElement()!, for: 1.8)
            state = .sitting; timer = 2.5
        case .unbury:
            guard let bone = toy(.bone), bone.buried else { state = .idle; return }
            bone.unbury()
            digUpAt = .infinity
            say("Buldum!", for: 1.2)
            onBark?(.small)
            pickUp(bone)
        }
    }

    // MARK: - Yatma, kemirme, kazma, ödül yeme

    func updatePlay(_ dt: Double) {
        timer -= dt
        switch state {
        case .lying:
            guard timer <= 0 else { return }
            cuddling = false
            if carriedToy != nil { carryTime = min(carryTime, 12) }
            state = .idle; timer = 0.5
        case .chewing:
            chewLeft -= dt
            if timer <= 0 {
                timer = .random(in: 5...9)
                if Bool.random() { say(["Nam nam...", "Hımm, kemik...", "Grrr..."].randomElement()!, for: 1.2) }
            }
            guard chewLeft <= 0 else { return }
            if let pid = platformID, World.isGround(pid), Double.random(in: 0..<1) < 0.65 {
                startDigging(.bury)
            } else {
                dropToy()
                state = .sitting; timer = 2
            }
        case .digging:
            if timer <= 0 { finishDigging() }
        case .snacking:
            if timer <= 0 { finishSnack() }
        default:
            break
        }
    }

    private func finishSnack() {
        diary.add(\.treats)
        needs.hunger = max(0, hunger - 0.08)
        needs.cheer(0.15)
        lastAttention = clock
        if let t = rewardFor {
            rewardFor = nil
            if learning.reward(t) {
                diary.add(\.learned)
                onLearned?()
                say("Anladım: \(t.title)!", for: 2.4)
            } else {
                say("Aferin bana!", for: 1.8)
            }
        } else if let c = lastCommand, clock - c.1 < 15 {
            say("Aferin bana!", for: 1.8)
        } else {
            say(["Mmm, ödül!", "Çok lezzetli!", "Bir tane daha?"].randomElement()!, for: 1.8)
        }
        onBark?(.small)
        state = .sitting; timer = 2.5
    }

    // MARK: - Çekiştirme

    /// Kullanıcı ağzındaki oyuncağı tuttu. Çekiştirme başladıysa true.
    func startTug(cursor c: CGPoint) -> Bool {
        guard let t = carriedToy, t.kind.tuggable, !cuddling, platformID != nil,
              [.idle, .walking, .sitting, .petted, .lying, .tugging].contains(state) else { return false }
        goal = nil; plan = nil; running = false
        if state != .tugging { diary.add(\.plays) }
        state = .tugging
        tugSolo = false
        tugUserWon = false
        tugCursor = c
        tugTime = 0
        tugDogWinsAt = .random(in: 4...9)
        growlTimer = 0.8
        lastAttention = clock
        say(["Grrr!", "Bırakmam!", "Çek bakalım!"].randomElement()!, for: 1.2)
        onBark?(.growl)
        return true
    }

    func tugMove(to c: CGPoint) { tugCursor = c }

    /// Çekiştirmede oyuncağın uzayabileceği mesafe
    static let tugReach: CGFloat = 72

    func updateTug(_ dt: Double) {
        tugTime += dt
        if tugSolo {
            if tugTime > 1.4 { state = .idle; timer = 0.5 }
            return
        }
        facing = tugCursor.x >= x ? 1 : -1
        let m = mouth
        let dist = hypot(tugCursor.x - m.x, tugCursor.y - m.y)
        if dist > Dog.tugReach {
            let pull = dist - Dog.tugReach
            // çok sert çekilince bazen bırakır
            if pull > 70, Double.random(in: 0..<1) < dt * 1.6 { userWinsTug(); return }
            // çekildiği yöne patileri kayarak sürüklenir
            let step = min(pull, 150 * CGFloat(min(dt, 0.05)))
            if let seg = currentSegment() {
                x = min(max(x + facing * step, seg.x0 + half / 2), seg.x1 - half / 2)
            }
        }
        growlTimer -= dt
        if growlTimer <= 0 {
            growlTimer = .random(in: 1.6...2.6)
            onBark?(.growl)
            say(["Grrr!", "Grrrr...", "Hrrr!"].randomElement()!, for: 0.9)
        }
        // sıkıca tutup çekmezsen bir süre sonra o kazanır
        if tugTime > tugDogWinsAt, dist < Dog.tugReach + 30 {
            endTug(dogKeeps: true)
            say(["Benim!", "Kazandım!"].randomElement()!, for: 1.6)
            onBark?(.double)
            if let seg = currentSegment() {
                walk(to: min(max(x - facing * 160, seg.x0 + half), seg.x1 - half), run: true)
            }
        }
    }

    private func userWinsTug() {
        guard let t = carriedToy else { return }
        cuddling = false
        t.carried = false
        t.exists = true
        t.held = true
        t.x = tugCursor.x
        t.y = tugCursor.y
        tugUserWon = true
        needs.cheer(0.15)
        say(["Sen kazandın!", "Peki, al bakalım!"].randomElement()!, for: 1.6)
        onBark?(.small)
        state = .sitting; timer = 2
    }

    /// Kullanıcı bıraktı (ya da Karamel kazandı)
    func endTug(dogKeeps: Bool) {
        guard state == .tugging else { return }
        state = .idle
        timer = 0.6
        carryTime = max(carryTime, 15)
    }

    // MARK: - Oyuncağın ekrandaki yeri

    /// Sarıldığı oyuncağın yeri (CG)
    var cuddleCG: CGPoint {
        let m = Sprites.cuddlePoint(frame), s = Sprites.imageSize
        let c = center
        return CGPoint(x: c.x + facing * (m.x - s.width / 2), y: c.y + (m.y - s.height / 2))
    }

    /// Ağızdaki / sarıldığı oyuncağın dikdörtgeni (CG). Ağızdan tutma yeri her oyuncak için farklı.
    func carriedToyRect() -> CGRect? {
        guard let t = carriedToy, t.kind != .ball else { return nil }
        let size = t.size
        let anchor = cuddling ? cuddleCG : mouth
        let grip = cuddling ? CGPoint(x: 2, y: -size.height / 2 + 4) : ToyArt.grip(t.kind)
        let cx = anchor.x + facing * grip.x
        var cy = anchor.y + grip.y
        if platformID != nil || state == .inBed { cy = min(cy, y - size.height / 2) }   // zeminin altına girmesin
        return CGRect(x: cx - size.width / 2, y: cy - size.height / 2, width: size.width, height: size.height)
    }
}
