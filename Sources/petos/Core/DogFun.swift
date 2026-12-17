import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Eğlence: müzikle dans, sahibini karşılama, yılbaşı
extension Dog {

    // MARK: - Müzik ve dans

    /// Dans döngüsü (saniye): sağa sallan, zıpla, sola sallan, zıpla, kendi etrafında dön
    static let danceCycle = 4.0

    private var dancePhase: Double { danceTime.truncatingRemainder(dividingBy: Dog.danceCycle) }

    /// Zıplama anı mı (çizim için)
    var danceHopping: Bool {
        guard state == .dancing else { return false }
        let t = dancePhase
        return (t >= 1 && t < 1.5) || (t >= 2.5 && t < 3)
    }

    /// Dans ederken yerden yükseklik (punto)
    var lift: CGFloat {
        guard state == .dancing else { return 0 }
        let t = dancePhase
        let hop: Double
        if t >= 1 && t < 1.5 { hop = (t - 1) / 0.5 } else if t >= 2.5 && t < 3 { hop = (t - 2.5) / 0.5 } else { return 0 }
        return CGFloat(16 * sin(.pi * hop)).rounded()
    }

    /// Başka bir uygulama müzik çalmaya başladı / durdu
    func musicChanged(_ on: Bool) {
        guard on != musicOn else { return }
        musicOn = on
        if on {
            if quiet { return }   // odaklanırken dans etmez
            if state == .inBed {
                guard bedMode != .sleep else { return }
                bedMode = .happy; timer = 6
                say(["Müzik! 🎵", "Bu şarkıyı sevdim!"].randomElement()!, for: 2)
            } else if goal == nil, carriedToy == nil || !cuddling,
                      [.idle, .walking, .sitting, .petted].contains(state) || (state == .sleeping && !isNight) {
                startDance()
            }
        } else if state == .dancing {
            finishDance()
        }
    }

    /// Menüden "dene": müzik çalmasa da kısa bir dans
    func demoDance() {
        lastAttention = clock
        if state == .inBed {
            leaveBed()
            vx = facing * 140; vy = -480
            state = .airborne
            pendingDance = true          // yere inince dans eder
            return
        }
        if [.airborne, .climbing].contains(state) { pendingDance = true; return }
        guard platformID != nil, [.idle, .walking, .sitting, .petted, .sleeping, .trick, .lying, .dancing].contains(state) else {
            say("Biraz sonra! 🎵", for: 1.6)
            return
        }
        goal = nil
        startDance(demo: true)
    }

    func startDance(demo: Bool = false) {
        guard platformID != nil else { return }
        diary.add(\.dances)
        danceDemo = demo
        plan = nil; running = false
        cuddling = false
        state = .dancing
        danceTime = 0
        danceLength = demo ? 10 : .random(in: 14...24)
        danceDir = facing
        lastAttention = clock
        needs.cheer(0.05)
        if partyAge != nil {
            say("Bugün benim doğum günüm! 🎂", for: 3)
            onBark?(.double)
        } else {
            say(["Müzik! 🎵", "Dans zamanı!", "Bu şarkıyı sevdim!", "Hadi dans!"].randomElement()!, for: 1.8)
            onBark?(.small)
        }
    }

    func updateDance(_ dt: Double) {
        danceTime += dt
        let t = dancePhase
        if t < 1.5 {
            facing = danceDir
        } else if t < 3 {
            facing = -danceDir
        } else {
            facing = Int((t - 3) / 0.125) % 2 == 0 ? danceDir : -danceDir   // kendi etrafında döner
        }
        if danceTime >= danceLength || (!musicOn && !danceDemo) { finishDance() }
    }

    func finishDance() {
        lastDanceEnd = clock
        state = .sitting; timer = 2.5
        facing = danceDir
        if let age = partyAge {
            partyAge = nil
            say(age > 0 ? "Artık \(age) yaşındayım! 🎉" : "En güzel parti! 🎉", for: 3)
            onBark?(.double)
            for i in 0..<5 { hearts.append(Heart(dx: CGFloat(i - 2) * 10, age: 0)) }
        } else if Bool.random() {
            say(["Çok eğlendim!", "Başım döndü!", "Bir daha!"].randomElement()!, for: 1.6)
        }
    }

    // MARK: - Doğum günü

    /// Doğum günü kutlaması: özel dans, bitince yaşını söyler
    func celebrateBirthday(age: Int) {
        partyAge = age
        needs.cheer(0.3)
        demoDance()
        if state != .dancing && !pendingDance { say("Bugün benim doğum günüm! 🎂", for: 3) }
    }

    // MARK: - Günlük

    /// Uyuduğu süreyi dakikada bir günlüğe yazar
    func trackSleep(_ dt: Double) {
        let asleep = state == .sleeping || (state == .inBed && bedMode == .sleep) || (state == .lying && cuddling && isNight)
        guard asleep else { return }
        sleepAccum += dt
        if sleepAccum >= 60 { diary.addSleep(sleepAccum); sleepAccum = 0 }
    }

    // MARK: - Hoş geldin

    /// Sahibi bilgisayarın başına döndü (kilit açıldı / ekran uyandı). away: kaç saniye yoktu
    /// afterBreak: mola hatırlatmasından sonra mola verip döndü
    func welcome(away: Double, newYear: Bool = false, afterBreak: Bool = false) {
        if quiet || state == .hiding { return }
        lastAttention = clock
        needs.cheer(min(0.3, 0.05 + away / 3600 * 0.08))
        diary.add(\.greets)
        if afterBreak {
            diary.add(\.breaks)
            needs.cheer(0.1)
            greeting = ["Aferin! Mola iyi geldi mi? 💕", "Dinlendin mi? Ben seni bekledim!", "Mola süperdi! Hadi devam!"].randomElement()!
        } else if newYear {
            greeting = "Mutlu yıllar! 🎉"
        } else if away > 3 * 3600 {
            greeting = ["Seni çok özledim!", "Sonunda geldin!", "Neredeydin? Çok özledim!"].randomElement()!
        } else if away > 30 * 60 {
            greeting = ["Hoş geldin! Özledim!", "Geldin mi? Hav!", "Hoş geldin!"].randomElement()!
        } else {
            greeting = ["Hoş geldin!", "Geri geldin!", "Hav! Hoş geldin!"].randomElement()!
        }
        switch state {
        case .inBed:
            if bedMode == .sleep && isNight {
                say("Hı? Hoş geldin... 💤", for: 2)   // gece uykusundan kalkmaz
                return
            }
            leaveBed()
            vx = facing * 140; vy = -480
            state = .airborne
            setGoal(.greet)
        case .held, .eating, .snacking, .digging, .chewing, .tugging:
            say(greeting, for: 2.5)
            onBark?(.double)
        default:
            if state == .sleeping && isNight && away < 3600 {
                say("Hı? Hoş geldin... 💤", for: 2)
                return
            }
            stayUntil = -1
            setGoal(.greet)
            say(["Hav!", "Hav hav!"].randomElement()!, for: 1)
        }
    }

    /// İmlecin yanına vardı: zıplar, kalpler çıkar
    func greetArrived() {
        facing = cursor().x >= x ? 1 : -1
        goal = nil
        say(greeting, for: 2.6)
        onBark?(.double)
        for i in 0..<5 { hearts.append(Heart(dx: CGFloat(i - 2) * 10, age: 0)) }
        plan = nil; running = false
        vx = 0; vy = -420
        state = .airborne
        platformID = nil
        rideFrame = nil
    }
}
