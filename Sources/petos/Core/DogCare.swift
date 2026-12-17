import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Mama ve yatak
extension Dog {

    // MARK: - Mama

    /// Kap dolduruldu (ya da dolu kaba tıklandı)
    func bowlFilled() {
        lastAttention = clock
        needs.cheer(0.05)
        bowlCooldown = 0
        if goal == .bowl, state == .sitting {
            timer = 0.1          // kabın yanında bekliyordu
            return
        }
        guard goal == nil, [.idle, .walking, .sitting, .sleeping, .trick, .lying, .petted].contains(state) else { return }
        if hunger > Needs.fullAt {
            // biraz bile acıktıysa davet edilince gelip yer
            say(["Mama!", "Hav! Mama!"].randomElement()!, for: 1.2)
            onBark?(.single)
            setGoal(.bowl)
        } else {
            say(["Tokum, sonra yerim! 🍖", "Teşekkürler! Karnım tok."].randomElement()!, for: 2.2)
            onBark?(.small)
        }
    }

    func startEating() {
        goal = nil
        diary.add(\.meals)
        state = .eating
        eatTime = 0
        nextBite = 1.6
        bites = 0
        finishEatingAt = nil
        eatStart = bowlRect?()
        onEating?(true)
    }

    func stopEating() {
        guard state == .eating else { return }
        onEating?(false)
        state = .idle
    }

    /// Doyana kadar porsiyon porsiyon yer (en çok 3). Bir öğün genelde tek porsiyon, böylece dolu kap birkaç öğün yeter.
    func updateEating(_ dt: Double) {
        guard let r = bowlRect?(), let s = eatStart, abs(r.minX - s.minX) + abs(r.minY - s.minY) < 12 else {
            onEating?(false); fall(); return   // kap çekildi
        }
        x = r.midX - facing * 32
        y = r.maxY
        eatTime += dt

        if finishEatingAt == nil, eatTime >= nextBite {
            if (bowlFood?() ?? 0) > 0 {
                eatFood?()
                needs.eatPortion()
                bites += 1
            }
            let full = hunger <= Needs.fullAt
            if full || (bowlFood?() ?? 0) == 0 || bites >= 3 {
                finishEatingAt = eatTime + 1.4
            } else {
                nextBite = eatTime + 1.8
            }
        }
        guard let end = finishEatingAt, eatTime >= end else { return }

        onEating?(false)
        if hunger <= Needs.fullAt {
            needs.cheer(0.2)
            say(["Mmm! Çok güzeldi!", "Doydum!", "Teşekkürler!"].randomElement()!, for: 2)
            onBark?(.small)
        } else {
            needs.cheer(0.08)
            say(["Daha yok mu?", "Bitti mi?", "Biraz daha..."].randomElement()!, for: 2)
            onBark?(.whine)
        }
        if let p = world.platform(at: CGPoint(x: x, y: y)) {
            platformID = p.id
            rideFrame = World.isGround(p.id) ? nil : world.window(p.id)
            state = .sitting; timer = 2
        } else {
            fall()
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
        if catInBed?() == true { bedTakenByCat(); return }
        stopEating()
        if state == .tugging { endTug(dogKeeps: true) }
        // tilkisiyle yatar, diğer oyuncakları bırakır
        if let t = carriedToy, t.kind == .fox {
            cuddling = true
        } else {
            dropToy()
        }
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
        if cuddling {
            cuddling = false
            carryTime = .random(in: 6...14)   // tilkisini biraz taşır, sonra bırakır
        }
        state = .idle
        bedAuto = false
        onBedChange?(false)
    }

    func updateBed(_ dt: Double) {
        // yatakta kalır; yatak taşınırsa onunla gider
        guard let r = bedRect?() else { leaveBed(); fall(); return }
        x = r.midX + facing * 4
        y = r.minY + BedArt.surfaceY
        timer -= dt
        if quiet {
            // odaklanırken mışıl mışıl uyur
            if bedMode != .sleep && timer <= 0 { bedMode = .sleep }
            if bedMode == .sleep { timer = max(timer, 5) }
            return
        }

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
    func pokeInBed() {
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
}
