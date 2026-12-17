import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

// Windows kabuğunun mantığı: Karamel, Reçel, oyuncaklar ve eşyalar burada birbirine bağlanır, her karede güncellenir.
// Win32'ye dokunmaz: pencereler ShellWindow, menü MenuEntry listesi olarak gelir (Mac'te sahte pencerelerle de denenebilir).

/// Fare olayları (ekran noktası, punto)
enum MouseEvent {
    case down(CGPoint)
    case drag(CGPoint)
    case up(CGPoint)
    case right(CGPoint)
}

/// Saydam bir pencere
protocol ShellWindow: AnyObject {
    var onMouse: ((MouseEvent) -> Void)? { get set }
    var shown: Bool { get }
    func present(_ s: Surface, at origin: CGPoint)
    func move(to origin: CGPoint)
    func show()
    func hide()
    func raise()
}

/// Menü öğesi (kabuk Win32 menüsüne çevirir)
indirect enum MenuEntry {
    case info(String)
    case item(String, checked: Bool, action: () -> Void)
    case separator
    case submenu(String, [MenuEntry])

    static func item(_ t: String, _ action: @escaping () -> Void) -> MenuEntry { .item(t, checked: false, action: action) }
}

/// Kabuğun ihtiyaç duyduğu sistem parçaları
struct ShellSystem {
    var makeWindow: (_ clickThrough: Bool) -> ShellWindow
    var cursor: () -> CGPoint
    var buttonDown: () -> Bool
    var now: () -> Double
    var playSound: (BarkKind) -> Void
    var setSound: (_ on: Bool) -> Void
    var startAtLogin: () -> Bool
    var setStartAtLogin: (Bool) -> Void
    var showMenu: () -> Void
    var quit: () -> Void
}

/// Sürüklemeyi izler: hız (punto/sn) ve eşiği geçti mi
struct DragTrack {
    var start: CGPoint?
    var active = false
    var last: (p: CGPoint, t: Double)?
    var vel = CGVector.zero

    mutating func begin(_ p: CGPoint) { start = p; active = false; last = nil; vel = .zero }

    /// Eşik geçildi mi (ilk kez geçince true döner ve active olur)
    mutating func moved(_ p: CGPoint, threshold: CGFloat = 4) -> Bool {
        guard let s = start, !active, hypot(p.x - s.x, p.y - s.y) > threshold else { return false }
        active = true
        return true
    }

    mutating func track(_ p: CGPoint, at t: Double) {
        if let l = last, t > l.t {
            let dt = t - l.t
            let v = CGVector(dx: (p.x - l.p.x) / dt, dy: (p.y - l.p.y) / dt)
            vel = CGVector(dx: vel.dx * 0.5 + v.dx * 0.5, dy: vel.dy * 0.5 + v.dy * 0.5)
        }
        last = (p, t)
    }

    mutating func end() { start = nil; active = false }
}

// MARK: - Eşyalar (yatak, mama kapları)

/// Sürüklenebilen bir eşya: yeri ve görünürlüğü hatırlanır. Kaplara tıklamak onları doldurur.
final class Furniture {
    let win: ShellWindow
    private let key: String
    private(set) var rect: CGRect
    private let art: (Furniture) -> [PetImage]
    var onClick: (() -> Void)?
    var onMoved: (() -> Void)?

    var visible: Bool { didSet { UserDefaults.standard.set(visible, forKey: key + "Visible"); update() } }
    var suppressed = false { didSet { if suppressed != oldValue { update() } } }
    var shown: Bool { visible && !suppressed }
    var occupied = false { didSet { if occupied != oldValue { redraw() } } }
    var food: Int { didSet { if food != oldValue { UserDefaults.standard.set(food, forKey: key + "Food"); redraw() } } }

    private var drag = DragTrack()
    private var grabOffset = CGPoint.zero

    init(key: String, size: CGSize, win: ShellWindow, defaultOrigin: () -> CGPoint, fits: (CGRect) -> Bool,
         art: @escaping (Furniture) -> [PetImage]) {
        self.key = key
        self.win = win
        self.art = art
        let d = UserDefaults.standard
        var o = defaultOrigin()
        if let x = d.object(forKey: key + "X") as? Double, let y = d.object(forKey: key + "Y") as? Double,
           fits(CGRect(x: x, y: y, width: size.width, height: size.height)) {
            o = CGPoint(x: x, y: y)
        }
        rect = CGRect(origin: o, size: size)
        visible = d.object(forKey: key + "Visible") as? Bool ?? true
        food = d.object(forKey: key + "Food") as? Int ?? 3
        win.onMouse = { [weak self] e in self?.mouse(e) }
    }

