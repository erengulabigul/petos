import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Karamel ile Reçel: Karamel arada bir kediyi koklamaya gider; Reçel dinleniyorsa tıslar.
extension Dog {
    /// Reçel nerede (görünmüyorsa nil): ayak noktası ve üstünde durduğu platform
    struct CatSpot { var x: CGFloat; var y: CGFloat; var platformID: Int?; var resting: Bool }

    /// Reçel'i koklamaya git (aynı yerdeyse). decide() arada bir çağırır.
    func visitCat(_ c: CatSpot, seg: Platform) -> Bool {
        guard c.platformID == platformID, c.x >= seg.x0, c.x <= seg.x1, abs(c.x - x) > 90 else { return false }
        let side: CGFloat = c.x > x ? -1 : 1
        let tx = min(max(c.x + side * 40, seg.x0 + half), seg.x1 - half)
        say(["\(Cat.name)! 🐱", "Kedi! Bir koklayayım… 🐾", "\(Cat.name) ne yapıyor?"].randomElement()!, for: 1.6)
        walk(to: tx, run: false)
        return true
    }

    /// Reçel tısladı: korkup geri çekilir
    func catHissed(at cx: CGFloat) {
        diary.add(\.catHisses)
        guard [.idle, .walking, .sitting, .petted, .trick].contains(state) else { return }
        if state == .trick { return }   // numarasını bitirsin
        facing = cx > x ? 1 : -1
        say(["Ay! 😣", "Tamam tamam! 😅", "Sadece koklayacaktım… 🥺", "Peki peki… 🙈"].randomElement()!, for: 1.8)
        onBark?(.whine)
        guard goal == nil, let seg = currentSegment() else { return }
        plan = nil
        let back = x - facing * 90
        walk(to: min(max(back, seg.x0 + half), seg.x1 - half), run: false)
    }

    /// Reçel pati attı
    func catSwatted(at cx: CGFloat) {
        guard [.idle, .walking, .sitting, .petted].contains(state) else { return }
        say(["Ayy! 🥺", "Burnum! 🥺"].randomElement()!, for: 1.6)
        onBark?(.small)
        guard goal == nil, let seg = currentSegment() else { return }
        let away: CGFloat = cx > x ? -1 : 1
        walk(to: min(max(x + away * 110, seg.x0 + half), seg.x1 - half), run: true)
    }

    /// Yatağına gitti ama Reçel kurulmuş: söylenir, bir süre yatağa gitmeyi denemez
    func bedTakenByCat() {
        goal = nil
        plan = nil
        running = false
        catBedUntil = clock + 90
        say(["\(Cat.name)! O benim yatağım! 😤", "Hey! Yatağımdan in! 😤", "Benim yatağım ama… 🥺"].randomElement()!, for: 2.2)
        onBark?(.double)
        if platformID == nil { fall() } else { state = .sitting; timer = 3 }
        onClaimBed?()
    }

    /// Reçel lazerin üstüne atladı: nokta ondan da kaçar
    func laserDodged(_ dir: CGFloat) {
        guard laserOn else { return }
        let away: CGFloat = Bool.random() ? dir : -dir
        laserOffset = CGVector(dx: away * .random(in: 100...170), dy: .random(in: -40...10))
    }
}
