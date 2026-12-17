import AppKit
import Carbon
import QuartzCore
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    let world = World()
    lazy var dog = Dog(world: world)
    lazy var ball = Ball(world: world)
    var panel: NSPanel!
    var view: DogView!
    var bed: BedController!
    var bowl: BowlController!
    var ballCtl: BallController!
    var hotKey: HotKey?
    var statusItem: NSStatusItem!
    var loginMenuItem: NSMenuItem!
    var soundMenuItem: NSMenuItem!
    var bedMenuItem: NSMenuItem!
    var bowlMenuItem: NSMenuItem!
    var breakMenuItem: NSMenuItem!
    let barks = BarkPlayer()
    var last = CACurrentMediaTime()
    var worldClock = 0.0
    let size: CGFloat = 200

    // bildirim ve mola takibi
    var lastNotification = false
    var activeSince = CACurrentMediaTime()
    var lastReminder = 0.0
    var breakCheck = 0.0
    var breakReminders: Bool {
        get { UserDefaults.standard.object(forKey: "breakReminders") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "breakReminders") }
    }

    func cg(_ p: NSPoint) -> CGPoint { CGPoint(x: p.x, y: world.primaryHeight - p.y) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        world.refresh()
        dog.spawn()

        // yatak ve mama kabı (Karamel'in penceresinin altında durur)
        bed = BedController(world: world)
        bowl = BowlController(bedFrame: bed.panel.frame)
        dog.bedRect = { [weak self] in
            guard let self, self.bed.visible else { return nil }
            return self.bed.rectCG(primaryHeight: self.world.primaryHeight)
        }
        dog.onBedChange = { [weak self] inBed in self?.bed.occupied = inBed }
        dog.bowlRect = { [weak self] in
            guard let self, self.bowl.visible else { return nil }
            return self.bowl.rectCG(primaryHeight: self.world.primaryHeight)
        }
        dog.bowlFood = { [weak self] in self?.bowl.food ?? 0 }
        dog.eatFood = { [weak self] in if let b = self?.bowl { b.food = max(0, b.food - 1) } }
        dog.onEating = { [weak self] e in self?.bowl.eating = e }
        bowl.onFill = { [weak self] in self?.dog.bowlFilled() }

        // top
        ballCtl = BallController(ball: ball)
        ballCtl.primaryHeight = { [unowned self] in world.primaryHeight }
        dog.ball = ball
        ball.onThrown = { [weak self] in self?.dog.ballThrown() }
        dog.cursor = { [unowned self] in cg(NSEvent.mouseLocation) }

        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: size, height: size),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)   // yatağın önünde
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

        view = DogView(frame: NSRect(x: 0, y: 0, width: size, height: size))
        view.dog = dog
        view.toCG = { [unowned self] p in cg(p) }
        // yataktayken yatağın ön duvarı, yerken kabın önü Karamel'in önüne çizilir
        view.overlay = { [unowned self] in
            let me = panel.frame
            func local(_ f: NSRect) -> NSRect { NSRect(x: f.minX - me.minX, y: f.minY - me.minY, width: f.width, height: f.height) }
            if dog.state == .inBed, bed.visible { return [(BedArt.front, local(bed.panel.frame))] }
            if dog.state == .eating, bowl.visible { return [(BowlArt.front, local(bowl.panel.frame))] }
            return []
        }
        panel.contentView = view
        panel.orderFrontRegardless()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "🐶"
        statusItem.button?.toolTip = "petos — Karamel"
        let menu = NSMenu()
        func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
            let i = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            i.target = self
            return i
        }
        _ = item("Karamel'i çağır", #selector(callDog))
        _ = item("Karamel'i yatağına yatır", #selector(putToBed))
        let throwItem = item("Top at", #selector(throwBallFromMenu), key: "t")
        throwItem.keyEquivalentModifierMask = [.control, .option]
        _ = item("Mamayı doldur", #selector(fillBowl))
        menu.addItem(.separator())
        bedMenuItem = item("Yatağı göster", #selector(toggleBed))
        bedMenuItem.state = bed.visible ? .on : .off
        bowlMenuItem = item("Mama kabını göster", #selector(toggleBowl))
        bowlMenuItem.state = bowl.visible ? .on : .off
        _ = item("Yatağı ve kabı yerine getir", #selector(resetPlaces))
        menu.addItem(.separator())
        breakMenuItem = item("Mola hatırlatıcısı", #selector(toggleBreak))
        breakMenuItem.state = breakReminders ? .on : .off
        loginMenuItem = item("Açılışta başlat", #selector(toggleLogin))
        soundMenuItem = item("Ses", #selector(toggleSound))
        soundMenuItem.state = barks.enabled ? .on : .off
        dog.onBark = { [weak self] kind in self?.barks.play(kind) }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Çıkış", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
        setupLoginItem()

        // ⌃⌥T: imlecin olduğu yerden top at
        hotKey = HotKey(id: 1, keyCode: UInt32(kVK_ANSI_T), modifiers: UInt32(controlKey | optionKey)) { [weak self] in
            self?.throwBallFromCursor()
        }

        // geliştirme için: dışarıdan "top at" tetikleyici
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.petos.debug.throwBall"),
                                                            object: nil, queue: .main) { [weak self] _ in
            self?.throwBallFromMenu()
        }
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.petos.debug.hungry"),
                                                            object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            dog.hunger = 0.95
            if bowl.food == 0 { bowl.food = 3 }
            if dog.goal == nil, [.idle, .sitting, .walking, .sleeping].contains(dog.state) { dog.timer = 0 }
        }

        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc func callDog() { dog.spawn() }

    @objc func putToBed() {
        if !bed.visible { toggleBed() }
        dog.enterBed()
    }

    @objc func toggleBed() {
        bed.visible.toggle()
        bedMenuItem.state = bed.visible ? .on : .off
        if !bed.visible, dog.state == .inBed { dog.leaveBed(); dog.fall() }
    }

    @objc func resetPlaces() {
        if dog.state == .inBed { dog.leaveBed(); dog.fall() }
        if dog.state == .eating { dog.fall(); bowl.eating = false }
        bed.resetPosition()
        bowl.place(nextTo: bed.panel.frame)
        bowl.savePosition()
        if !bed.visible { toggleBed() }
        if !bowl.visible { toggleBowl() }
    }

    @objc func toggleBowl() {
        bowl.visible.toggle()
        bowlMenuItem.state = bowl.visible ? .on : .off
        if !bowl.visible, dog.state == .eating { dog.fall(); bowl.eating = false }
    }

    @objc func fillBowl() {
        if !bowl.visible { toggleBowl() }
        bowl.fill()
    }

    @objc func toggleBreak() {
        breakReminders.toggle()
        breakMenuItem.state = breakReminders ? .on : .off
        activeSince = CACurrentMediaTime()
    }

    /// Menüden: ekranın üst kısmından Karamel'in olduğu tarafa doğru at
    @objc func throwBallFromMenu() {
        let a = world.area(at: dog.x)
        let fromRight = dog.x < a.frame.midX
        let start = CGPoint(x: fromRight ? a.frame.maxX - 80 : a.frame.minX + 80, y: a.topY + 60)
        let v = CGVector(dx: (fromRight ? -1 : 1) * .random(in: 450...800), dy: .random(in: -300 ... -100))
        ball.throwFrom(start, velocity: v)
    }

    /// Kısayoldan: imlecin olduğu yerden, imlecin gittiği yöne
    func throwBallFromCursor() {
        let m = cg(NSEvent.mouseLocation)
        let dir: CGFloat = dog.x > m.x ? 1 : -1
        let v = CGVector(dx: dir * .random(in: 300...650), dy: .random(in: -650 ... -350))
        ball.throwFrom(m, velocity: v)
    }

    @objc func toggleSound() {
        barks.enabled.toggle()
        soundMenuItem.state = barks.enabled ? .on : .off
        if barks.enabled { barks.play(.single) }
    }

    // MARK: - Açılışta başlat (macOS Giriş Öğeleri)

    /// .app paketinden çalışıyorsak ilk açılışta kendini giriş öğesi olarak kaydeder.
    private func setupLoginItem() {
        guard Bundle.main.bundleIdentifier != nil else {
            loginMenuItem.isEnabled = false   // `swift run` ile çalışırken paket yok
            return
        }
        let key = "loginItemConfigured"
        if !UserDefaults.standard.bool(forKey: key) {
            do {
                try SMAppService.mainApp.register()
                UserDefaults.standard.set(true, forKey: key)
            } catch {
                NSLog("petos: giriş öğesi kaydedilemedi: \(error)")
            }
        }
        updateLoginMenuItem()
    }

    @objc func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            NSLog("petos: giriş öğesi değiştirilemedi: \(error)")
        }
        updateLoginMenuItem()
    }

    private func updateLoginMenuItem() {
        loginMenuItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    // MARK: - Mola hatırlatıcısı

    private func checkBreak(_ now: Double) {
        let anyInput = CGEventType(rawValue: ~0)!
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        if idle > 5 * 60 { activeSince = now }            // 5 dakika ara = mola verilmiş say
        guard breakReminders else { return }
        if now - activeSince > 50 * 60, now - lastReminder > 15 * 60 {
            lastReminder = now
            dog.remindBreak()
        }
    }

    func tick() {
        let now = CACurrentMediaTime()
        let dt = now - last
        last = now

        worldClock += dt
        if worldClock >= 0.1 {      // pencere listesini saniyede 10 kez oku
            worldClock = 0
            world.refresh()
            if world.notificationVisible && !lastNotification { dog.notified() }
            lastNotification = world.notificationVisible
        }
        breakCheck += dt
        if breakCheck >= 5 { breakCheck = 0; checkBreak(now) }

        dog.trackMouse(cg(NSEvent.mouseLocation), buttons: NSEvent.pressedMouseButtons != 0, dt: dt)
        ball.update(dt)
        dog.update(dt)
        ballCtl.sync()

        let c = dog.center
        panel.setFrameOrigin(NSPoint(x: c.x - size / 2, y: world.primaryHeight - c.y - size / 2))

        // Fare köpeğin üstündeyse tıklamaları yakala, değilse alttaki pencerelere geçir
        let hit = panel.frame.insetBy(dx: 52, dy: 58).contains(NSEvent.mouseLocation)
        panel.ignoresMouseEvents = !(hit || dog.state == .held)

        view.needsDisplay = true
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