    func update() {
        if shown { win.show(); redraw() } else { win.hide() }
    }

    func redraw() {
        guard shown else { return }
        var s = Surface(size: rect.size)
        for img in art(self) { s.draw(img, in: s.bounds) }
        win.present(s, at: rect.origin)
    }

    func move(to o: CGPoint) {
        rect.origin = o
        UserDefaults.standard.set(Double(o.x), forKey: key + "X")
        UserDefaults.standard.set(Double(o.y), forKey: key + "Y")
        if shown { win.move(to: o) }
        onMoved?()
    }

    func fill() {
        if food < 3 { food = 3 }
    }

    private func mouse(_ e: MouseEvent) {
        switch e {
        case .down(let p):
            drag.begin(p)
            grabOffset = CGPoint(x: p.x - rect.minX, y: p.y - rect.minY)
        case .drag(let p):
            _ = drag.moved(p, threshold: 3)
            if drag.active { move(to: CGPoint(x: p.x - grabOffset.x, y: p.y - grabOffset.y)) }
        case .up:
            if !drag.active { onClick?() }
            drag.end()
        case .right:
            break
        }
    }
}

// MARK: - Oyuncak pencereleri

final class ToyWindow {
    let toy: Toy
    let win: ShellWindow
    let size: CGSize
    var suppressed = false
    private var drawn: [Int] = []
    private var drag = DragTrack()
    private let now: () -> Double

    init(toy: Toy, win: ShellWindow, now: @escaping () -> Double) {
        self.toy = toy
        self.win = win
        self.now = now
        size = CGSize(width: max(toy.size.width, ToyArt.mound.size.width) + 12,
                      height: max(toy.size.height, ToyArt.mound.size.height) + 12)
        win.onMouse = { [weak self] e in self?.mouse(e) }
    }

    func sync() {
        let show = toy.exists && !toy.carried && !suppressed
        if !show { win.hide(); return }
        let cy = toy.buried ? toy.floorY - ToyArt.mound.size.height / 2 : toy.y
        let origin = CGPoint(x: (toy.x - size.width / 2).rounded(), y: (cy - size.height / 2).rounded())
        let state = [PetPainter.quarter(toy.spin), toy.facing > 0 ? 1 : 0, toy.buried ? 1 : 0]
        if state != drawn || !win.shown {
            drawn = state
            var s = Surface(size: size)
            PetPainter.drawToy(toy, on: &s)
            win.present(s, at: origin)
            win.show()
        } else {
            win.move(to: origin)
        }
    }

    private func mouse(_ e: MouseEvent) {
        switch e {
        case .down(let p):
            drag.begin(p)
        case .drag(let p):
            guard !toy.buried else { return }
            if drag.moved(p, threshold: 3) { toy.held = true }
            guard drag.active else { return }
            drag.track(p, at: now())
            toy.x = p.x
            toy.y = p.y
            sync()
        case .up:
            if drag.active {
                toy.throwFrom(CGPoint(x: toy.x, y: toy.y), velocity: drag.vel)
            } else if toy.buried {
                toy.throwFrom(CGPoint(x: toy.x, y: toy.floorY - toy.r - 4), velocity: CGVector(dx: .random(in: -120...120), dy: -520))
            } else {
                let up: CGFloat = toy.kind == .ball ? -720 : -480
                toy.throwFrom(CGPoint(x: toy.x, y: toy.y - 2), velocity: CGVector(dx: .random(in: -420...420), dy: up))
            }
            drag.end()
        case .right:
            break
        }
    }
}

// MARK: - Kabuk

final class PetShell {
    static let dogSize = CGSize(width: 280, height: 200)
    static let catSize = CGSize(width: 240, height: 170)

    let sys: ShellSystem
    let world = World()
    lazy var dog = Dog(world: world)
    lazy var cat = Cat(world: world)
    lazy var toys: [Toy] = ToyKind.allCases.map { Toy($0, world: world) }
    func toy(_ k: ToyKind) -> Toy { toys.first { $0.kind == k }! }

