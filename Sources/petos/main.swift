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
    let decor = DecorController()
    let laser = LaserController()
    let confetti = ConfettiController()
    let diaryMenu = DiaryMenu()
    let badgeMenu = BadgeMenu()
    var badges = Badges()
    /// Henüz duyurulmamış yeni rozetler
    var pendingBadges: [Badge] = []
    /// Odak modu: ne zaman biter, kaç dakika
    var focusEnd: Date?
    var focusStart = Date()
    var focusMinutes = 0
    let treasureMenu = TreasureMenu()
    let weather = WeatherService()
    /// Hava geldiğinde durumu söylesin (hava durumu yeni açıldı / şehir değişti)
    var weatherAnnounce = false
    /// Görüşme: art arda kaç denetimde kamera / mikrofon açıktı, kaç denetimde kapalıydı
    var meetingStreak = 0
    var meetingOff = 0
    let guide = FeatureGuide()
    var guideItem: NSMenuItem!
    let snow = SnowController()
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
    var birthdayItem: NSMenuItem!, diaryItem: NSMenuItem!, wardrobeItem: NSMenuItem!, laserItem: NSMenuItem!
    var cleanItem: NSMenuItem!, badgeItem: NSMenuItem!, focusItem: NSMenuItem!, furnitureItem: NSMenuItem!
    var bedMenuItem: NSMenuItem!, bowlMenuItem: NSMenuItem!
    var treasureItem: NSMenuItem!, weatherItem: NSMenuItem!
    var trickItems: [NSMenuItem] = []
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
    /// Mola hatırlatıldı (ne zaman), kaç kez; hatırlatmadan sonra en az 3 dakika ara verdi mi
    var breakAskedAt: Double?
    var breakNth = 0
    var tookBreak = false
    /// Menüden "dene": bu zamana kadar doğum günü süsleri
    var birthdayDemoUntil = 0.0

    // hoş geldin: ne zamandan beri yok, ekran kilitli mi
    var awaySince: Date?
    var screenLocked = false
    var sleptAt: Date?
    var lastIdle: Double = 0
    // müzik: art arda kaç denetimde çalıyordu
    var musicStreak = 0

    // güncelleme
    let launchedAt = CACurrentMediaTime()
    var announcedVersion: String?

    func cg(_ p: NSPoint) -> CGPoint { CGPoint(x: p.x, y: world.primaryHeight - p.y) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        dog.needs = Needs.load(from: .standard)
        dog.learning = Learning.load(from: .standard)
        dog.diary = Diary.load(from: .standard)
        badges = Badges.load(from: .standard)
        dog.treasures = TreasureBox.load(from: .standard)
        weather.onUpdate = { [weak self] old, new in self?.weatherUpdated(from: old, to: new) }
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
        settings.chooseCity = { [weak self] in self?.chooseCity() }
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
        ws.addObserver(self, selector: #selector(screensSlept), name: NSWorkspace.screensDidSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(screensWoke), name: NSWorkspace.screensDidWakeNotification, object: nil)
        let lock = DistributedNotificationCenter.default()
        lock.addObserver(self, selector: #selector(screenLockedNote), name: Notification.Name("com.apple.screenIsLocked"), object: nil)
        lock.addObserver(self, selector: #selector(screenUnlockedNote), name: Notification.Name("com.apple.screenIsUnlocked"), object: nil)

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
        dnc.addObserver(forName: Notification.Name("com.petos.debug.welcome"), object: nil, queue: .main) { [weak self] n in
            let minutes = (n.object as? String).flatMap(Double.init) ?? 10
            self?.dog.welcome(away: minutes * 60)
        }
        dnc.addObserver(forName: Notification.Name("com.petos.debug.music"), object: nil, queue: .main) { [weak self] n in
            self?.dog.musicChanged((n.object as? String) == "1")
        }
        dnc.addObserver(forName: Notification.Name("com.petos.debug.photo"), object: nil, queue: .main) { [weak self] _ in
            self?.takePhoto()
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
        dnc.addObserver(forName: Notification.Name("com.petos.debug.laser"), object: nil, queue: .main) { [weak self] _ in
            self?.toggleLaser()
        }
        dnc.addObserver(forName: Notification.Name("com.petos.debug.birthday"), object: nil, queue: .main) { [weak self] _ in
            self?.birthdayDemo()
        }
        dnc.addObserver(forName: Notification.Name("com.petos.debug.breakReminder"), object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            breakAskedAt = CACurrentMediaTime()
            dog.remindBreak(nth: breakNth)
            breakNth += 1
        }
        dnc.addObserver(forName: Notification.Name("com.petos.debug.breakDone"), object: nil, queue: .main) { [weak self] _ in
            self?.dog.welcome(away: 300, afterBreak: true)
        }
        dnc.addObserver(forName: Notification.Name("com.petos.debug.hide"), object: nil, queue: .main) { [weak self] _ in
            self?.playHideAndSeek()
        }
        dnc.addObserver(forName: Notification.Name("com.petos.debug.bath"), object: nil, queue: .main) { [weak self] n in
            guard let self else { return }
            if (n.object as? String) == "dirty" { dog.needs.dirt = 0.95 }
            (n.object as? String) == "brush" ? brushDog() : giveBath()
        }
        dnc.addObserver(forName: Notification.Name("com.petos.debug.focus"), object: nil, queue: .main) { [weak self] n in
            guard let self else { return }
            if (n.object as? String) == "stop" { stopFocus(); return }
            startFocus(minutes: (n.object as? String).flatMap(Double.init) ?? 0.25)
        }
        dnc.addObserver(forName: Notification.Name("com.petos.debug.trick"), object: nil, queue: .main) { [weak self] n in
            guard let self, let i = (n.object as? String).flatMap(Int.init), Trick.shows.indices.contains(i) else { return }
            dog.perform(Trick.shows[i])
        }
        dnc.addObserver(forName: Notification.Name("com.petos.debug.treasure"), object: nil, queue: .main) { [weak self] _ in
            self?.digForTreasure()
        }
        dnc.addObserver(forName: Notification.Name("com.petos.debug.meeting"), object: nil, queue: .main) { [weak self] n in
            guard let self else { return }
            (n.object as? String) == "0" ? dog.endMeeting() : dog.startMeeting()
        }
        dnc.addObserver(forName: Notification.Name("com.petos.debug.weather"), object: nil, queue: .main) { [weak self] n in
            guard let self else { return }
            switch n.object as? String {
            case "off": weather.set(nil)
            case "hot": weather.set(WeatherNow(sky: .clear, temp: 33))
            case "cold": weather.set(WeatherNow(sky: .cloudy, temp: 1))
            case let s?: weather.set(WeatherNow(sky: Sky(code: Int(s) ?? 0), temp: 12))
            default: weather.set(WeatherNow(sky: .rain, temp: 12))
            }
        }
        #endif

        startTimer(hz: 60)
        announceGuide()
    }

    /// Yeni bir sürüm ilk kez açılınca Karamel rehberi haber verir
    private func announceGuide() {
        let key = "guideAnnouncedVersion"
        let v = SystemWatch.version
        guard UserDefaults.standard.string(forKey: key) != v else { return }
        UserDefaults.standard.set(v, forKey: key)
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, !hidden else { return }
            dog.say("Neler yapabildiğim 🐶 menüsünde, ✨ bölümünde!", for: 7)
            dog.onBark?(.double)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if hidden { dog.needs.catchUp(elapsed: CACurrentMediaTime() - hiddenAt) }
        dog.needs.save(to: .standard)
        dog.learning.save(to: .standard)
        dog.diary.save(to: .standard)
        dog.treasures.save(to: .standard)
        badges.save(to: .standard)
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
        cleanItem = menu.addItem(withTitle: "", action: nil, keyEquivalent: "")
        mealItem = menu.addItem(withTitle: "", action: nil, keyEquivalent: "")
        trickItem = menu.addItem(withTitle: "", action: nil, keyEquivalent: "")
        birthdayItem = menu.addItem(withTitle: "", action: nil, keyEquivalent: "")
        birthdayItem.isHidden = true
        menu.addItem(.separator())
        guideItem = menu.addItem(withTitle: "✨ Neler yapabilir?", action: nil, keyEquivalent: "")
        diaryItem = menu.addItem(withTitle: "📔 Günlük", action: nil, keyEquivalent: "")
        badgeItem = menu.addItem(withTitle: "🏅 Rozetler", action: nil, keyEquivalent: "")
        treasureItem = menu.addItem(withTitle: "🧺 Hazineler", action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        updateItem = item("", #selector(installUpdate))
        updateItem.isHidden = true
        callItem = item("", #selector(callDog))
        putToBedItem = item("", #selector(putToBed))
        _ = item("Mamayı doldur", #selector(fillBowl))
        _ = item("🛁 Banyo yaptır", #selector(giveBath))
        _ = item("🪮 Tüylerini tara", #selector(brushDog))
        _ = item("📷 Fotoğrafını çek", #selector(takePhoto))
        treatItem = item("Ödül ver", #selector(giveTreatFromMenu))
        _ = item("🙈 Saklambaç oyna", #selector(playHideAndSeek))
        focusItem = menu.addItem(withTitle: "🎯 Odak modu", action: nil, keyEquivalent: "")
        wardrobeItem = menu.addItem(withTitle: "👕 Dolap", action: nil, keyEquivalent: "")
        furnitureItem = menu.addItem(withTitle: "🛏 Yatak ve kap", action: nil, keyEquivalent: "")
        weatherItem = menu.addItem(withTitle: "🌦 Hava durumu", action: nil, keyEquivalent: "")

        let commands = NSMenu()
        for (i, c) in Command.allCases.enumerated() {
            let ci = commands.addItem(withTitle: c.title, action: #selector(commandFromMenu(_:)), keyEquivalent: "")
            ci.target = self
            ci.tag = i
        }
        commands.addItem(.separator())
        let th = commands.addItem(withTitle: "Numaralar — yapınca ödül ver, öğrensin:", action: nil, keyEquivalent: "")
        th.isEnabled = false
        for (i, _) in Trick.shows.enumerated() {
            let ti = commands.addItem(withTitle: "", action: #selector(trickFromMenu(_:)), keyEquivalent: "")
            ti.target = self
            ti.tag = i
            ti.indentationLevel = 1
            trickItems.append(ti)
        }
        menu.addItem(withTitle: "Komutlar ve numaralar", action: nil, keyEquivalent: "").submenu = commands

        let toyMenu = NSMenu()
        toyMenu.autoenablesItems = true
        for k in ToyKind.throwable {
            let ti = toyMenu.addItem(withTitle: "\(k.name) at", action: #selector(throwToyFromMenu(_:)), keyEquivalent: "")
            ti.target = self
            ti.representedObject = k.rawValue
            if k == .ball { throwItem = ti }
        }
        laserItem = toyMenu.addItem(withTitle: "🔴 Lazer noktası", action: #selector(toggleLaser), keyEquivalent: "")
        laserItem.target = self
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
        guideItem.submenu = guide.menu(guideSections())
        diaryItem.submenu = diaryMenu.menu(dog.diary, name: name, hungry: dog.needs.isHungry)
        wardrobeItem.submenu = wardrobeMenu()
        furnitureItem.submenu = furnitureMenu()
        focusItem.submenu = focusMenu()
        focusItem.title = focusEnd.map { "🎯 Odak modu — \(focusLeft($0)) dk kaldı" } ?? "🎯 Odak modu"
        badgeItem.title = "🏅 Rozetler (\(badges.count)/\(BadgeBook.all.count))"
        badgeItem.submenu = badgeMenu.menu(badges, diary: dog.diary)
        treasureItem.title = "🧺 Hazineler (\(dog.treasures.kinds)/\(TreasureBook.all.count))"
        treasureItem.submenu = treasureMenu.menu(dog.treasures, target: self, dig: #selector(digForTreasure))
        weatherItem.submenu = weatherMenu()
        weatherItem.title = weather.current.map { "🌦 Hava durumu — \($0.summary)" } ?? "🌦 Hava durumu"
        for (i, t) in Trick.shows.enumerated() where i < trickItems.count {
            let l = dog.learning.level(t)
            trickItems[i].title = "\(t.command)   " + String(repeating: "★", count: l) + String(repeating: "☆", count: Learning.maxLevel - l)
        }
        laserItem.state = dog.laserOn ? .on : .off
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
        if BedArt.style != prefs.bedStyle { BedArt.style = prefs.bedStyle; bed?.restyle() }
        if BowlArt.style != prefs.bowlStyle { BowlArt.style = prefs.bowlStyle; bowl?.restyle() }
        if !prefs.muteDuringCalls { barks.quiet = false }
        if !prefs.danceToMusic { musicStreak = 0; dog.musicChanged(false) }
        if !prefs.weatherOn, weather.current != nil { weather.clear() }
        if !prefs.muteDuringCalls, dog.meeting { dog.endMeeting() }
        applyLook()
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
        for p in [panel, bed.panel, bowl.panel, decor.panel] as [NSWindow] + toyCtls.map(\.panel) {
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
        applyLook()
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
        cleanItem.title = "🫧 Temizlik \(bar(1 - n.dirt))" + (n.dirtLevel >= 2 ? "  — banyo vakti!" : "")
        if let m = n.lastMeal {
            let f = RelativeDateTimeFormatter()
            f.locale = Locale(identifier: "tr_TR")
            f.unitsStyle = .full
            let ago = Date().timeIntervalSince(m) < 60 ? "az önce" : f.localizedString(for: m, relativeTo: Date())
            mealItem.title = "🕐 Son mama: \(ago)"
        } else {
            mealItem.title = "🕐 Son mama: henüz yok"
        }
        if Birthday.isToday(prefs.birthday) {
            birthdayItem.title = "🎂 Bugün doğum günü! (\(Birthday.age(prefs.birthday)) yaşında)"
            birthdayItem.isHidden = false
        } else {
            birthdayItem.isHidden = true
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
            if !hidden, dog.state != .held, !dog.quiet {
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
        dog.diary.save(to: .standard)
        dog.treasures.save(to: .standard)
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
        if h, dog.laserOn { dog.stopLaser() }
        applyLook()
        if h {
            laser.hide()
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
        snow.rebuild()
    }

    @objc func willSleep() {
        dog.needs.save(to: .standard)
        dog.diary.save(to: .standard)
        sleptAt = Date()
        if awaySince == nil { awaySince = Date() }
    }

    @objc func didWake() {
        activeSince = CACurrentMediaTime()   // uyku = mola
        world.refresh()
        // Mac uyurken döngü durur: geçen sürede acıkmış / sıkılmış olsun
        if let t = sleptAt {
            sleptAt = nil
            dog.needs.catchUp(elapsed: Date().timeIntervalSince(t))
        }
    }

    // MARK: - Hoş geldin

    @objc func screensSlept() { if awaySince == nil { awaySince = Date() } }

    @objc func screensWoke() {
        // kilit ekranı varsa karşılama kilit açılınca yapılır
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, !screenLocked else { return }
            greetIfBack()
        }
    }

    @objc func screenLockedNote() {
        screenLocked = true
        if awaySince == nil { awaySince = Date() }
    }

    @objc func screenUnlockedNote() {
        screenLocked = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.greetIfBack() }
    }

    /// En az bir dakika yoktuysa Karamel koşup karşılar
    private func greetIfBack() {
        lastIdle = 0   // kilitliyken birikmiş boşta kalma süresi ikinci kez karşılatmasın
        guard let since = awaySince else { return }
        awaySince = nil
        let away = Date().timeIntervalSince(since)
        guard away >= 60, !hidden else { return }
        let afterBreak = breakAskedAt != nil && (tookBreak || away >= 180)
        if afterBreak { breakAskedAt = nil; breakNth = 0; tookBreak = false }
        dog.welcome(away: away, newYear: dog.season == .winter && Holiday.isNewYearsDay(Date()), afterBreak: afterBreak)
    }

    // MARK: - Özellik rehberi

    private func guideSections() -> [FeatureGuide.Section] {
        let name = prefs.dogName
        let acc = Turkish.accusative(name)
        func say(_ text: String) -> () -> Void {
            { [weak self] in
                guard let self else { return }
                setHidden(false)
                dog.say(text, for: 4)
                dog.onBark?(.small)
            }
        }
        func show(_ f: @escaping () -> Void) -> () -> Void { { [weak self] in self?.setHidden(false); f() } }
        let throwKey = prefs.throwShortcut == .off ? "" : " Kısayol: \(prefs.throwShortcut.label)"
        let hideKey = prefs.hideShortcut == .off ? "" : " Kısayol: \(prefs.hideShortcut.label)"
        typealias F = FeatureGuide.Feature
        return [
            .init(title: "Gezinti", features: [
                F(emoji: "🐾", title: "Gezer, zıplar, tırmanır",
                  text: "Pencerelerin üstünde gezer, kenarından sarkar.\nÜstündeki pencere kapanınca ürküp zıplar.",
                  action: show { [unowned self] in callDog() }),
                F(emoji: "🤲", title: "Okşama",
                  text: "Fareyi üstünde yavaşça gezdir:\nkuyruk sallar, kalpler çıkar.",
                  action: say("Fareyi üstümde yavaşça gezdir! 💕"), tryIt: false),
                F(emoji: "🖐", title: "Kucağa alma ve tıklama",
                  text: "Tutup sürükle, bırakınca düşer (fırlatabilirsin de).\nTıklarsan havlar ya da adını söyler.",
                  action: say("Beni tutup sürükleyebilirsin!"), tryIt: false),
                F(emoji: "🏃", title: "Kovalamaca",
                  text: "Fareyi yanında hızlı hızlı salla,\nimlecin peşine düşer.",
                  action: say("İmleci yanımda hızlıca salla, yakalarım!"), tryIt: false),
            ]),
            .init(title: "Oyun", features: [
                F(emoji: "🎾", title: "Top",
                  text: "Atınca koşup getirir, havada yakalar.\(throwKey)",
                  action: show { [unowned self] in throwToy(.ball) }),
                F(emoji: "🦴", title: "Kemik",
                  text: "Kemirir, toprağa gömer, sonra hatırlayıp çıkarır.\nTümseğe tıklarsan kemik fırlar.",
                  action: show { [unowned self] in throwToy(.bone) }),
                F(emoji: "🪢", title: "Halat",
                  text: "Ağzındayken halatı fareyle tutup çek: çekiştirirsiniz!\nSert çekersen bırakabilir, hafif tutarsan o kazanır.",
                  action: show { [unowned self] in throwToy(.rope) }),
                F(emoji: "🦊", title: "Tilki",
                  text: "Ağzında taşır, ona sarılıp yatar,\ngece tilkisini yatağına götürür. Çekiştirilebilir.",
                  action: show { [unowned self] in throwToy(.fox) }),
                F(emoji: "🔴", title: "Lazer noktası",
                  text: "Kırmızı noktayı kovalar, üstüne atlar —\nama asla yakalayamaz! Oyuncaklar menüsünden aç / kapat.",
                  action: { [unowned self] in toggleLaser() }),
                F(emoji: "🙈", title: "Saklambaç",
                  text: "Bir pencerenin ya da ekran kenarının arkasına saklanır,\nyalnızca kuyruğu görünür. Kuyruğuna tıklayıp bul!",
                  action: { [unowned self] in playHideAndSeek() }),
                F(emoji: "🪙", title: "Hazine avı",
                  text: "Arada bir yeri koklayıp kazar: eski çorap, deniz kabuğu,\nşanslıysa dinozor fosili! Koleksiyon 🐶 menüsü → Hazineler.",
                  action: { [unowned self] in digForTreasure() }),
                F(emoji: "🎵", title: "Müzikle dans",
                  text: "Bilgisayardan müzik çalınca dans eder.\nGörüşmedeyken etmez.",
                  action: show { [unowned self] in dog.demoDance() }),
            ]),
            .init(title: "Eğitim", features: [
                F(emoji: "🍪", title: "Ödül ve öğrenme",
                  text: "Bir numara yaptıktan hemen sonra (10 sn) ödül verirsen\no numarayı öğrenir ve daha sık yapar.",
                  action: show { [unowned self] in giveTreat() }),
                F(emoji: "🗣", title: "Komutlar",
                  text: "Otur, Yat, Gel, Bekle — 🐶 menüsü → Komutlar ve numaralar.",
                  action: show { [unowned self] in dog.command(.sit) }),
                F(emoji: "✋", title: "Gösteri numaraları",
                  text: "Beşlik çak, yuvarlan, ölü taklidi, arka ayaklarına kalk, selam ver.\nİlk başta şaşırabilir; yapınca ödül ver, her seferinde yapsın.\nBeşlikte havadaki patisine tıkla!",
                  action: show { [unowned self] in dog.perform(.highFive) }),
            ]),
            .init(title: "Bakım", features: [
                F(emoji: "🍖", title: "Mama",
                  text: "Acıkınca kabına gider. Kaba tıklayınca dolar,\ndolu kap birkaç öğün yeter.",
                  action: show { [unowned self] in fillBowl() }),
                F(emoji: "🛏", title: "Yatak",
                  text: "Gece kendi yatar, sabah gerinerek kalkar.\nTutup yatağına bırakırsan orada kalır.",
                  action: show { [unowned self] in putToBed() }),
                F(emoji: "👋", title: "Hoş geldin",
                  text: "Ekran kilidini açınca ya da uzun aradan sonra\nkoşup seni karşılar.",
                  action: show { [unowned self] in dog.welcome(away: 20 * 60) }),
                F(emoji: "🛁", title: "Banyo ve tarama",
                  text: "Kazdıkça ve zamanla tozlanır, lekelenir.\nBanyo: köpük, silkelenme, mis gibi! Tarayınca da parlar.",
                  action: show { [unowned self] in giveBath() }),
                F(emoji: "🎯", title: "Odak modu",
                  text: "15 / 25 / 50 dakika: \(name) sessizce uyur, havlamaz, mola hatırlatmaz.\nSüre bitince uyanıp mola ister.",
                  action: show { [unowned self] in startFocus(minutes: 15) }),
                F(emoji: "☕", title: "Mola arkadaşı",
                  text: "Uzun süre ara vermeden çalışınca gerinir, esner, mola ister.\nMola verip dönünce sevinir. Süresi Ayarlar'da.",
                  action: show { [unowned self] in dog.remindBreak() }),
                F(emoji: "🔔", title: "Bildirimler",
                  text: "Bildirim gelince havlayıp haber verir.",
                  action: say("Bildirim gelince haber veririm!"), tryIt: false),
                F(emoji: "🤫", title: "Toplantı modu",
                  text: "Kamera ya da mikrofon açılınca kenara çekilip sessizce yatar:\nhavlamaz, mola hatırlatmaz. Görüşme bitince kalkar.",
                  action: say("Görüşmedeyken sessizce kenarda beklerim 🤫"), tryIt: false),
            ]),
            .init(title: "Diğer", features: [
                F(emoji: "📷", title: "Fotoğraf",
                  text: "\(Turkish.genitive(name)) o anki hâlini kaydeder (Resimler › petos)\nve panoya kopyalar: mesaja yapıştırabilirsin.",
                  action: { [unowned self] in takePhoto() }),
                F(emoji: "🏅", title: "Rozetler",
                  text: "İlk ödül, yüz oyun, 7 gün üst üste mola, saklambaç dedektifi…\nYeni rozet kazanınca \(name) haber verir. 🐶 menüsü → Rozetler.",
                  action: say("Rozetlerim 🐶 menüsünde! 🏅"), tryIt: false),
                F(emoji: "📔", title: "Günlük",
                  text: "Gün içinde neler yaptığınızı yazar: oyun, mama, uyku, mola…\n🐶 menüsü → Günlük. Son iki hafta saklanır.",
                  action: show { [unowned self] in
                      dog.say(Diary.note(dog.diary.log(), hour: Calendar.current.component(.hour, from: Date()),
                                         hungry: dog.needs.isHungry), for: 4)
                      dog.onBark?(.small)
                  }),
                F(emoji: "👕", title: "Dolap",
                  text: "Kazak, tişört, yağmurluk, pelerin; tasma, bandana, papyon, gözlük.\n🐶 menüsü → Dolap. Fotoğraflarda da görünür.",
                  action: { [unowned self] in openSettings() }),
                F(emoji: "🛏", title: "Yatak ve kap",
                  text: "Yatağın ve kabın rengi, minder deseni (puantiyeli, çizgili, kemikli),\nyatağına adı yazılır. 🐶 menüsü → Yatak ve kap.",
                  action: { [unowned self] in openSettings() }),
                F(emoji: "🌦", title: "Hava durumu",
                  text: "Şehrini seç: yağmurda yağmurluk, karda kazak giyer,\nsıcakta dili dışarıda soluyor, gök gürleyince yatağına kaçar.",
                  action: { [unowned self] in prefs.hasWeatherPlace ? toggleWeather() : chooseCity() }),
                F(emoji: "🎃", title: "Mevsim süsleri",
                  text: "Yılbaşı: şapka, ağaç, kar · Cadılar Bayramı: cadı şapkası, kabak\nBahar: çiçekler · Yaz: güneş gözlüğü. Ayarlar'dan seçilir.",
                  action: { [unowned self] in openSettings() }, tryIt: false),
                F(emoji: "🎂", title: "Doğum günü",
                  text: "Doğum gününde parti şapkası, pasta, konfeti ve özel dans!\nTarihi Ayarlar'dan değiştirebilirsin.",
                  action: { [unowned self] in birthdayDemo() }),
                F(emoji: "🙈", title: "Gizle / göster",
                  text: "🐶 menüsünden \(acc) gizleyebilirsin.\(hideKey)\nTam ekran uygulamalarda kendiliğinden gizlenir.",
                  action: say("Gizlenirsem 🐶 menüsünden geri çağır!"), tryIt: false),
                F(emoji: "⬆️", title: "Güncellemeler",
                  text: "Yeni sürüm çıkınca menünün üstünde görünür,\ntek tıkla kurulur.",
                  action: say("Yeni sürüm çıkınca haber veririm!"), tryIt: false),
            ]),
        ]
    }

    // MARK: - Mevsim süsleri, dolap, doğum günü

    var isBirthday: Bool { Birthday.isToday(prefs.birthday) || CACurrentMediaTime() < birthdayDemoUntil }

    /// Karamel'in üstündekiler ve yatağın yanındaki süs: mevsime, doğum gününe ve dolaba göre
    private func applyLook() {
        let season = prefs.holidayMode.season()
        let party = isBirthday
        dog.season = season
        var look = Look(neck: prefs.neckItem, color: prefs.wearColor, eyes: prefs.eyewear,
                        cloth: prefs.cloth, clothColor: prefs.clothColor)
        look.hat = party ? .party : season?.hat
        if look.eyes == .none, season == .summer { look.eyes = .sun }   // yazın güneş gözlüğü
        // gerçek hava: yağmurda yağmurluk, karda / soğukta kazak (seçilen kıyafet rengiyle)
        if prefs.weatherDress, let w = weather.current {
            if w.sky.wet { look.cloth = .raincoat } else if w.sky == .snow || w.cold { look.cloth = .sweater }
        }
        dog.look = look
        var kind: DecorKind?
        switch season {
        case .winter: kind = .tree
        case .halloween: kind = .pumpkin
        case .spring: kind = .flowers
        case .summer, nil: kind = nil
        }
        if party { kind = .cake }
        decor.show(bed.visible && !hidden ? kind : nil)
        if decor.shown { decor.place(nextTo: bed.panel.frame) }
        var precip: Precip? = season == .winter && prefs.snow ? .snow : nil
        if prefs.weatherFx, let w = weather.current {
            if w.sky.wet { precip = .rain } else if w.sky == .snow { precip = .snow }
        }
        snow.show(hidden ? nil : precip)
    }

    /// Karamel'in bulunduğu ekran
    private func dogScreen() -> NSScreen? {
        let c = dog.center
        let p = NSPoint(x: c.x, y: world.primaryHeight - c.y)
        return NSScreen.screens.first { $0.frame.contains(p) } ?? NSScreen.main
    }

    /// Konfeti, özel dans, yaşını söyler
    private func celebrateBirthday() {
        setHidden(false)
        applyLook()
        if let s = dogScreen() { confetti.burst(on: s) }
        dog.diary.add(\.parties)
        dog.celebrateBirthday(age: Birthday.age(prefs.birthday))
        barks.play(.double)
    }

    /// Menüden "dene": bir buçuk dakikalığına doğum günü
    @objc func birthdayDemo() {
        birthdayDemoUntil = CACurrentMediaTime() + 90
        celebrateBirthday()
    }

    /// Yılda bir kez, doğum günü sabahı (ilk fırsatta) kutlar
    private func checkBirthday(idle: Double) {
        guard Birthday.isToday(prefs.birthday), !hidden, idle < 30, !dog.isNight, !dog.quiet, dog.goal == nil,
              [.idle, .walking, .sitting, .petted, .sleeping, .inBed, .lying].contains(dog.state) else { return }
        let year = Calendar.current.component(.year, from: Date())
        guard UserDefaults.standard.integer(forKey: "birthdayCelebrated") != year else { return }
        UserDefaults.standard.set(year, forKey: "birthdayCelebrated")
        celebrateBirthday()
    }

    private func wardrobeMenu() -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        func header(_ t: String) {
            let h = m.addItem(withTitle: t, action: nil, keyEquivalent: "")
            h.isEnabled = false
        }
        func choice(_ title: String, on: Bool, _ sel: Selector, _ tag: Int) {
            let i = m.addItem(withTitle: title, action: sel, keyEquivalent: "")
            i.target = self
            i.tag = tag
            i.state = on ? .on : .off
            i.indentationLevel = 1
        }
        header("Üstünde")
        for (i, k) in Cloth.allCases.enumerated() { choice(k.label, on: prefs.cloth == k, #selector(setCloth(_:)), i) }
        header("Kıyafet rengi")
        for (i, c) in WearColor.allCases.enumerated() {
            choice("\(c.swatch) \(c.label)", on: prefs.clothColor == c, #selector(setClothColor(_:)), i)
        }
        header("Boynunda")
        for (i, n) in NeckItem.allCases.enumerated() { choice(n.label, on: prefs.neckItem == n, #selector(setNeck(_:)), i) }
        header("Boyun aksesuarı rengi")
        for (i, c) in WearColor.allCases.enumerated() {
            choice("\(c.swatch) \(c.label)", on: prefs.wearColor == c, #selector(setWearColor(_:)), i)
        }
        header("Gözlük")
        for (i, e) in Eyewear.allCases.enumerated() { choice(e.label, on: prefs.eyewear == e, #selector(setEyewear(_:)), i) }
        m.addItem(.separator())
        let s = m.addItem(withTitle: "Önizlemeyle seç…", action: #selector(openSettings), keyEquivalent: "")
        s.target = self
        return m
    }

    @objc func setNeck(_ sender: NSMenuItem) {
        guard NeckItem.allCases.indices.contains(sender.tag) else { return }
        prefs.neckItem = NeckItem.allCases[sender.tag]
        admireLook()
    }

    @objc func setWearColor(_ sender: NSMenuItem) {
        guard WearColor.allCases.indices.contains(sender.tag) else { return }
        prefs.wearColor = WearColor.allCases[sender.tag]
        if prefs.neckItem == .none { prefs.neckItem = .collar }
        admireLook()
    }

    @objc func setCloth(_ sender: NSMenuItem) {
        guard Cloth.allCases.indices.contains(sender.tag) else { return }
        prefs.cloth = Cloth.allCases[sender.tag]
        admireLook()
    }

    @objc func setClothColor(_ sender: NSMenuItem) {
        guard WearColor.allCases.indices.contains(sender.tag) else { return }
        prefs.clothColor = WearColor.allCases[sender.tag]
        if prefs.cloth == .none { prefs.cloth = .sweater }   // üstünde bir şey yoksa kazak giyer; varsa yalnızca rengi değişir
        admireLook()
    }

    @objc func setEyewear(_ sender: NSMenuItem) {
        guard Eyewear.allCases.indices.contains(sender.tag) else { return }
        prefs.eyewear = Eyewear.allCases[sender.tag]
        admireLook()
    }

    /// Yeni aksesuarı beğenir
    private func admireLook() {
        setHidden(false)
        guard dog.state != .held else { return }
        let none = prefs.neckItem == .none && prefs.eyewear == .none && prefs.cloth == .none
        let line: String
        switch prefs.cloth {
        case .cape: line = ["Süper Karamel geldi! 🦸", "Uçabilirim sanki!"].randomElement()!
        case .raincoat: line = "Yağmur yağsın, ıslanmam! ☔"
        case .sweater: line = ["Sıcacık oldum!", "Kazağım çok yumuşak!"].randomElement()!
        default: line = ["Yakıştı mı?", "Çok şık oldum!", "Bayıldım! 🐶"].randomElement()!
        }
        if !none { dog.diary.add(\.dressups) }
        dog.say(none ? "Böyle de yakışıklıyım!" : line, for: 2)
        dog.onBark?(.small)
    }

    // MARK: - Banyo, saklambaç, odak, rozetler, yatak ve kap

    @objc func giveBath() { setHidden(false); dog.startGroom(.bath) }
    @objc func brushDog() { setHidden(false); dog.startGroom(.brush) }

    @objc func playHideAndSeek() {
        setHidden(false)
        if focusEnd != nil { dog.say("Şşş... önce odak 🤫", for: 2); return }
        world.refresh()
        dog.startHide()
    }

    private func focusLeft(_ end: Date) -> Int { max(1, Int(ceil(end.timeIntervalSinceNow / 60))) }

    private func focusMenu() -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        if let end = focusEnd {
            let h = m.addItem(withTitle: "\(focusLeft(end)) dakika kaldı — \(prefs.dogName) uyuyor 💤", action: nil, keyEquivalent: "")
            h.isEnabled = false
            let i = m.addItem(withTitle: "Odak modunu bitir", action: #selector(stopFocus), keyEquivalent: "")
            i.target = self
        } else {
            let h = m.addItem(withTitle: "\(prefs.dogName) uyur, havlamaz, mola hatırlatmaz:", action: nil, keyEquivalent: "")
            h.isEnabled = false
            for (title, min) in [("15 dakika", 15), ("25 dakika", 25), ("50 dakika", 50)] {
                let i = m.addItem(withTitle: title, action: #selector(startFocusFromMenu(_:)), keyEquivalent: "")
                i.target = self
                i.tag = min
                i.indentationLevel = 1
            }
        }
        return m
    }

    @objc func startFocusFromMenu(_ sender: NSMenuItem) { startFocus(minutes: Double(sender.tag)) }

    func startFocus(minutes: Double) {
        setHidden(false)
        focusMinutes = Int(minutes.rounded())
        focusStart = Date()
        focusEnd = Date().addingTimeInterval(minutes * 60)
        dog.startFocus()
        statusItem.button?.title = "🐶 🎯\(focusLeft(focusEnd!))"
        updateMenu()
    }

    @objc func stopFocus() { finishFocus(completed: false) }

    private func finishFocus(completed: Bool) {
        guard focusEnd != nil else { return }
        focusEnd = nil
        statusItem.button?.title = "🐶"
        let spent = Int(Date().timeIntervalSince(focusStart) / 60)
        setHidden(false)
        dog.endFocus(completed: completed, minutes: completed ? focusMinutes : spent)
        if completed {
            // mola isteği: mola verip dönünce sevinir
            breakAskedAt = CACurrentMediaTime()
            activeSince = CACurrentMediaTime()
            lastReminder = CACurrentMediaTime()
        }
        updateMenu()
    }

    /// Yeni rozet var mı: Karamel müsaitse duyurur
    private func checkBadges() {
        let new = badges.check(dog.diary)
        if !new.isEmpty {
            badges.save(to: .standard)
            pendingBadges += new
        }
        guard !pendingBadges.isEmpty, !hidden, focusEnd == nil, !dog.quiet, dog.speech == nil,
              ![.held, .airborne, .climbing, .hiding, .grooming].contains(dog.state) else { return }
        dog.say(Badges.announcement(pendingBadges), for: 4)
        dog.onBark?(.double)
        for i in 0..<5 { dog.hearts.append(Heart(dx: CGFloat(i - 2) * 10, age: 0)) }
        pendingBadges = []
    }

    private func furnitureMenu() -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        func header(_ t: String) {
            let h = m.addItem(withTitle: t, action: nil, keyEquivalent: "")
            h.isEnabled = false
        }
        func choice(_ title: String, on: Bool, _ sel: Selector, _ tag: Int) {
            let i = m.addItem(withTitle: title, action: sel, keyEquivalent: "")
            i.target = self
            i.tag = tag
            i.state = on ? .on : .off
            i.indentationLevel = 1
        }
        header("Yatağın rengi")
        for (i, c) in WearColor.allCases.enumerated() { choice("\(c.swatch) \(c.label)", on: prefs.bedColor == c, #selector(setBedColor(_:)), i) }
        header("Minder")
        for (i, p) in CushionPattern.allCases.enumerated() { choice(p.label, on: prefs.bedPattern == p, #selector(setBedPattern(_:)), i) }
        let n = m.addItem(withTitle: "Adı yatağında yazsın", action: #selector(toggleBedName), keyEquivalent: "")
        n.target = self
        n.state = prefs.bedName ? .on : .off
        header("Kabın rengi")
        for (i, c) in WearColor.allCases.enumerated() { choice("\(c.swatch) \(c.label)", on: prefs.bowlColor == c, #selector(setBowlColor(_:)), i) }
        header("Kabın resmi")
        for (i, k) in BowlMark.allCases.enumerated() { choice(k.label, on: prefs.bowlMark == k, #selector(setBowlMark(_:)), i) }
        m.addItem(.separator())
        let s = m.addItem(withTitle: "Önizlemeyle seç…", action: #selector(openSettings), keyEquivalent: "")
        s.target = self
        return m
    }

    /// Yatağı / kabı görünür yapar, Karamel beğenir
    private func admireFurniture(bed showBed: Bool) {
        setHidden(false)
        if showBed, !bed.visible { toggleBed() }
        if !showBed, !bowl.visible { toggleBowl() }
        guard ![.held, .hiding].contains(dog.state) else { return }
        dog.say(showBed ? ["Yeni yatağım çok güzel! 🛏", "Hemen yatıp deneyeyim!"].randomElement()!
                        : ["Kabım çok şık oldu! 🍖", "Mama daha lezzetli olur bunda!"].randomElement()!, for: 2.2)
        dog.onBark?(.small)
    }

    @objc func setBedColor(_ sender: NSMenuItem) {
        guard WearColor.allCases.indices.contains(sender.tag) else { return }
        prefs.bedColor = WearColor.allCases[sender.tag]
        admireFurniture(bed: true)
    }

    @objc func setBedPattern(_ sender: NSMenuItem) {
        guard CushionPattern.allCases.indices.contains(sender.tag) else { return }
        prefs.bedPattern = CushionPattern.allCases[sender.tag]
        admireFurniture(bed: true)
    }

    @objc func toggleBedName() {
        prefs.bedName.toggle()
        admireFurniture(bed: true)
    }

    @objc func setBowlColor(_ sender: NSMenuItem) {
        guard WearColor.allCases.indices.contains(sender.tag) else { return }
        prefs.bowlColor = WearColor.allCases[sender.tag]
        admireFurniture(bed: false)
    }

    @objc func setBowlMark(_ sender: NSMenuItem) {
        guard BowlMark.allCases.indices.contains(sender.tag) else { return }
        prefs.bowlMark = BowlMark.allCases[sender.tag]
        admireFurniture(bed: false)
    }

    // MARK: - Numaralar, hazine, görüşme, hava durumu

    @objc func trickFromMenu(_ sender: NSMenuItem) {
        guard Trick.shows.indices.contains(sender.tag) else { return }
        setHidden(false)
        if focusEnd != nil { dog.say("Şşş... önce odak 🤫", for: 2); return }
        dog.perform(Trick.shows[sender.tag])
    }

    @objc func digForTreasure() {
        setHidden(false)
        dog.startTreasureDig(fromMenu: true)
    }

    /// Kamera / mikrofon: iki denetim (5-10 sn) art arda açıksa görüşme başlar, üç denetim kapalıysa biter
    private func checkMeeting(inCall: Bool) {
        let on = prefs.muteDuringCalls && inCall
        meetingStreak = on ? meetingStreak + 1 : 0
        meetingOff = on ? 0 : meetingOff + 1
        if !dog.meeting, meetingStreak >= 2, !hidden { dog.startMeeting() }
        if dog.meeting, meetingOff >= 3 || !prefs.muteDuringCalls { dog.endMeeting() }
    }

    private func weatherMenu() -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        let status: String
        if !prefs.weatherOn {
            status = "Kapalı — açınca \(prefs.dogName) gerçek havaya göre davranır"
        } else if let w = weather.current {
            status = "\(prefs.weatherPlace): \(w.summary)"
        } else {
            status = "\(prefs.weatherPlace): hava soruluyor…"
        }
        let h = m.addItem(withTitle: status, action: nil, keyEquivalent: "")
        h.isEnabled = false
        func toggle(_ title: String, _ on: Bool, _ sel: Selector, enabled: Bool = true) {
            let i = m.addItem(withTitle: title, action: sel, keyEquivalent: "")
            i.target = self
            i.state = on ? .on : .off
            i.isEnabled = enabled
        }
        toggle("Gerçek havayı takip et", prefs.weatherOn, #selector(toggleWeather))
        let c = m.addItem(withTitle: prefs.hasWeatherPlace ? "Şehri değiştir… (\(prefs.weatherPlace))" : "Şehir seç…",
                          action: #selector(chooseCity), keyEquivalent: "")
        c.target = self
        m.addItem(.separator())
        toggle("Havaya göre giyinsin", prefs.weatherDress, #selector(toggleWeatherDress), enabled: prefs.weatherOn)
        toggle("Yağmur ve kar masaüstüne de yağsın", prefs.weatherFx, #selector(toggleWeatherFx), enabled: prefs.weatherOn)
        return m
    }

    @objc func toggleWeather() {
        guard prefs.hasWeatherPlace else { chooseCity(); return }
        weatherAnnounce = !prefs.weatherOn
        prefs.weatherOn.toggle()
        if prefs.weatherOn { weather.refresh(lat: prefs.weatherLat, lon: prefs.weatherLon, force: true) }
    }

    @objc func toggleWeatherDress() { prefs.weatherDress.toggle() }
    @objc func toggleWeatherFx() { prefs.weatherFx.toggle() }

    /// Şehir sor, ara, birden çok sonuç varsa seçtir
    @objc func chooseCity() {
        let a = NSAlert()
        a.messageText = "\(prefs.dogName) hangi şehirde?"
        a.informativeText = "Gerçek hava durumu için şehrin adı ve koordinatları Open-Meteo'ya gönderilir. Başka bir bilgi gönderilmez."
        let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        f.placeholderString = "ör. İstanbul"
        f.stringValue = prefs.weatherPlace.components(separatedBy: ",").first ?? ""
        a.accessoryView = f
        a.addButton(withTitle: "Ara")
        a.addButton(withTitle: "Vazgeç")
        NSApp.activate(ignoringOtherApps: true)
        a.window.initialFirstResponder = f
        guard a.runModal() == .alertFirstButtonReturn else { return }
        let q = f.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        weather.search(q) { [weak self] places in
            guard let self else { return }
            guard let places else { alert("Bağlanılamadı", "İnternet bağlantını kontrol edip yeniden dene."); return }
            guard !places.isEmpty else { alert("Bulunamadı", "“\(q)” adında bir yer bulunamadı. Başka bir yazımla dene."); return }
            guard let p = places.count == 1 ? places[0] : pickPlace(places) else { return }
            prefs.weatherPlace = p.title
            prefs.weatherLat = p.lat
            prefs.weatherLon = p.lon
            weatherAnnounce = true
            prefs.weatherOn = true
            weather.refresh(lat: p.lat, lon: p.lon, force: true)
        }
    }

    private func pickPlace(_ places: [Place]) -> Place? {
        let a = NSAlert()
        a.messageText = "Hangisi?"
        let pop = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 320, height: 26), pullsDown: false)
        for p in places { pop.menu?.addItem(NSMenuItem(title: p.title, action: nil, keyEquivalent: "")) }
        a.accessoryView = pop
        a.addButton(withTitle: "Seç")
        a.addButton(withTitle: "Vazgeç")
        NSApp.activate(ignoringOtherApps: true)
        guard a.runModal() == .alertFirstButtonReturn, places.indices.contains(pop.indexOfSelectedItem) else { return nil }
        return places[pop.indexOfSelectedItem]
    }

    /// Yeni hava geldi: önce giydir, sonra Karamel söylesin
    private func weatherUpdated(from old: WeatherNow?, to new: WeatherNow?) {
        applyLook()
        let dressed = prefs.weatherDress && (new.map { $0.sky.wet || $0.sky == .snow || $0.cold } ?? false)
        if !hidden { dog.weatherChanged(from: old, to: new, dressed: dressed, announce: weatherAnnounce) } else { dog.weather = new }
        weatherAnnounce = false
    }

    // MARK: - Lazer

    @objc func toggleLaser() {
        setHidden(false)
        if dog.laserOn { dog.stopLaser() } else { dog.startLaser() }
        updateMenu()
    }

    // MARK: - Fotoğraf

    @objc func takePhoto() {
        setHidden(false)
        let ph = world.primaryHeight
        let bedR = dog.state == .inBed && bed.visible ? bed.rectCG(primaryHeight: ph) : nil
        let bowlR = dog.state == .eating && bowl.visible
            ? (bowl.rectCG(primaryHeight: ph), BowlArt.image(bowl.food)) : nil
        let img = Photo.render(dog: dog, name: prefs.dogName, bed: bedR, bowl: bowlR, decor: decor.kind, snow: snow.shown)
        do {
            let url = try Photo.save(img, name: prefs.dogName)
            dog.diary.add(\.photos)
            NSWorkspace.shared.activateFileViewerSelecting([url])
            dog.say(["Peynir! 📸", "Güzel çıktım mı? 📸"].randomElement()!, for: 2.4)
            dog.onBark?(.small)
        } catch {
            alert("Fotoğraf kaydedilemedi", error.localizedDescription)
        }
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
        let mic = SystemWatch.microphoneInUse()
        let inCall = mic || (prefs.muteDuringCalls && SystemWatch.cameraInUse())
        barks.quiet = prefs.muteDuringCalls && inCall
        checkMeeting(inCall: inCall)
        if prefs.weatherOn, prefs.hasWeatherPlace { weather.refresh(lat: prefs.weatherLat, lon: prefs.weatherLon) }
        autoCheckForUpdates(now)
        applyLook()   // gün değişince süsler kendiliğinden gelir / gider
        checkBirthday(idle: idle)

        // mola: hatırlatmadan sonra en az 3 dakika ara verdiyse dönünce sevinir
        if let asked = breakAskedAt {
            if idle >= 180 { tookBreak = true }
            if !tookBreak, now - asked > 3600 { breakAskedAt = nil; breakNth = 0 }
        }
        if tookBreak, idle < 5, awaySince == nil, !screenLocked {
            tookBreak = false
            breakAskedAt = nil
            breakNth = 0
            dog.welcome(away: lastIdle, afterBreak: true)
        } else if lastIdle > 10 * 60, idle < 5, awaySince == nil, !screenLocked {
            // uzun süre dokunulmadıysa (kilitlemeden) dönüşte de karşılar
            dog.welcome(away: lastIdle)
        }
        lastIdle = idle

        // müzik: iki denetim art arda (5-10 sn) çalıyorsa dans eder; görüşmedeyken etmez
        var playing = false
        if prefs.danceToMusic, !inCall {
            playing = SystemWatch.otherAppsPlayingAudio()
                ?? (SystemWatch.outputDeviceRunning() && now - barks.lastPlayed > 4)
        }
        musicStreak = playing ? musicStreak + 1 : 0
        let musicOn = musicStreak >= 2
        if musicOn != dog.musicOn { dog.musicChanged(musicOn) }

        checkBadges()
        if let end = focusEnd {
            statusItem.button?.title = "🐶 🎯\(focusLeft(end))"
            return   // odaklanırken mola hatırlatılmaz
        }
        let title = dog.meeting ? "🐶 🤫" : "🐶"
        if statusItem.button?.title != title { statusItem.button?.title = title }
        guard prefs.breakReminders, !dog.meeting else { return }   // görüşmede mola hatırlatılmaz
        if now - activeSince > Double(prefs.breakMinutes) * 60, now - lastReminder > 15 * 60, !hidden {
            lastReminder = now
            if breakAskedAt == nil { breakAskedAt = now }
            dog.remindBreak(nth: breakNth)
            breakNth += 1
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
        if saveClock >= 30 {
            saveClock = 0
            dog.needs.save(to: .standard)
            dog.diary.save(to: .standard)
            dog.treasures.save(to: .standard)
        }

        if let end = focusEnd, Date() >= end { finishFocus(completed: true) }
        dog.trackMouse(mouse, buttons: buttons, dt: dt)
        for t in toys { t.update(dt) }
        dog.update(dt)
        for c in toyCtls { c.sync() }
        if decor.shown { decor.place(nextTo: bed.panel.frame) }
        if dog.laserOn {
            let lp = dog.laserPoint
            laser.show(at: NSPoint(x: lp.x, y: world.primaryHeight - lp.y))
        } else {
            laser.hide()
        }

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
        // saklanırken yalnızca görünen kuyruğu tıklanır
        let behind = dog.hideCover?.contains(mouse) ?? false
        let hit = ((dog.hitBox.contains(mouse) && !behind) || onToy) && !NSEvent.modifierFlags.contains(.command)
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
