import AppKit
import QuartzCore
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    let prefs = Prefs()
    let world = World()
    lazy var dog = Dog(world: world)
    /// Bütün oyuncaklar (her türden bir tane)
    lazy var toys: [Toy] = ToyKind.allCases.map { Toy($0, world: world) }
    func toy(_ k: ToyKind) -> Toy { toys.first { $0.kind == k }! }
    var toyCtls: [ToyController] = []
    let updater = Updater()
    var panel: NSPanel!
    var view: DogView!
    var bed: BedController!
    var bowl: BowlController!
    var settings: SettingsWindowController!
    let barks = BarkPlayer()

    // kısayollar
    var throwKey: HotKey?, hideKey: HotKey?
    var registeredThrow: Shortcut?, registeredHide: Shortcut?

    // menü
    var statusItem: NSStatusItem!
    var callItem: NSMenuItem!, putToBedItem: NSMenuItem!, throwItem: NSMenuItem!, removeToysItem: NSMenuItem!
    var fullItem: NSMenuItem!, moodItem: NSMenuItem!, mealItem: NSMenuItem!, trickItem: NSMenuItem!
    var treatItem: NSMenuItem!, updateItem: NSMenuItem!
    var bedMenuItem: NSMenuItem!, bowlMenuItem: NSMenuItem!
    var hideItem: NSMenuItem!, breakMenuItem: NSMenuItem!, loginMenuItem: NSMenuItem!, soundMenuItem: NSMenuItem!

    // döngü
    var timer: Timer?
    var tickInterval = 0.0
    var last = CACurrentMediaTime()
    var lastLively = 0.0
    var worldClock = 0.0
    var slowClock = 0.0
    var saveClock = 0.0
    /// Panel köpekten geniş: konuşma balonu ekran kenarında da sığsın
    let panelSize = NSSize(width: 280, height: 200)

    // gizleme
    var hidden = false
    var hiddenAt = 0.0

    // bildirim ve mola takibi
    var lastNotification = false
    var activeSince = CACurrentMediaTime()
    var lastReminder = -Double.infinity

    // güncelleme
    let launchedAt = CACurrentMediaTime()
    var announcedVersion: String?

    func cg(_ p: NSPoint) -> CGPoint { CGPoint(x: p.x, y: world.primaryHeight - p.y) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        dog.needs = Needs.load(from: .standard)
        dog.learning = Learning.load(from: .standard)
        dog.onLearned = { [weak self] in self.map { $0.dog.learning.save(to: .standard) } }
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

        // oyuncaklar
        for t in toys {
            let c = ToyController(toy: t)
            c.primaryHeight = { [unowned self] in world.primaryHeight }
            toyCtls.append(c)
            t.onThrown = { [weak self] t in self?.dog.toyThrown(t) }
        }
        dog.toys = toys
        dog.cursor = { [unowned self] in cg(NSEvent.mouseLocation) }
        dog.onBark = { [weak self] kind in self?.barks.play(kind) }

        panel = NSPanel(contentRect: NSRect(origin: .zero, size: panelSize),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)   // yatağın önünde
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true

        view = DogView(frame: NSRect(origin: .zero, size: panelSize))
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

        settings = SettingsWindowController(prefs: prefs)
        buildMenu()
        prefs.onChange = { [weak self] in self?.applyPrefs() }
        applyPrefs()
        setupLoginItem()

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(screensChanged),
                       name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)

        #if DEBUG
        // geliştirme için: dışarıdan tetikleyiciler (yayın sürümünde yok)
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: Notification.Name("com.petos.debug.throwBall"), object: nil, queue: .main) { [weak self] _ in
            self?.throwBallFromMenu()
        }
        dnc.addObserver(forName: Notification.Name("com.petos.debug.throwToy"), object: nil, queue: .main) { [weak self] n in
            guard let self, let k = (n.object as? String).flatMap(ToyKind.init) else { return }
            k == .treat ? giveTreat() : throwToy(k)
        }
        dnc.addObserver(forName: Notification.Name("com.petos.debug.command"), object: nil, queue: .main) { [weak self] n in
            guard let self, let i = (n.object as? String).flatMap(Int.init), Command.allCases.indices.contains(i) else { return }
            dog.command(Command.allCases[i])
        }
        dnc.addObserver(forName: Notification.Name("com.petos.debug.hungry"), object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            dog.hunger = 0.95
            if bowl.food == 0 { bowl.food = 3 }
            if dog.goal == nil, [.idle, .sitting, .walking, .sleeping].contains(dog.state) { dog.timer = 0 }
        }
        dnc.addObserver(forName: Notification.Name("com.petos.debug.settings"), object: nil, queue: .main) { [weak self] _ in
            self?.openSettings()
        }
        #endif

        startTimer(hz: 60)
    }

    func applicationWillTerminate(_ notification: Notification) {
        if hidden { dog.needs.catchUp(elapsed: CACurrentMediaTime() - hiddenAt) }
        dog.needs.save(to: .standard)
        dog.learning.save(to: .standard)
    }

    // MARK: - Menü

    private func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "🐶"
        let menu = NSMenu()
        menu.delegate = self
        func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
            let i = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            i.target = self
            return i
        }
        // durum
        fullItem = menu.addItem(withTitle: "", action: nil, keyEquivalent: "")
        moodItem = menu.addItem(withTitle: "", action: nil, keyEquivalent: "")
        mealItem = menu.addItem(withTitle: "", action: nil, keyEquivalent: "")
        trickItem = menu.addItem(withTitle: "", action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        updateItem = item("", #selector(installUpdate))
        updateItem.isHidden = true
        callItem = item("", #selector(callDog))
        putToBedItem = item("", #selector(putToBed))
        _ = item("Mamayı doldur", #selector(fillBowl))
        treatItem = item("Ödül ver", #selector(giveTreatFromMenu))

        let commands = NSMenu()
        for (i, c) in Command.allCases.enumerated() {
            let ci = commands.addItem(withTitle: c.title, action: #selector(commandFromMenu(_:)), keyEquivalent: "")
            ci.target = self
            ci.tag = i
        }
        menu.addItem(withTitle: "Komutlar", action: nil, keyEquivalent: "").submenu = commands

        let toyMenu = NSMenu()
        toyMenu.autoenablesItems = true
        for k in ToyKind.throwable {
            let ti = toyMenu.addItem(withTitle: "\(k.name) at", action: #selector(throwToyFromMenu(_:)), keyEquivalent: "")
            ti.target = self
            ti.representedObject = k.rawValue
            if k == .ball { throwItem = ti }
        }
        toyMenu.addItem(.separator())
        removeToysItem = toyMenu.addItem(withTitle: "Oyuncakları topla", action: #selector(removeToys), keyEquivalent: "")
        removeToysItem.target = self
        menu.addItem(withTitle: "Oyuncaklar", action: nil, keyEquivalent: "").submenu = toyMenu
        menu.addItem(.separator())
        bedMenuItem = item("Yatağı göster", #selector(toggleBed))
        bowlMenuItem = item("Mama kabını göster", #selector(toggleBowl))
        _ = item("Yatağı ve kabı yerine getir", #selector(resetPlaces))
        menu.addItem(.separator())
        hideItem = item("", #selector(toggleHidden))
        breakMenuItem = item("Mola hatırlatıcısı", #selector(toggleBreak))
        loginMenuItem = item("Açılışta başlat", #selector(toggleLogin))
        soundMenuItem = item("Ses", #selector(toggleSound))
        _ = item("Ayarlar…", #selector(openSettings), key: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: "petos \(SystemWatch.version)", action: nil, keyEquivalent: "")
        if Updater.canUpdate { _ = item("Güncellemeleri denetle…", #selector(checkForUpdates)) }
        menu.addItem(withTitle: "Çıkış", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) { updateMenu() }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item == removeToysItem { return toys.contains { $0.exists } }
        if item == loginMenuItem { return Bundle.main.bundleIdentifier != nil }   // `swift run` ile paket yok
        return true
    }

    private func updateMenu() {
        guard statusItem != nil else { return }
        let name = prefs.dogName
        let acc = Turkish.accusative(name)
        statusItem.button?.toolTip = "petos — \(name)"
        callItem.title = "\(acc) çağır"
        putToBedItem.title = "\(acc) yatağına yatır"
        hideItem.title = hidden ? "\(acc) göster" : "\(acc) gizle"
        bedMenuItem.state = bed.visible ? .on : .off
        bowlMenuItem.state = bowl.visible ? .on : .off
        breakMenuItem.state = prefs.breakReminders ? .on : .off
        soundMenuItem.state = prefs.soundEnabled ? .on : .off
        loginMenuItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        updateStatusLines()
        if let r = updater.available {
            updateItem.isHidden = false
            updateItem.title = updater.installing ? "⬇️ Yeni sürüm \(r.version) indiriliyor…" : "⬆️ Yeni sürüm \(r.version) — Yükle"
        } else {
            updateItem.isHidden = true
        }
        func show(_ sc: Shortcut?, on item: NSMenuItem) {
            item.keyEquivalent = sc?.keyEquivalent ?? ""
            item.keyEquivalentModifierMask = sc?.menuModifiers ?? []
        }
        show(throwKey != nil ? registeredThrow : nil, on: throwItem)
        show(hideKey != nil ? registeredHide : nil, on: hideItem)
    }

    // MARK: - Ayarlar

    private func applyPrefs() {
        dog.name = prefs.dogName
        dog.dayClock = prefs.dayClock
        barks.enabled = prefs.soundEnabled
        barks.volume = Float(prefs.volume)
        if !prefs.muteDuringCalls { barks.quiet = false }
        updateShortcuts()
        applyWindowBehavior()
        updateMenu()
    }

    private func updateShortcuts() {
        var problems: [String] = []
        func register(_ sc: Shortcut, id: UInt32, current: inout HotKey?, registered: inout Shortcut?,
                      action: @escaping () -> Void) {
            if registered == sc, current != nil || sc == .off { return }
            current?.unregister()
            current = nil
            registered = sc
            guard let code = sc.keyCode else { return }
            current = HotKey.register(id: id, keyCode: code, modifiers: sc.carbonModifiers, action: action)
            if current == nil { problems.append(sc.label) }
        }
        register(prefs.throwShortcut, id: 1, current: &throwKey, registered: &registeredThrow) { [weak self] in
            self?.throwBallFromCursor()
        }
        register(prefs.hideShortcut, id: 2, current: &hideKey, registered: &registeredHide) { [weak self] in
            self?.toggleHidden()
        }
        let msg = problems.isEmpty ? nil
            : "\(problems.joined(separator: ", ")) başka bir uygulama tarafından kullanılıyor. Başka bir kısayol seç."
        if prefs.shortcutProblem != msg { prefs.shortcutProblem = msg }
    }

    /// Tam ekranda görünme ve ekran paylaşımında gizlenme
    private func applyWindowBehavior() {
        var behavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        if !prefs.hideInFullScreen { behavior.insert(.fullScreenAuxiliary) }
        let sharing: NSWindow.SharingType = prefs.hideFromCapture ? .none : .readOnly
        for p in [panel, bed.panel, bowl.panel] as [NSWindow] + toyCtls.map(\.panel) {
            if p.collectionBehavior != behavior { p.collectionBehavior = behavior }
            if p.sharingType != sharing { p.sharingType = sharing }
        }
    }

    @objc func openSettings() { settings.show() }

    // MARK: - Menü eylemleri

    @objc func callDog() {
        setHidden(false)
        dog.spawn(at: cg(NSEvent.mouseLocation).x)   // imlecin olduğu ekrana, imlecin hizasına
    }

    @objc func putToBed() {
        setHidden(false)
        if !bed.visible { toggleBed() }
        dog.enterBed()
    }

    @objc func toggleBed() {
        bed.visible.toggle()
        if !bed.visible, dog.state == .inBed { dog.leaveBed(); dog.fall() }
        updateMenu()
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
        if !bowl.visible, dog.state == .eating { dog.fall(); bowl.eating = false }
        updateMenu()
    }

    @objc func fillBowl() {
        setHidden(false)
        if !bowl.visible { toggleBowl() }
        bowl.fill()
    }

    @objc func toggleBreak() {
        prefs.breakReminders.toggle()
        activeSince = CACurrentMediaTime()
    }

    @objc func toggleSound() {
        prefs.soundEnabled.toggle()
        if prefs.soundEnabled { barks.play(.single) }
    }

    /// Menüden: ekranın üst kısmından Karamel'in olduğu tarafa doğru at
    func throwToy(_ k: ToyKind) {
        setHidden(false)
        let t = toy(k)
        if t.carried { dog.dropToy() }
        let a = world.area(at: dog.x)
        let fromRight = dog.x < a.frame.midX
        let start = CGPoint(x: fromRight ? a.frame.maxX - 80 : a.frame.minX + 80, y: a.topY + 60)
        let v = CGVector(dx: (fromRight ? -1 : 1) * .random(in: 450...800), dy: .random(in: -300 ... -100))
        t.throwFrom(start, velocity: v)
    }

    @objc func throwBallFromMenu() { throwToy(.ball) }

    @objc func throwToyFromMenu(_ sender: NSMenuItem) {
        guard let k = (sender.representedObject as? String).flatMap(ToyKind.init) else { return }
        throwToy(k)
    }

    /// Kısayoldan: topu imlecin olduğu yerden, imlecin gittiği yöne
    func throwBallFromCursor() {
        setHidden(false)
        let ball = toy(.ball)
        if ball.carried { dog.dropToy() }
        let m = cg(NSEvent.mouseLocation)
        let dir: CGFloat = dog.x > m.x ? 1 : -1
        let v = CGVector(dx: dir * .random(in: 300...650), dy: .random(in: -650 ... -350))
        ball.throwFrom(m, velocity: v)
    }

    /// Ödül: Karamel'in biraz önüne, yukarıdan düşer. Az önce bir numara yaptıysa onu öğrenir.
    func giveTreat() {
        setHidden(false)
        let t = toy(.treat)
        if t.carried { return }
        if dog.state == .held { return }
        dog.treatGiven()
        let a = world.area(at: dog.x)
        var px = dog.x + dog.facing * .random(in: 50...90)
        px = min(max(px, a.frame.minX + 20), a.frame.maxX - 20)
        let top = max(a.topY + 10, dog.y - dog.bodyH - 60)
        t.throwFrom(CGPoint(x: px, y: top), velocity: CGVector(dx: 0, dy: -120))
    }

    @objc func giveTreatFromMenu() { giveTreat() }

    @objc func commandFromMenu(_ sender: NSMenuItem) {
        guard Command.allCases.indices.contains(sender.tag) else { return }
        setHidden(false)
        dog.command(Command.allCases[sender.tag])
    }

    func remove(_ t: Toy) {
        if t.carried { dog.cuddling = false }
        t.remove()
        dog.toyRemoved(t)
        for c in toyCtls where c.toy === t { c.sync() }
    }

    @objc func removeToys() {
        for t in toys where t.exists { remove(t) }
    }

    // MARK: - Durum satırları

    private func bar(_ v: Double) -> String {
        let n = Int((min(1, max(0, v)) * 5).rounded())
        return String(repeating: "●", count: n) + String(repeating: "○", count: 5 - n)
    }

    private func updateStatusLines() {
        let n = dog.needs
        fullItem.title = "🍖 Tokluk   \(bar(1 - n.hunger))"
        moodItem.title = "😊 Keyif     \(bar(n.mood))"
        if let m = n.lastMeal {
            let f = RelativeDateTimeFormatter()
            f.locale = Locale(identifier: "tr_TR")
            f.unitsStyle = .full
            let ago = Date().timeIntervalSince(m) < 60 ? "az önce" : f.localizedString(for: m, relativeTo: Date())
            mealItem.title = "🕐 Son mama: \(ago)"
        } else {
            mealItem.title = "🕐 Son mama: henüz yok"
        }
        if let (t, level) = dog.learning.favorite {
            trickItem.title = "⭐ En sevdiği numara: \(t.title) (\(level)/\(Learning.maxLevel))"
            trickItem.isHidden = false
        } else {
            trickItem.isHidden = true
        }
    }

    // MARK: - Güncelleme

    private func autoCheckForUpdates(_ now: Double) {
        guard prefs.autoUpdate, Updater.canUpdate, !updater.installing, now - launchedAt > 10 else { return }
        if let last = updater.lastCheck, Date().timeIntervalSince(last) < 12 * 3600 { return }
        updater.check { [weak self] result in
            guard let self, case let .available(r) = result, announcedVersion != r.version else { return }
            announcedVersion = r.version
            if !hidden, dog.state != .held {
                dog.say("Yeni sürümüm var! 🐶 menüsüne bak", for: 5)
                dog.onBark?(.double)
            }
        }
    }

    @objc func checkForUpdates() {
        updater.check { [weak self] result in
            guard let self else { return }
            switch result {
            case let .available(r):
                announcedVersion = r.version
                confirmInstall(r)
            case let .upToDate(v):
                alert("petos güncel", "En son sürüm (\(v)) kurulu.")
            case let .failed(msg):
                alert("Denetlenemedi", msg)
            }
        }
    }

    @objc func installUpdate() {
        guard let r = updater.available else { return }
        confirmInstall(r)
    }

    private func confirmInstall(_ r: Updater.Release) {
        let a = NSAlert()
        a.messageText = "petos \(r.version) kurulsun mu?"
        let notes = r.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        a.informativeText = (notes.isEmpty ? "" : String(notes.prefix(600)) + "\n\n")
            + "\(prefs.dogName) birkaç saniyeliğine kapanıp yeni sürümle geri gelecek."
        a.addButton(withTitle: "Yükle")
        a.addButton(withTitle: "Sonra")
        NSApp.activate(ignoringOtherApps: true)
        guard a.runModal() == .alertFirstButtonReturn else { return }
        dog.needs.save(to: .standard)
        dog.learning.save(to: .standard)
        updater.install(r) { [weak self] err in
            if let err { self?.alert("Güncelleme kurulamadı", err) }
        }
        updateMenu()
    }

    private func alert(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        NSApp.activate(ignoringOtherApps: true)
        a.runModal()
    }

    // MARK: - Gizle / göster

    @objc func toggleHidden() { setHidden(!hidden) }

    func setHidden(_ h: Bool) {
        guard h != hidden else { return }
        hidden = h
        let now = CACurrentMediaTime()
        bed.suppressed = h
        bowl.suppressed = h
        for c in toyCtls { c.suppressed = h }
        if h {
            hiddenAt = now
            panel.orderOut(nil)
            for c in toyCtls { c.sync() }
            stopTimer()               // gizliyken hiç çalışmaz
        } else {
            dog.needs.catchUp(elapsed: now - hiddenAt)
            world.refresh()
            panel.orderFrontRegardless()
            last = now
            startTimer(hz: 60)
        }
        updateMenu()
    }

    // MARK: - Sistem olayları

    /// Ekran takıldı / çıkarıldı / çözünürlük değişti
    @objc func screensChanged() {
        world.refresh()
        for (p, save) in [(bed.panel as NSWindow, bed.savePosition), (bowl.panel as NSWindow, bowl.savePosition)] {
            let before = p.frame.origin
            fitOnScreen(p)
            if p.frame.origin != before { save() }
        }
        if ![.inBed, .eating, .held].contains(dog.state),
           !world.bounds.insetBy(dx: -10, dy: -10).contains(dog.center) {
            dog.spawn()
        }
        for t in toys where t.exists && !t.carried && !world.bounds.contains(CGPoint(x: t.x, y: t.y)) {
            remove(t)
        }
    }

    @objc func willSleep() { dog.needs.save(to: .standard) }

    @objc func didWake() {
        activeSince = CACurrentMediaTime()   // uyku = mola
        world.refresh()
    }

    // MARK: - Açılışta başlat (macOS Giriş Öğeleri)

    /// İlk açılışta, uygulama Uygulamalar klasöründeyse, açılışta başlatmak isteyip istemediğini sorar.
    private func setupLoginItem() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let key = "loginItemConfigured"
        let d = UserDefaults.standard
        guard !d.bool(forKey: key), SystemWatch.runningFromApplications else { return }
        d.set(true, forKey: key)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.askLoginItem() }
    }

    private func askLoginItem() {
        let alert = NSAlert()
        alert.messageText = "\(prefs.dogName) Mac açılınca da gelsin mi?"
        alert.informativeText = "Bunu istediğin zaman 🐶 menüsündeki “Açılışta başlat” ile değiştirebilirsin."
        alert.addButton(withTitle: "Evet")
        alert.addButton(withTitle: "Hayır")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            do { try SMAppService.mainApp.register() } catch { NSLog("petos: giriş öğesi kaydedilemedi: \(error)") }
        }
        updateMenu()
    }

    @objc func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            NSLog("petos: giriş öğesi değiştirilemedi: \(error)")
        }
        updateMenu()
    }

    // MARK: - Yavaş kontroller (5 saniyede bir): mola, görüşme

    private func slowChecks(_ now: Double) {
        let anyInput = CGEventType(rawValue: ~0)!
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        if idle > 5 * 60 { activeSince = now }            // 5 dakika ara = mola verilmiş say
        barks.quiet = prefs.muteDuringCalls && SystemWatch.microphoneInUse()
        autoCheckForUpdates(now)
        guard prefs.breakReminders else { return }
        if now - activeSince > Double(prefs.breakMinutes) * 60, now - lastReminder > 15 * 60 {
            lastReminder = now
            dog.remindBreak()
        }
    }

    // MARK: - Döngü

    private func startTimer(hz: Double) {
        timer?.invalidate()
        tickInterval = 1 / hz
        let t = Timer(timeInterval: tickInterval, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = hz < 30 ? tickInterval * 0.3 : 0
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
        tickInterval = 0
    }

    func tick() {
        let now = CACurrentMediaTime()
        let dt = now - last
        last = now
        let mouse = cg(NSEvent.mouseLocation)
        let buttons = NSEvent.pressedMouseButtons != 0

        // Akıcı animasyon gerekmiyorsa (uyuyor, oturuyor, yatakta) döngü yavaşlar: pil tasarrufu
        let toyMoving = toys.contains { $0.isMoving }
        if dog.isLively || toyMoving || view.dragging || view.tugDrag || buttons || dog.cursorNear(mouse) { lastLively = now }
        let lively = now - lastLively < 1.0

        // Pencere listesi: köpek ya da top bir pencerenin üstündeyse sık, değilse seyrek okunur
        let onWindow = dog.platformID.map { !World.isGround($0) } ?? (dog.state == .airborne || dog.state == .climbing)
        let ballOnWindow = toys.contains { $0.onWindow && !$0.buried }
        worldClock += dt
        if worldClock >= (lively || onWindow || ballOnWindow ? 0.1 : 0.5) {
            worldClock = 0
            world.refresh()
            if world.notificationVisible && !lastNotification { dog.notified() }
            lastNotification = world.notificationVisible
        }
        slowClock += dt
        if slowClock >= 5 { slowClock = 0; slowChecks(now) }
        saveClock += dt
        if saveClock >= 30 { saveClock = 0; dog.needs.save(to: .standard) }

        dog.trackMouse(mouse, buttons: buttons, dt: dt)
        for t in toys { t.update(dt) }
        dog.update(dt)
        for c in toyCtls { c.sync() }

        let c = dog.center
        func half(_ v: CGFloat) -> CGFloat { (v * 2).rounded() / 2 }
        let origin = NSPoint(x: half(c.x - panelSize.width / 2), y: half(world.primaryHeight - c.y - panelSize.height / 2))
        if origin != panel.frame.origin {
            panel.setFrameOrigin(origin)
            updateScreenClip(center: c, origin: origin)
        }

        // Fare köpeğin üstündeyse tıklamaları yakala, değilse alttaki pencerelere geçir.
        // ⌘ basılıyken her zaman geçirir: köpek bir pencerenin başlık çubuğunu kapatıyorsa altına tıklanabilsin.
        let onToy = dog.carriedToyRect()?.insetBy(dx: -4, dy: -4).contains(mouse) ?? false
        let hit = (dog.hitBox.contains(mouse) || onToy) && !NSEvent.modifierFlags.contains(.command)
        let ignore = !(hit || dog.state == .held || view.tugDrag)
        if panel.ignoresMouseEvents != ignore { panel.ignoresMouseEvents = ignore }

        view.redrawIfNeeded()
        if !hidden { startTimerIfRateChanged(lively ? 60 : 15) }
    }

    private func startTimerIfRateChanged(_ hz: Double) {
        if abs(1 / hz - tickInterval) > 1e-6 { startTimer(hz: hz) }
    }

    /// Karamel'in bulunduğu ekranın (menü çubuğu hariç) panel içindeki yeri: balon dışarı taşmasın
    private func updateScreenClip(center c: CGPoint, origin: NSPoint) {
        let p = NSPoint(x: c.x, y: world.primaryHeight - c.y)
        guard let s = NSScreen.screens.first(where: { $0.frame.contains(p) }) ?? NSScreen.screens.first else { return }
        let top = s.visibleFrame.maxY
        view.screenClip = NSRect(x: s.frame.minX - origin.x, y: s.frame.minY - origin.y,
                                 width: s.frame.width, height: top - s.frame.minY)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