    var dogWin: ShellWindow!
    var catWin: ShellWindow!
    var laserWin: ShellWindow!
    var toyWins: [ToyWindow] = []
    var bed: Furniture!
    var bowl: Furniture!
    var catBed: Furniture!
    var catBowl: Furniture!

    private(set) var hidden = false
    var catOn: Bool {
        didSet { UserDefaults.standard.set(catOn, forKey: "winCatOn"); applyCat() }
    }
    var soundOn: Bool {
        didSet { UserDefaults.standard.set(soundOn, forKey: "winSound"); sys.setSound(soundOn) }
    }

    private var last = 0.0
    private var lastLively = 0.0
    private var worldClock = 0.0
    private var saveClock = 0.0
    private var raiseClock = 0.0
    private var hiddenAt = 0.0
    private var dogKey = 0
    private var catKey = 0
    private var dogDrag = DragTrack()
    private var dogTug = false
    private var dogDownOnToy = false
    private var catDrag = DragTrack()
    /// Döngü akıcı mı çalışmalı (yoksa kabuk yavaşlatır)
    private(set) var lively = true

    init(sys: ShellSystem) {
        self.sys = sys
        let d = UserDefaults.standard
        catOn = d.object(forKey: "winCatOn") as? Bool ?? true
        soundOn = d.object(forKey: "winSound") as? Bool ?? true
    }

    // MARK: Kurulum

    func start() {
        let d = UserDefaults.standard
        dog.needs = Needs.load(from: d)
        dog.learning = Learning.load(from: d)
        dog.diary = Diary.load(from: d)
        dog.treasures = TreasureBox.load(from: d)
        cat.needs = CatNeeds.load(from: d)
        CatArt.collar = .pink
        dog.onLearned = { [weak self] in self.map { $0.dog.learning.save(to: .standard) } }
        world.refresh()
        sys.setSound(soundOn)

        // eşyalar (hayvanların arkasında kalsınlar diye önce açılır)
        let primary = { [unowned self] in world.screens.first ?? ScreenArea(groundID: -1, frame: world.screen, groundY: world.groundY, topY: world.topLimit) }
        let fits = { [unowned self] (r: CGRect) in world.screens.contains { $0.frame.insetBy(dx: -20, dy: -20).contains(r) } }
        bed = Furniture(key: "winBed", size: BedArt.size, win: sys.makeWindow(false), defaultOrigin: {
            let a = primary()
            return CGPoint(x: a.frame.maxX - BedArt.size.width - 90, y: a.groundY - BedArt.size.height)
        }, fits: fits) { f in f.occupied ? [BedArt.back] : [BedArt.back, BedArt.front] }
        bowl = Furniture(key: "winBowl", size: BowlArt.size, win: sys.makeWindow(false), defaultOrigin: { [unowned self] in
            let a = primary()
            var x = bed.rect.minX - BowlArt.size.width - 40
            if x < a.frame.minX + 4 { x = bed.rect.maxX + 40 }
            return CGPoint(x: x, y: a.groundY - BowlArt.size.height)
        }, fits: fits) { f in [BowlArt.image(f.food)] }
        catBed = Furniture(key: "winCatBed", size: CatBedArt.size, win: sys.makeWindow(false), defaultOrigin: {
            let a = primary()
            return CGPoint(x: a.frame.minX + 70, y: a.groundY - CatBedArt.size.height)
        }, fits: fits) { f in f.occupied ? [CatBedArt.back] : [CatBedArt.back, CatBedArt.front] }
        catBowl = Furniture(key: "winCatBowl", size: CatBowlArt.size, win: sys.makeWindow(false), defaultOrigin: { [unowned self] in
            let a = primary()
            return CGPoint(x: catBed.rect.maxX + 28, y: a.groundY - CatBowlArt.size.height)
        }, fits: fits) { f in [CatBowlArt.image(f.food)] }
        bowl.onClick = { [unowned self] in fillBowl() }
        catBowl.onClick = { [unowned self] in fillCatBowl() }

        // Karamel
        dog.bedRect = { [unowned self] in bed.shown ? bed.rect : nil }
        dog.onBedChange = { [unowned self] _ in updateBedOccupancy() }
        dog.bowlRect = { [unowned self] in bowl.shown ? bowl.rect : nil }
        dog.bowlFood = { [unowned self] in bowl.food }
        dog.eatFood = { [unowned self] in bowl.food = max(0, bowl.food - 1) }
        dog.toys = toys
        dog.cursor = sys.cursor
        dog.onBark = { [unowned self] k in sys.playSound(k) }
        for t in toys {
            t.onThrown = { [weak self] t in self?.dog.toyThrown(t) }
            toyWins.append(ToyWindow(toy: t, win: sys.makeWindow(false), now: sys.now))
        }

        // Reçel
        cat.dog = dog
        cat.onSound = { [unowned self] k in sys.playSound(k) }
        cat.onPetted = { [unowned self] in dog.diary.add(\.catPets) }
        cat.onDiary = { [unowned self] kp in dog.diary.add(kp) }
        dog.catSpot = { [unowned self] in
            guard catOn, catWin.shown, cat.platformID != nil else { return nil }
            return Dog.CatSpot(x: cat.x, y: cat.y, platformID: cat.platformID,
                               resting: [.sleeping, .loafing, .grooming].contains(cat.state))
        }
        cat.bedRect = { [unowned self] in catBed.shown ? catBed.rect : nil }
        cat.dogBedRect = { [unowned self] in bed.shown && dog.state != .inBed ? bed.rect : nil }
        cat.bowlRect = { [unowned self] in catBowl.shown ? catBowl.rect : nil }
        cat.bowlFood = { [unowned self] in catBowl.food }
        cat.eatFood = { [unowned self] in catBowl.food = max(0, catBowl.food - 1) }
        cat.onBedChange = { [unowned self] in updateBedOccupancy() }
        cat.laserPoint = { [unowned self] in dog.laserOn && !hidden ? dog.laserPoint : nil }
        cat.onLaserPounce = { [unowned self] d in dog.laserDodged(d) }
        dog.catInBed = { [unowned self] in cat.inBed == .dog }
        dog.onClaimBed = { [unowned self] in cat.dogClaimsBed() }

        // pencereler: önce eşyalar, sonra hayvanlar (öndekiler sonra açılır)
        for f in [bed!, bowl!, catBed!, catBowl!] { f.update() }
        catWin = sys.makeWindow(false)
        dogWin = sys.makeWindow(false)
        laserWin = sys.makeWindow(true)
        dogWin.onMouse = { [unowned self] e in dogMouse(e) }
        catWin.onMouse = { [unowned self] e in catMouse(e) }

        dog.spawn()
        cat.spawn(near: dog.x - 160)
        applyCat()
        dogWin.show()
        last = sys.now()
        lastLively = last
    }

