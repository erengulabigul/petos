import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Banyo ve tarama
enum Groom { case bath, brush }

extension Dog {
    /// Banyo: köpük (0–bathFoam), silkelenme (– bathShake), parıltı (– bathEnd)
    static let bathFoam = 4.2, bathShake = 5.8, bathEnd = 7.2
    static let brushEnd = 4.6

    /// Banyo bitince ne kadar temiz görünsün (çizim için)
    var shownDirt: Int {
        if state == .grooming && groom == .bath && groomTime >= Dog.bathShake { return 0 }
        return needs.dirtLevel
    }

    /// Çizilecek görünüm: dolaptakiler + kir
    var drawnLook: Look {
        var l = look
        l.dirt = shownDirt
        return l
    }

    /// Menüden: banyo yaptır / tara
    func startGroom(_ g: Groom) {
        lastAttention = clock
        switch state {
        case .held, .airborne, .climbing:
            pendingGroom = g          // inince
            return
        case .inBed:
            leaveBed()
            pendingGroom = g
            vx = facing * 120; vy = -420
            state = .airborne
            return
        case .eating:
            stopEating()
        case .tugging:
            endTug(dogKeeps: true)
        default:
            break
        }
        guard platformID != nil else { pendingGroom = g; fall(); return }
        dropToy()
        cuddling = false
        goal = nil
        plan = nil; running = false
        pendingGroom = nil
        groom = g
        groomTime = 0
        groomStage = 0
        state = .grooming
        switch g {
        case .bath:
            say(needs.dirtLevel == 0 ? "Banyo mu? Zaten temizim ama olsun! 🫧" : "Banyo mu?! 😳", for: 1.6)
            onBark?(.whine)
        case .brush:
            say(["Ohh, taranmayı severim!", "Tüylerimi tara! 🪮"].randomElement()!, for: 2)
            onBark?(.small)
        }
    }

    func updateGroom(_ dt: Double) {
        groomTime += dt
        let t = groomTime
        switch groom {
        case .bath:
            if groomStage == 0, t > 1.6 {
                groomStage = 1
                say(["Köpük köpük! 🫧", "Mis gibi köpük!"].randomElement()!, for: 2.4)
            } else if groomStage == 1, t > Dog.bathFoam {
                groomStage = 2
                say("Brrr! 💦", for: 1.4)
                onBark?(.double)
            } else if groomStage == 2, t > Dog.bathShake {
                groomStage = 3
                needs.dirt = 0
                needs.cheer(0.15)
                diary.add(\.baths)
                say(["Mis gibi oldum! ✨", "Tertemizim! ✨"].randomElement()!, for: 2.4)
                for i in 0..<5 { hearts.append(Heart(dx: CGFloat(i - 2) * 10, age: 0)) }
            } else if t > Dog.bathEnd {
                state = .sitting; timer = 2
            }
        case .brush:
            if groomStage == 0, t > Dog.brushEnd - 1 {
                groomStage = 1
                needs.soil(-0.35)
                needs.cheer(0.1)
                diary.add(\.brushes)
                say(["Tüylerim parlıyor! ✨", "Ohh, çok güzeldi!"].randomElement()!, for: 2)
                hearts.append(Heart(dx: .random(in: -12...12), age: 0))
            } else if t > Dog.brushEnd {
                state = .sitting; timer = 2
            }
        }
    }

    /// Banyoda silkelenirken yana titreme (punto)
    var groomShake: CGFloat {
        guard state == .grooming, groom == .bath, groomTime > Dog.bathFoam, groomTime < Dog.bathShake else { return 0 }
        return Int(groomTime / 0.05) % 2 == 0 ? 3 : -3
    }

    var groomFrame: Frame {
        let t = groomTime
        switch groom {
        case .bath:
            if t < Dog.bathFoam { return .sit(0) }
            if t < Dog.bathShake { return .stand(Int(t / 0.06) % 4) }
            return .happy(Int(anim / 0.11) % 4)
        case .brush:
            return t < Dog.brushEnd - 1 ? .lieHappy(Int(anim / 0.3) % 2) : .happy(Int(anim / 0.11) % 4)
        }
    }
}
