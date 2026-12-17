import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Karar verme, hedefler ve yol bulma
extension Dog {

    // MARK: - Karar verme

    func decide() {
        if goal != nil { pursue(); return }
        guard let seg = currentSegment() else { fall(); return }

        // odak modu / görüşme: uyur ya da kenarda sessizce yatar
        if quiet { quietRest(); return }

        // "Bekle" komutu: yerinden ayrılmaz
        if clock < stayUntil {
            state = Bool.random() ? .sitting : .idle
            timer = .random(in: 2...4)
            return
        }

        // ağzında oyuncak varsa onunla ne yapacağına karar ver
        if carriedToy != nil, decideWithToy() { return }

        // ihtiyaçlar
        if needs.isHungry, bowlCooldown <= 0, bowlRect?() != nil {
            say(["Acıktım!", "Mama vakti!", "Karnım guruldadı..."].randomElement()!)
            onBark?(.whine)
            setGoal(.bowl)
            return
        }
        if isNight, bedRect?() != nil, catInBed?() != true || clock > catBedUntil, Double.random(in: 0..<1) < 0.9 {
            // yatmadan önce tilkisini almaya gider
            if let fox = toy(.fox), fox.available, carriedToy == nil, Double.random(in: 0..<1) < 0.8 {
                say(["Tilkim nerede?", "Tilkimi alayım..."].randomElement()!)
                setGoal(.fetch(.fox))
                return
            }
            say(["Uykum geldi...", "Yatma vakti", "Hıııh... uykum var"].randomElement()!)
            setGoal(.bed)
            return
        }
        // müzik çalıyorsa ara sıra dans eder
        if musicOn, clock - lastDanceEnd > 150, carriedToy == nil || !cuddling, Double.random(in: 0..<1) < 0.4 {
            startDance()
            return
        }
        // gömdüğü kemiği hatırladı
        if clock > digUpAt, let bone = toy(.bone), bone.buried, Double.random(in: 0..<1) < 0.5 {
            say(["Kemiğim!", "Bir şey gömmüştüm..."].randomElement()!)
            setGoal(.digUp)
            return
        }
        let bored = clock - lastAttention > 600 && mood < 0.35
        if bored, Double.random(in: 0..<1) < 0.3 {
            setGoal(.visit(["Benimle oyna!", "Sıkıldım...", "Top atar mısın?", "Hey! Buradayım!"].randomElement()!))
            return
        }
        // keyfi yerindeyse arada bir saklambaç oynamak ister
        if !isNight, !isEvening, mood > 0.45, carriedToy == nil, clock - lastHide > Dog.hideCooldown,
           Double.random(in: 0..<1) < 0.01, startHide() {
            return
        }
        // çok kirlendiyse arada bir söyler
        if needs.dirtLevel >= 2, Double.random(in: 0..<1) < 0.03 {
            startTrick(.scratch)
            say(["Biraz kaşınıyorum… banyo? 🛁", "Tüylerim toz içinde!"].randomElement()!, for: 2.4)
            return
        }

        // gerçek hava: yağmurda oturup izler, karda zıplar, sıcakta yatar, fırtınada yatağına kaçar
        if weather != nil, Double.random(in: 0..<1) < 0.025, weatherMood() { return }
        // arada bir yeri koklayıp hazine arar
        if !isNight, carriedToy == nil, clock - lastTreasure > Dog.treasureCooldown, Double.random(in: 0..<1) < 0.012,
           startTreasureDig() {
            return
        }

        // arada bir Reçel'i koklamaya gider (Reçel dinleniyorsa pek hoşlanmaz)
        if !isNight, carriedToy == nil, let c = catSpot?(), Double.random(in: 0..<1) < 0.04, visitCat(c, seg: seg) {
            return
        }

        // numaralar (ödülle öğrendiklerini daha sık yapar)
        let r0 = Double.random(in: 0..<1)
        let learned = Trick.allCases.reduce(0) { $0 + learning.level($1) }
        if carriedToy == nil, r0 < 0.07 + mood * 0.08 + Double(learned) * 0.01 {
            var tricks: [(Trick, Double)] = [(.scratch, 3), (.stretch, 2), (.yawn, isEvening || isNight ? 3 : 1.5),
                                             (.tailChase, bored ? 3 : 1 + mood * 2), (.roll, 0.5 + mood * 2)]
            // iyi öğrendiği gösteri numaralarını kendiliğinden de yapar
            for t in [Trick.highFive, .playDead, .beg, .bow] where learning.level(t) >= 2 { tricks.append((t, 0.5)) }
            startTrick(weighted(tricks.map { ($0.0, $0.1 * learning.weight($0.0)) }))
            return
        }

        // pencerenin üstündeyken bazen kenarından sarkar
        if let pid = platformID, !World.isGround(pid), Double.random(in: 0..<1) < 0.08, tryHang(window: pid, seg: seg) {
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

    func weighted<T>(_ items: [(T, Double)]) -> T {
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

    /// Pencerenin gerçek kenarına (başka pencere örtmüyorsa) yürüyüp oradan sarkmayı planla
    private func tryHang(window id: Int, seg: Platform) -> Bool {
        guard let f = world.window(id), f.height > bodyW * 1.5 else { return false }
        let b = world.bounds
        var sides: [CGFloat] = []
        if abs(seg.x0 - f.minX) < 2, f.minX > b.minX + bodyH { sides.append(-1) }
        if abs(seg.x1 - f.maxX) < 2, f.maxX < b.maxX - bodyH { sides.append(1) }
        guard let side = sides.min(by: { abs(edgeX(f, $0) - x) < abs(edgeX(f, $1) - x) }) else { return false }
        plan = .hang(window: id, side: side)
        let lx = side < 0 ? seg.x0 + half : seg.x1 - half
        if abs(lx - x) < 2 { arrived() } else { walk(to: lx, run: false) }
        return true
    }

    private func edgeX(_ f: CGRect, _ side: CGFloat) -> CGFloat { side < 0 ? f.minX : f.maxX }

    func walk(to target: CGFloat, run: Bool? = nil) {
        walkTarget = target
        // uzak hedeflere bazen koşarak gider
        running = run ?? (abs(target - x) > 280 && Double.random(in: 0..<1) < 0.3 + 0.4 * mood)
        if state != .walking { walkPhase = 0 }
        state = .walking
    }

    struct Option {
        let plan: Plan
        let launchX: CGFloat
        let landing: CGPoint
        /// Bir ekranın zemininden yan ekranın zeminine geçiş
        var crossesScreen = false
    }

    /// Bir ekrandan yan ekrana geçtikten sonra bu kadar saniye kendi isteğiyle geri geçmez
    static let screenHopCooldown: Double = 120

    /// Bulunduğu yerden yapılabilecek zıplama ve tırmanmalar
    func adventureOptions(from seg: Platform) -> [Option] {
        var options: [Option] = []
        func inSeg(_ v: CGFloat) -> Bool { v >= seg.x0 + 4 && v <= seg.x1 - 4 }
        func originX(_ id: Int) -> CGFloat { World.isGround(id) ? 0 : (world.window(id)?.minX ?? 0) }

        // Zıplama seçenekleri
        for p in world.platforms where !(p.id == seg.id && p.x0 == seg.x0) && p.x1 - p.x0 >= 50 {
            let up = y - p.y   // pozitif = hedef daha yukarıda
            // Yan yana iki ekranın zeminleri: sınırdan atlayıp öbür ekranın rahatça içine kon.
            // (Sınırın hemen ötesine konarsa geri dönerken sınırın dibinde sağa sola zıplayıp durur.)
            if World.isGround(seg.id), World.isGround(p.id), up <= maxJumpUp {
                let rightSide = abs(p.x0 - seg.x1) < 2, leftSide = abs(p.x1 - seg.x0) < 2
                guard rightSide || leftSide else { continue }
                let into = CGFloat.random(in: 110...230)
                let lx = rightSide ? seg.x1 - 20 : seg.x0 + 20
                let tx = rightSide ? min(p.x0 + into, p.x1 - half) : max(p.x1 - into, p.x0 + half)
                if inSeg(lx), (rightSide ? tx > p.x0 + half : tx < p.x1 - half) {
                    options.append(Option(plan: .jump(platform: p.id, offset: tx), launchX: lx,
                                          landing: CGPoint(x: tx, y: p.y), crossesScreen: true))
                }
                continue
            }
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
        var opts = adventureOptions(from: seg)
        // Ekran değiştirmek ara sıra olsun: az önce geçtiyse hiç, başka seçenek varsa daha seyrek
        let cross = opts.filter { $0.crossesScreen }
        if !cross.isEmpty {
            let others = opts.count - cross.count
            if clock - screenHopAt < Dog.screenHopCooldown || Double.random(in: 0..<1) < (others > 0 ? 0.7 : 0.6) {
                opts.removeAll { $0.crossesScreen }
            }
        }
        guard let pick = opts.randomElement() else { return false }
        take(pick)
        return true
    }

    private func take(_ o: Option, run: Bool? = nil) {
        if o.crossesScreen { screenHopAt = clock }   // hedef peşinde geçtiyse de hemen geri dönmesin
        plan = o.plan
        if abs(o.launchX - x) < 2 { arrived() } else { walk(to: o.launchX, run: run) }
    }

    func arrived() {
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
        case let .hang(id, side):
            guard let f = world.window(id) else { state = .idle; timer = 0.5; return }
            climbWin = id
            climbSide = side
            facing = -side
            x = side < 0 ? f.minX : f.maxX
            y = f.minY + bodyW * 0.8
            state = .climbing
            platformID = nil
            rideFrame = nil
            hangUntil = clock + .random(in: 3...6)
            say(["Sarkıyorum!", "Buradan manzara güzel!", "Bak, düşmüyorum!"].randomElement()!, for: 2)
        }
    }

    // MARK: - Hedefe gitme

    func setGoal(_ g: Goal) {
        goal = g
        goalRuns = g.chooseRuns() || (g == .bowl && hunger > 0.7)   // çok acıkınca mamaya koşar
        goalTime = 0
        replan = 0
        leapTarget = nil
        if case .bowl = g, let r = bowlRect?() { goalSide = x < r.midX ? -1 : 1 }
        switch state {
        case .idle, .sitting, .sleeping, .petted, .trick, .walking, .lying, .dancing:
            cuddling = false
            plan = nil
            state = .idle
            pursue()
        default:
            break   // havada / tırmanırken: inince devam eder
        }
    }

    /// Hedefin ayak hizasındaki noktası (CG)
    func goalPoint(_ g: Goal) -> CGPoint? {
        switch g {
        case let .fetch(k):
            guard let b = toy(k), b.exists, !b.carried, !b.buried else { return nil }
            return CGPoint(x: b.x, y: b.floorY)
        case .digUp:
            guard let b = toy(.bone), b.buried else { return nil }
            return CGPoint(x: b.x, y: b.floorY)
        case .laser:
            let c = laserPoint
            let p = world.platformBelow(c)
            return CGPoint(x: c.x, y: p?.y ?? world.area(at: c.x).groundY)
        case .bringBall, .chase, .visit, .come, .greet:
            let c = cursor()
            let p = world.platformBelow(c)
            return CGPoint(x: c.x, y: p?.y ?? world.area(at: c.x).groundY)
        case .bowl:
            guard let r = bowlRect?() else { return nil }
            return CGPoint(x: r.midX + goalSide * 32, y: r.maxY)
        case .bed:
            guard let r = bedRect?() else { return nil }
            return CGPoint(x: r.midX, y: r.minY + BedArt.surfaceY)
        case .hide:
            return hideApproach
        }
    }

    /// Hedefe bir adım daha yaklaş
    func pursue() {
        guard let g = goal else { decide(); return }
        guard let t = goalPoint(g) else { endGoal(); return }
        guard let seg = currentSegment() else { fall(); return }
        let run = goalRuns
        let tp = world.platform(at: t)
        let ballFlying: Bool = {
            if case let .fetch(k) = g { return !(toy(k)?.resting ?? false) }
            return false
        }()
        let lo = seg.x0 + 10, hi = seg.x1 - 10

        // 1) aynı yüzeydeyiz (ya da top hâlâ havada): oraya yürü
        if ballFlying || (tp.map { $0.id == seg.id && abs($0.x0 - seg.x0) < 1 } ?? false) {
            let dir: CGFloat = t.x >= x ? 1 : -1
            let stand: CGFloat
            switch g {
            case .fetch: stand = t.x - dir * 31
            case .digUp: stand = t.x - dir * 34
            case .bowl, .hide: stand = t.x
            case .laser: stand = t.x - dir * 24
            default: stand = t.x - dir * 50
            }
            let sx = min(max(stand, lo), hi)
            if abs(sx - x) < (g == .bowl || g == .hide ? 6 : 12) && !ballFlying {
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
        case let .fetch(k):
            facing = t.x >= x ? 1 : -1
            if let toy = toy(k) { pickUp(toy) } else { endGoal() }
        case .digUp:
            facing = t.x >= x ? 1 : -1
            goal = nil
            startDigging(.unbury)
        case .greet:
            greetArrived()
        case .laser:
            pounceLaser()
        case .come:
            facing = cursor().x >= x ? 1 : -1
            goal = nil
            needs.cheer(0.05)
            lastAttention = clock
            say(["Geldim!", "Buradayım!", "Hav! Geldim!"].randomElement()!, for: 1.8)
            onBark?(.small)
            state = .sitting; timer = 4
        case .bringBall:
            facing = cursor().x >= x ? 1 : -1
            if let b = ball, b.carried {
                b.drop(at: mouth, vx: facing * 70)
            }
            goal = nil
            needs.cheer(0.15)
            lastAttention = clock
            say(["Yine at!", "Bir daha!", "Getirdim!", "Hav! Al bakalım!"].randomElement()!, for: 2)
            onBark?(.double)
            state = .sitting; timer = 3
        case .bowl:
            if let r = bowlRect?() { facing = r.midX >= x ? 1 : -1 }
            if (bowlFood?() ?? 0) > 0 {
                startEating()
            } else {
                // Kap boş: bir kez ister, kabın yanında bekler. Kap doldurulunca (bowlFilled) gelip yer.
                // Hedef burada biter; yoksa her birkaç saniyede bir yeniden "ulaşıp" inlerdi.
                goal = nil
                bowlCooldown = 150
                say(["Mama?", "Kabım boş...", "Doldurur musun?"].randomElement()!, for: 2.2)
                onBark?(.whine)
                state = .sitting; timer = 8
            }
        case .bed:
            enterBed(auto: true)
        case .hide:
            enterHide()
        case .chase:
            facing = cursor().x >= x ? 1 : -1
            goal = nil
            diary.add(\.plays)
            needs.cheer(0.1)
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

    func endGoal() {
        goal = nil
        leapTarget = nil
        if [.idle, .walking, .sitting].contains(state) {
            plan = nil
            state = .idle; timer = 0.6
        }
    }

    func giveUp() {
        guard let g = goal else { return }
        switch g {
        case .fetch, .bringBall:
            dropToy()
            say("Ulaşamıyorum...", for: 2); onBark?(.whine)
        case .digUp:
            digUpAt = clock + .random(in: 600...1200)
        case .come:
            say("Gelemiyorum...", for: 2); onBark?(.whine)
        case .greet:
            say(greeting, for: 2.5); onBark?(.double)
        case .laser:
            laserTired()
        case .bowl:
            bowlCooldown = 120
            say("Mamaya ulaşamıyorum...", for: 2); onBark?(.whine)
        case .bed:
            if quiet {
                // yatağına ulaşamıyor: olduğu yerde uyur
                goal = nil; leapTarget = nil; plan = nil
                if platformID != nil { state = .sleeping; timer = 120 }
                return
            }
            say("Yatağıma gidemiyorum...", for: 2)
        case .hide:
            hideSpot = nil
            say("Saklanacak yere gidemedim 😅", for: 2)
        case let .visit(msg):
            say(msg, for: 3)
        case .chase:
            break
        }
        endGoal()
    }
}
