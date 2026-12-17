import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Saklanılacak yer: bir pencerenin arkası ya da yanında başka ekran olmayan bir ekran kenarı
struct HideSpot: Equatable {
    /// Pencere (yoksa ekran kenarı)
    var window: Int?
    /// Pencerenin saklanmaya başladığı andaki yeri
    var frame: CGRect
    /// Saklanırken baktığı yön (örtünün içine doğru)
    var dir: CGFloat
    /// Örtünün kenarı (x)
    var edgeX: CGFloat
    var groundID: Int
    var groundY: CGFloat

    /// Örtü (CG): bu alanın içinde kalan kısmı çizilmez
    var cover: CGRect {
        if window != nil { return frame }
        return dir > 0 ? CGRect(x: edgeX, y: -100_000, width: 100_000, height: 200_000)
                       : CGRect(x: edgeX - 100_000, y: -100_000, width: 100_000, height: 200_000)
    }
}

/// Saklambaç
extension Dog {
    /// Kuyruğun örtünün dışında kalan kısmı (punto): karşı kenardan bu kadar görünür
    static let tailOut: CGFloat = 24
    static let hideLength = 80.0
    /// Kendi kendine en fazla bu sıklıkta saklanır
    static let hideCooldown = 1800.0

    /// Saklanırken bulunduğu yer (çizim ve tıklama için)
    var hideCover: CGRect? { state == .hiding ? hideSpot?.cover : nil }

    /// Bulunduğu ekranlarda saklanılabilecek yerler: önce pencereler
    func hideSpots() -> [HideSpot] {
        var out: [HideSpot] = []
        for a in world.screens {
            let gy = a.groundY
            for (id, f) in world.windows {
                // pencere yere kadar inmeli (patiler biraz görünebilir), Karamel'in başından yüksek olmalı
                guard f.minY < gy - bodyH - 6, f.maxY >= gy - 22, f.width > bodyW + 10,
                      f.midX >= a.frame.minX, f.midX < a.frame.maxX else { continue }
                for dir: CGFloat in [1, -1] {
                    let edge = dir > 0 ? f.minX : f.maxX
                    let approach = edge - dir * (half + 8)
                    guard approach - half >= a.frame.minX, approach + half <= a.frame.maxX else { continue }
                    // yaklaştığı yeri başka bir pencere kapatmasın
                    let spot = CGRect(x: approach - half, y: gy - bodyH, width: bodyW, height: bodyH)
                    if world.windows.contains(where: { $0.key != id && $0.value.intersects(spot) && $0.value.maxY >= gy - 22 }) { continue }
                    out.append(HideSpot(window: id, frame: f, dir: dir, edgeX: edge, groundID: a.groundID, groundY: gy))
                }
            }
        }
        if !out.isEmpty { return out }
        // pencere yoksa: yanında başka ekran olmayan bir ekran kenarının arkası
        for a in world.screens {
            for dir: CGFloat in [-1, 1] {
                let edge = dir > 0 ? a.frame.maxX : a.frame.minX
                let neighbour = world.screens.contains { o in
                    o.groundID != a.groundID && abs((dir > 0 ? o.frame.minX : o.frame.maxX) - edge) < 2
                        && o.frame.maxY > a.frame.minY && o.frame.minY < a.frame.maxY
                }
                if neighbour { continue }
                out.append(HideSpot(window: nil, frame: a.frame, dir: dir, edgeX: edge, groundID: a.groundID, groundY: a.groundY))
            }
        }
        return out
    }

    /// Saklambaç başlat (menüden ya da kendi isteğiyle). Saklanacak yer yoksa false.
    @discardableResult
    func startHide(announce: Bool = true) -> Bool {
        let spots = hideSpots()
        // aynı ekrandaki en yakın birkaç yerden biri
        let here = world.area(at: x, y: y).groundID
        let local = spots.filter { $0.groundID == here }
        let pool = (local.isEmpty ? spots : local).sorted { abs($0.edgeX - x) < abs($1.edgeX - x) }.prefix(3)
        guard let spot = pool.randomElement() else {
            say("Saklanacak yer bulamadım… 🤔", for: 2.4)
            return false
        }
        switch state {
        case .inBed: leaveBed(); vx = facing * 140; vy = -480; state = .airborne
        case .eating: stopEating()
        case .tugging: endTug(dogKeeps: true)
        default: break
        }
        dropToy()
        cuddling = false
        lastHide = clock
        hideSpot = spot
        if announce {
            say(["Saklambaç! Gözlerini kapat, 10'a kadar say! 🙈", "Saklambaç oynayalım! Beni bul! 🙈"].randomElement()!, for: 3)
            onBark?(.double)
        }
        setGoal(.hide)
        return true
    }

    /// Saklanacağı yerin hemen dışı (yürüyerek gider)
    var hideApproach: CGPoint? {
        guard let s = hideSpot else { return nil }
        return CGPoint(x: s.edgeX - s.dir * (half + 8), y: s.groundY)
    }

    /// Saklanınca durduğu yer: yalnızca kuyruğu örtünün dışında
    var hideX: CGFloat {
        guard let s = hideSpot else { return x }
        return s.edgeX + s.dir * (half - Dog.tailOut)
    }