    func save() {
        let d = UserDefaults.standard
        dog.needs.save(to: d)
        cat.needs.save(to: d)
        dog.diary.save(to: d)
        dog.treasures.save(to: d)
        dog.learning.save(to: d)
    }

    // MARK: Döngü

    func tick() {
        let now = sys.now()
        let dt = min(max(now - last, 0), 0.1)
        last = now
        let mouse = sys.cursor()
        let buttons = sys.buttonDown()
        let catShown = catOn && catWin.shown

        let toyMoving = toys.contains { $0.isMoving }
        let busy = dog.isLively || toyMoving || dogDrag.active || dogTug || catDrag.active || buttons
            || dog.cursorNear(mouse) || (catShown && (cat.isLively || cat.hitBox.insetBy(dx: -20, dy: -20).contains(mouse)))
        if busy && (!hidden || catShown) { lastLively = now }
        lively = now - lastLively < 1.0

        let onWindow = (!hidden && (dog.platformID.map { !World.isGround($0) } ?? true))
            || toys.contains { $0.onWindow && !$0.buried }
            || (catShown && (cat.platformID.map { !World.isGround($0) } ?? (cat.inBed == nil)))
        worldClock += dt
        if worldClock >= (lively || onWindow ? 0.1 : 0.5) {
            worldClock = 0
            world.refresh()
        }
        saveClock += dt
        if saveClock >= 30 { saveClock = 0; save() }
        raiseClock += dt
        if raiseClock >= 4 {
            // başka "her zaman üstte" pencereler öne geçmesin
            raiseClock = 0
            if catShown { catWin.raise() }
            if !hidden { dogWin.raise() }
        }

        if !hidden {
            dog.trackMouse(mouse, buttons: buttons, dt: dt)
            for t in toys { t.update(dt) }
            dog.update(dt)
        }
        if catShown {
            cat.trackMouse(mouse, buttons: buttons, dt: dt)
            cat.update(dt)
            CatArt.mess = cat.needs.messLevel
        }
        for t in toyWins { t.suppressed = hidden; t.sync() }
        syncDog()
        if catShown { syncCat() }
        if dog.laserOn && !hidden {
            let p = dog.laserPoint
            if !laserWin.shown {
                var s = Surface(size: CGSize(width: 24, height: 24))
                PetPainter.drawLaser(on: &s)
                laserWin.present(s, at: CGPoint(x: p.x - 12, y: p.y - 12))
                laserWin.show()
            } else {
                laserWin.move(to: CGPoint(x: p.x - 12, y: p.y - 12))
            }
        } else {
            laserWin.hide()
        }
    }

