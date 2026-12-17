import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

// Toplantı modu: kamera ya da mikrofon açıkken Karamel kendiliğinden kenara çekilip sessizce yatar.
// Havlamaz, bildirime ve müziğe tepki vermez, mola hatırlatmaz; görüşme bitince gerinip kalkar.

extension Dog {
    /// Sessiz kalması gerekirken ne yapar: odakta yatağında uyur; görüşmede yatağına ya da bulunduğu yerin kenarına gidip yatar
    func quietRest() {
        if focusing { focusRest(); return }
        if bedRect?() != nil {
            if goal != .bed { setGoal(.bed) }
            return
        }
        guard goal == nil, let seg = currentSegment() else { return }
        let left = seg.x0 + half, right = seg.x1 - half
        let corner = abs(x - left) <= abs(right - x) ? left : right
        if left < right, abs(corner - x) > 24 {
            walk(to: corner)
        } else {
            plan = nil; running = false
            state = .sleeping; timer = 60
        }
    }

    /// Görüşme başladı
    func startMeeting() {
        guard !meeting else { return }
        meeting = true
        meetingFromBed = state == .inBed
        diary.add(\.meetings)
        if laserOn { stopLaser() }
        switch state {
        case .dancing: finishDance()
        case .tugging: endTug(dogKeeps: true)
        case .hiding: comeOut(found: false, text: "Görüşme mi? Sessizce çıkıyorum 🤫")
        default: break
        }
        if focusing { return }   // zaten uyuyor
        if state == .inBed {
            bedMode = .sleep; timer = 5
            return
        }
        say(["Görüşme mi? Sessiz oluyorum 🤫", "Şşş… kenarda bekliyorum 🤫"].randomElement()!, for: 2.4)
        if [.idle, .walking, .sitting, .petted, .trick].contains(state) {
            goal = nil; plan = nil; running = false; leapTarget = nil
            if platformID != nil { state = .idle; timer = 0.3 }
        } else if let g = goal, g != .bed {
            endGoal()
        }
    }

    /// Görüşme bitti: kendi gittiyse yatağından kalkar, uyuyorsa gerinir
    func endMeeting() {
        guard meeting else { return }
        meeting = false
        lastAttention = clock
        guard !focusing, !isNight else { return }
        switch state {
        case .inBed where !meetingFromBed:
            leaveBed()
            morningOut = false
            vx = facing * 140; vy = -480
            state = .airborne
            say(["Görüşme bitti mi? 🐶", "Bitti mi? Oynayalım mı? 🐶"].randomElement()!, for: 2.2)
        case .sleeping:
            startTrick(.stretch)
            say(["Görüşme bitti mi? 🐶", "Bitti mi? Oynayalım mı? 🐶"].randomElement()!, for: 2.2)
        default:
            break
        }
    }
}