    /// Yerin yanına vardı: örtünün arkasına süzülür
    func enterHide() {
        goal = nil
        guard let s = hideSpot else { state = .idle; timer = 0.5; return }
        facing = s.dir
        hideTime = 0
        hideHinted = false
        diary.add(\.hides)
        state = .hiding
        running = false
    }

    func updateHide(_ dt: Double) {
        guard let s = hideSpot else { state = .idle; return }
        // pencere taşındı ya da kapandı: saklanacak yer kalmadı
        if let id = s.window {
            guard let f = world.window(id), abs(f.minX - s.frame.minX) + abs(f.minY - s.frame.minY) < 8,
                  abs(f.width - s.frame.width) < 8 else {
                comeOut(found: false, text: "Saklandığım yer gitti! 😮")
                return
            }
        }
        y = world.ground(s.groundID)?.y ?? s.groundY
        hideTime += dt
        let tx = hideX
        if abs(tx - x) > 1 {
            let step = min(abs(tx - x), walkSpeed * 1.6 * CGFloat(min(dt, 0.05)))
            x += (tx > x ? 1 : -1) * step
            advanceWalk(step)
        }
        if !hideHinted, hideTime > 40 {
            hideHinted = true
            say(["Hihi 🤭", "Pışşt! 🤫"].randomElement()!, for: 1.4)
            onBark?(.small)
        }
        if hideTime > Dog.hideLength { comeOut(found: false) }
    }

    /// Saklanırken yürüyor mu (örtünün arkasına süzülürken)
    var hideSneaking: Bool { state == .hiding && abs(hideX - x) > 1 }

    /// Bulundu ya da sıkılıp çıktı
    func comeOut(found: Bool, text: String? = nil) {
        guard state == .hiding, let s = hideSpot else { return }
        hideSpot = nil
        lastAttention = clock
        if found {
            diary.add(\.found)
            needs.cheer(0.15)
            say(text ?? ["Buldun! 🎉", "Yakalandım! 😄", "Nasıl buldun?! 🙈"].randomElement()!, for: 2.4)
            onBark?(.double)
            for i in 0..<5 { hearts.append(Heart(dx: CGFloat(i - 2) * 10, age: 0)) }
        } else {
            needs.cheer(0.05)
            say(text ?? ["Buradayım! Bulamadın 😄", "Ce-ee! Buradayım! 😄"].randomElement()!, for: 2.6)
            onBark?(.double)
        }
        // örtünün dışına zıplar
        let out = s.edgeX - s.dir * (half + 4)
        let b = world.bounds
        x = min(max(x, b.minX + half), b.maxX - half)
        facing = -s.dir
        launch(to: CGPoint(x: min(max(out, b.minX + half), b.maxX - half), y: s.groundY))
    }
}

/// Odak modu: Karamel uyur, rahatsız etmez; bitince mola ister
extension Dog {
    func startFocus() {
        focusing = true
        lastAttention = clock
        if laserOn { stopLaser() }
        if state == .hiding { comeOut(found: false, text: "Tamam, odaklanalım!") }
        pendingDance = false
        pendingVisit = nil
        say("Odaklanıyoruz! Ben de kestireyim 🤫", for: 2.6)
        onBark?(.small)
        switch state {
        case .inBed:
            bedMode = .sleep; timer = 60
        case .idle, .walking, .sitting, .sleeping, .petted, .trick, .lying, .dancing:
            if state == .dancing { finishDance() }
            goal = nil
            focusRest()
        default:
            break   // inince / işini bitirince decide() uyumaya götürür
        }
    }

    /// Odaklanırken: yatağı varsa oraya gider, yoksa olduğu yerde uyur
    func focusRest() {
        if bedRect?() != nil, goal != .bed {
            setGoal(.bed)
        } else if goal == nil {
            plan = nil; running = false
            state = .sleeping; timer = 60
        }
    }

    /// Süre doldu (completed) ya da sahibi bitirdi
    func endFocus(completed: Bool, minutes: Int) {
        guard focusing else { return }
        focusing = false
        lastAttention = clock
        let msg: String
        if completed {
            diary.add(\.focus)
            diary.add(\.focusMinutes, minutes)
            needs.cheer(0.1)
            msg = ["Odak bitti! Aferin 🎉 Biraz mola verelim mi? ☕", "Süper çalıştın! 🎉 Hadi biraz gerinelim!"].randomElement()!
            for i in 0..<5 { hearts.append(Heart(dx: CGFloat(i - 2) * 10, age: 0)) }
        } else {
            if minutes > 0 { diary.add(\.focusMinutes, minutes) }
            msg = "Odak bitti! Oynayalım mı? 🐶"
        }
        onBark?(.double)
        switch state {
        case .inBed:
            leaveBed()
            morningOut = false
            vx = facing * 140; vy = -480
            state = .airborne
            say("Hav! 🎉", for: 1.2)
            setGoal(.visit(msg))
        case .sleeping, .idle, .sitting, .walking:
            state = .idle
            say("Hav! 🎉", for: 1.2)
            setGoal(.visit(msg))
        default:
            say(msg, for: 3.5)
        }
    }
}