    /// Bir pencerenin ekrandaki yeri: ortası c olacak şekilde, yarım punto adımlarla
    private func origin(center c: CGPoint, size: CGSize) -> CGPoint {
        func half(_ v: CGFloat) -> CGFloat { (v * 2).rounded() / 2 }
        return CGPoint(x: half(c.x - size.width / 2), y: half(c.y - size.height / 2))
    }

    /// Bir ekran dikdörtgeninin (CG) penceredeki yeri
    private func local(_ r: CGRect, center c: CGPoint, size: CGSize) -> CGRect {
        PetPainter.local(r, center: c, size: size)
    }

    /// Hayvanın bulunduğu ekranın (görev çubuğu hariç) pencere içindeki kısmı: balon dışarı taşmasın
    private func clip(center c: CGPoint, size: CGSize) -> CGRect {
        let a = world.area(at: c.x, y: c.y)
        let r = CGRect(x: a.frame.minX, y: a.frame.minY, width: a.frame.width, height: a.groundY - a.frame.minY)
        return local(r, center: c, size: size)
    }

    private func syncDog() {
        guard !hidden else { return }
        let size = PetShell.dogSize
        let c = dog.center
        let o = origin(center: c, size: size)
        var overlay: [(PetImage, CGRect)] = []
        if dog.state == .inBed, bed.shown { overlay = [(BedArt.front, local(bed.rect, center: c, size: size))] }
        if dog.state == .eating, bowl.shown { overlay = [(BowlArt.front, local(bowl.rect, center: c, size: size))] }

        var h = Hasher()
        h.combine(dog.frame); h.combine(dog.carry); h.combine(dog.drawnLook); h.combine(dog.facing)
        h.combine(dog.state == .climbing); h.combine(dog.climbSide); h.combine(dog.bodyRotation); h.combine(dog.speech)
        for ht in dog.hearts { h.combine(Int(ht.age * 30)); h.combine(ht.dx) }
        h.combine(Int(dog.anim * 8))
        h.combine(Int(dog.groomShake))
        h.combine(dog.carriedToy?.kind)
        if let r = dog.carriedToyRect() { h.combine(Int(r.minX - o.x)); h.combine(Int(r.minY - o.y)) }
        if dog.state == .tugging { h.combine(Int(dog.tugCursor.x / 2)); h.combine(Int(dog.tugCursor.y / 2)) }
        for (_, r) in overlay { h.combine(Int(r.minX)); h.combine(Int(r.minY)) }
        if let cv = dog.hideCover { h.combine(Int(cv.minX - o.x)); h.combine(Int(cv.minY - o.y)) }
        if dog.speech != nil { h.combine(Int(o.x)); h.combine(Int(o.y)) }
        let key = h.finalize()

        if key != dogKey || !dogWin.shown {
            dogKey = key
            var s = Surface(size: size)
            PetPainter.drawDog(dog, on: &s, overlay: overlay, clip: dog.speech == nil ? nil : clip(center: c, size: size))
            dogWin.present(s, at: o)
            dogWin.show()
        } else {
            dogWin.move(to: o)
        }
    }

    private func syncCat() {
        let size = PetShell.catSize
        let c = cat.center
        let o = origin(center: c, size: size)
        var overlay: [(PetImage, CGRect)] = []
        switch cat.inBed {
        case .own: overlay = [(CatBedArt.front, local(catBed.rect, center: c, size: size))]
        case .dog: overlay = [(BedArt.front, local(bed.rect, center: c, size: size))]
        case nil:
            if cat.state == .eating, !cat.eatingTreat, catBowl.shown {
                overlay = [(CatBowlArt.front, local(catBowl.rect, center: c, size: size))]
            }
        }
        var h = Hasher()
        h.combine(cat.frame); h.combine(cat.facing); h.combine(cat.speech); h.combine(CatArt.mess)
        h.combine(Int(cat.treatLeft * 3.99))
        for ht in cat.hearts { h.combine(Int(ht.age * 30)); h.combine(ht.dx) }
        for t in cat.tufts { h.combine(Int(t.age * 30)) }
        h.combine(cat.asleep ? Int(cat.anim * 8) : 0)
        for (_, r) in overlay { h.combine(Int(r.minX)); h.combine(Int(r.minY)) }
        if cat.speech != nil { h.combine(Int(o.x)); h.combine(Int(o.y)) }
        let key = h.finalize()
        if key != catKey || !catWin.shown {
            catKey = key
            var s = Surface(size: size)
            PetPainter.drawCat(cat, on: &s, overlay: overlay, clip: cat.speech == nil ? nil : clip(center: c, size: size))
            catWin.present(s, at: o)
            catWin.show()
        } else {
            catWin.move(to: o)
        }
    }

    func updateBedOccupancy() {
        bed?.occupied = dog.state == .inBed || cat.inBed == .dog
        catBed?.occupied = cat.inBed == .own
    }

    // MARK: Fare

    private func dogMouse(_ e: MouseEvent) {
        switch e {
        case .down(let p):
            dogDrag.begin(p)
            dogTug = false
            dogDownOnToy = false
            if let r = dog.carriedToyRect(), dog.carriedToy?.kind.tuggable == true {
                dogDownOnToy = r.insetBy(dx: -4, dy: -4).contains(p)
            }
        case .drag(let p):
            if !dogDrag.active, !dogTug, let s = dogDrag.start, hypot(p.x - s.x, p.y - s.y) > 4 {
                if dogDownOnToy, dog.startTug(cursor: p) {
                    dogTug = true
                } else {
                    dogDrag.active = true
                    dog.grab()
                }
            }
            guard dogDrag.active || dogTug else { return }
            dogDrag.track(p, at: sys.now())
            if dogTug {
                dog.tugMove(to: p)
                if dog.tugUserWon, let t = dog.toys.first(where: { $0.held }) { t.x = p.x; t.y = p.y }
            } else {
                dog.hold(at: p)
            }
        case .up:
            if dogTug {
                if dog.tugUserWon, let t = dog.toys.first(where: { $0.held }) {
                    dog.tugUserWon = false
                    t.throwFrom(CGPoint(x: t.x, y: t.y), velocity: dogDrag.vel)
                } else {
                    dog.endTug(dogKeeps: true)
                }
            } else if dogDrag.active {
                dog.release(velocity: dogDrag.vel)
            } else {
                dog.poke()
            }
            dogTug = false
            dogDrag.end()
        case .right:
            sys.showMenu()
        }
    }

    private func catMouse(_ e: MouseEvent) {
        switch e {
        case .down(let p):
            catDrag.begin(p)
        case .drag(let p):
            if catDrag.moved(p) { cat.grab() }
            guard catDrag.active else { return }
            catDrag.track(p, at: sys.now())
            cat.hold(at: p)
        case .up:
            if catDrag.active { cat.release(velocity: catDrag.vel) } else { cat.poke() }
            catDrag.end()
        case .right:
            sys.showMenu()
        }
    }

    // MARK: İşler (menüden)

    func setHidden(_ h: Bool) {
        guard h != hidden else { return }
        hidden = h
        cat.dogAway = h
        bed.suppressed = h
        bowl.suppressed = h
        if h {
            if dog.laserOn { dog.stopLaser() }
            hiddenAt = sys.now()
            dogWin.hide()
            laserWin.hide()
        } else {
            dog.needs.catchUp(elapsed: sys.now() - hiddenAt)
            world.refresh()
            dogKey = 0
            lastLively = sys.now()
        }
    }

    func callDog() {
        setHidden(false)
        dog.spawn(at: sys.cursor().x)
    }

    func callCat() {
        if !catOn { catOn = true; return }
        if Double.random(in: 0..<1) < 0.35, cat.platformID != nil {
            cat.say(["...😼", "Hıh. Sonra gelirim 😼", "Mrr? (umursamaz)"].randomElement()!, for: 2)
            return
        }
        cat.spawn(near: sys.cursor().x - 160)
    }

    func applyCat() {
        catBed.suppressed = !catOn
        catBowl.suppressed = !catOn
        if catOn, !catWin.shown {
            cat.spawn(near: hidden ? sys.cursor().x : dog.x)
            catKey = 0
            syncCat()
            if !hidden { dogWin.raise() }
            lastLively = sys.now()
        } else if !catOn {
            catWin.hide()
        }
    }

    func putToBed() {
        setHidden(false)
        if !bed.visible { bed.visible = true }
        dog.enterBed()
    }

    func fillBowl() {
        setHidden(false)
        if !bowl.visible { bowl.visible = true }
        bowl.fill()
        dog.bowlFilled()
    }

    func fillCatBowl() {
        if !catOn { catOn = true }
        if !catBowl.visible { catBowl.visible = true }
        catBowl.fill()
        cat.bowlFilled()
    }

    func throwToy(_ k: ToyKind) {
        setHidden(false)
        let t = toy(k)
        if t.carried { dog.dropToy() }
        let a = world.area(at: dog.x)
        let fromRight = dog.x < a.frame.midX
        let start = CGPoint(x: fromRight ? a.frame.maxX - 80 : a.frame.minX + 80, y: a.topY + 60)
        let v = CGVector(dx: (fromRight ? -1 : 1) * .random(in: 450...800), dy: .random(in: -300 ... -100))
        t.throwFrom(start, velocity: v)
        lastLively = sys.now()
    }

    func giveTreat() {
        setHidden(false)
        let t = toy(.treat)
        if t.carried || dog.state == .held { return }
        dog.treatGiven()
        let a = world.area(at: dog.x)
        var px = dog.x + dog.facing * .random(in: 50...90)
        px = min(max(px, a.frame.minX + 20), a.frame.maxX - 20)
        let top = max(a.topY + 10, dog.y - dog.bodyH - 60)
        t.throwFrom(CGPoint(x: px, y: top), velocity: CGVector(dx: 0, dy: -120))
    }

    func removeToys() {
        for t in toys where t.exists {
            if t.carried { dog.dropToy() }
            t.remove()
        }
    }

    func toggleLaser() {
        setHidden(false)
        if dog.laserOn { dog.stopLaser() } else { dog.startLaser(); if dog.laserOn, catOn { cat.laserStarted() } }
    }

    func resetPlaces() {
        if dog.state == .inBed { dog.leaveBed(); dog.fall() }
        if dog.state == .eating { dog.fall() }
        if cat.inBed != nil { cat.leaveBed(hop: false) }
        if cat.state == .eating, !cat.eatingTreat { cat.stopEating() }
        let a = world.screens.first ?? ScreenArea(groundID: -1, frame: world.screen, groundY: world.groundY, topY: world.topLimit)
        bed.move(to: CGPoint(x: a.frame.maxX - bed.rect.width - 90, y: a.groundY - bed.rect.height))
        var x = bed.rect.minX - bowl.rect.width - 40
        if x < a.frame.minX + 4 { x = bed.rect.maxX + 40 }
        bowl.move(to: CGPoint(x: x, y: a.groundY - bowl.rect.height))
        catBed.move(to: CGPoint(x: a.frame.minX + 70, y: a.groundY - catBed.rect.height))
        catBowl.move(to: CGPoint(x: catBed.rect.maxX + 28, y: a.groundY - catBowl.rect.height))
        for f in [bed!, bowl!, catBed!, catBowl!] { f.visible = true }
        applyCat()
    }

    // MARK: Menü

    func menu(version: String) -> [MenuEntry] {
        let name = dog.name
        let acc = Turkish.accusative(name)
        let n = dog.needs, cn = cat.needs
        let up = { (s: String) in s.uppercased(with: Locale(identifier: "tr_TR")) }
        var m: [MenuEntry] = []

        m.append(.info("🐶 \(up(name))   — \(hidden ? "gizli" : StatusText.dogMood(dog))"))
        m.append(.info("      🍖 Tokluk   \(StatusText.bar(1 - n.hunger))"))
        m.append(.info("      😊 Keyif     \(StatusText.bar(n.mood))"))
        m.append(.item("      📣 \(acc) çağır") { [unowned self] in callDog() })
        m.append(.item("      🍪 Ödül ver") { [unowned self] in giveTreat() })
        m.append(.item("      🥣 Mamasını doldur") { [unowned self] in fillBowl() })
        m.append(.item("      🛏 Yatağına yatır") { [unowned self] in putToBed() })
        m.append(.submenu("      🎾 Oyna", ToyKind.allCases.filter { $0 != .treat }.map { k in
            MenuEntry.item("\(k.name) at") { [unowned self] in throwToy(k) }
        } + [
            .item("🔴 Lazer noktası (Reçel de kovalar)", checked: dog.laserOn) { [unowned self] in toggleLaser() },
            .separator,
            .item("🧺 Oyuncakları topla") { [unowned self] in removeToys() },
        ]))
        m.append(.submenu("      🏠 Eşyalar", [
            .item("🛏 Yatağı göster", checked: bed.visible) { [unowned self] in
                bed.visible.toggle()
                if !bed.visible, dog.state == .inBed { dog.leaveBed(); dog.fall() }
            },
            .item("🥣 Mama kabını göster", checked: bowl.visible) { [unowned self] in
                bowl.visible.toggle()
                if !bowl.visible, dog.state == .eating { dog.fall() }
            },
            .item("🧲 Eşyaları yerine getir") { [unowned self] in resetPlaces() },
        ]))
        m.append(.item(hidden ? "      👀 \(acc) göster" : "      🙈 \(acc) gizle") { [unowned self] in setHidden(!hidden) })
        m.append(.separator)

        m.append(.info("🐱 \(up(Cat.name))   — \(catOn ? StatusText.catMood(cat, dogName: name) : "gizli")"))
        if catOn {
            m.append(.info("      🐟 Tokluk     \(StatusText.bar(1 - cn.hunger))" + (cn.isHungry ? "  — acıktı!" : "")))
            m.append(.info("      😺 Keyif       \(StatusText.bar(cn.mood))" + (cn.isGrumpy ? "  — huysuz" : "")))
            m.append(.info("      ✨ Tüyleri     \(StatusText.bar(1 - cn.mess))" + (cn.messLevel >= 1 ? "  — taranmak istiyor" : "")))
            m.append(.item("      📣 Reçel'i çağır") { [unowned self] in callCat() })
            m.append(.item("      🐟 Balık ödülü ver") { [unowned self] in cat.giveTreat() })
            m.append(.item("      🥣 Mamasını doldur") { [unowned self] in fillCatBowl() })
            m.append(.item("      🪮 Tüylerini tara") { [unowned self] in cat.startBrush() })
            m.append(.submenu("      🏠 Eşyaları", [
                .item("Minderini göster", checked: catBed.visible) { [unowned self] in
                    catBed.visible.toggle()
                    if !catBed.visible, cat.inBed == .own { cat.leaveBed(hop: false) }
                },
                .item("Mama kabını göster", checked: catBowl.visible) { [unowned self] in
                    catBowl.visible.toggle()
                    if !catBowl.visible, cat.state == .eating, !cat.eatingTreat { cat.stopEating() }
                },
            ]))
        }
        m.append(.item(catOn ? "      🙈 Reçel'i gizle" : "      👀 Reçel'i göster") { [unowned self] in catOn.toggle() })
        m.append(.separator)

        m.append(.item("🔊 Ses", checked: soundOn) { [unowned self] in soundOn.toggle() })
        m.append(.item("🚀 Windows açılınca başlat", checked: sys.startAtLogin()) { [unowned self] in
            sys.setStartAtLogin(!sys.startAtLogin())
        })
        m.append(.info("petos \(version) — Windows deneme sürümü"))
        m.append(.separator)
        m.append(.item("Çıkış") { [unowned self] in sys.quit() })
        return m
    }
}
