import AppKit

/// Bir günün özeti
struct DayLog: Codable, Equatable {
    var plays = 0       // oyuncak getirme, çekiştirme, lazer, kovalamaca
    var meals = 0
    var treats = 0
    var pets = 0        // okşanma
    var sleep = 0.0     // saniye
    var tricks = 0
    var commands = 0
    var dances = 0
    var greets = 0
    var breaks = 0      // hatırlatmadan sonra verilen molalar
    var photos = 0
    var learned = 0
    var focus = 0       // tamamlanan odak oturumları
    var focusMinutes = 0
    var found = 0       // saklambaçta bulundu
    var hides = 0       // saklambaçta saklandı
    var baths = 0
    var brushes = 0
    var dressups = 0    // dolaptan bir şey giydi
    var parties = 0     // doğum günü kutlaması
    var shows = 0       // komutla yaptığı gösteri numaraları
    var highFives = 0
    var treasures = 0   // kazıp bulduğu hazineler
    var newTreasures = 0   // ilk kez bulduğu hazineler (toplamı = koleksiyondaki çeşit)
    var meetings = 0    // görüşmede sessizce bekledi
    var catHisses = 0   // Reçel tısladı
    var catPets = 0     // Reçel sevildi
    var catMeals = 0    // Reçel mama yedi
    var catBrushes = 0  // Reçel tarandı
    var catTreats = 0   // Reçel'e balık ödülü
    var catBedSteals = 0   // Reçel Karamel'in yatağına kuruldu

    var isEmpty: Bool { self == DayLog() || (self == DayLog(sleep: sleep) && sleep < 60) }

    /// Bütün sayıların adları ve yolları (toplama ve okuma için)
    static let counters: [(String, WritableKeyPath<DayLog, Int>)] = [
        ("plays", \.plays), ("meals", \.meals), ("treats", \.treats), ("pets", \.pets), ("tricks", \.tricks),
        ("commands", \.commands), ("dances", \.dances), ("greets", \.greets), ("breaks", \.breaks),
        ("photos", \.photos), ("learned", \.learned), ("focus", \.focus), ("focusMinutes", \.focusMinutes),
        ("found", \.found), ("hides", \.hides), ("baths", \.baths), ("brushes", \.brushes),
        ("dressups", \.dressups), ("parties", \.parties), ("shows", \.shows), ("highFives", \.highFives),
        ("treasures", \.treasures), ("newTreasures", \.newTreasures), ("meetings", \.meetings),
        ("catHisses", \.catHisses), ("catPets", \.catPets), ("catMeals", \.catMeals),
        ("catBrushes", \.catBrushes), ("catTreats", \.catTreats), ("catBedSteals", \.catBedSteals),
    ]

    static func + (a: DayLog, b: DayLog) -> DayLog {
        var r = a
        for (_, kp) in counters { r[keyPath: kp] += b[keyPath: kp] }
        r.sleep += b.sleep
        return r
    }
}

extension DayLog {
    /// Eski sürümlerin kayıtlarında yeni alanlar yok: eksikler 0 sayılır
    init(from decoder: Decoder) throws {
        let d = try decoder.singleValueContainer().decode([String: Double].self)
        self.init()
        for (name, kp) in DayLog.counters { self[keyPath: kp] = Int(d[name] ?? 0) }
        sleep = d["sleep"] ?? 0
    }
}

/// Karamel'in günlüğü: son iki haftanın her günü için sayılar. UserDefaults'ta JSON olarak saklanır.
struct Diary: Equatable {
    static let keepDays = 14
    var days: [String: DayLog] = [:]
    /// Baştan beri toplam (rozetler için; günler silinse de kalır)
    var totals = DayLog()

    static func key(_ d: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    func log(on d: Date = Date()) -> DayLog { days[Diary.key(d)] ?? DayLog() }

    mutating func add(_ kp: WritableKeyPath<DayLog, Int>, _ n: Int = 1, on d: Date = Date()) {
        let k = Diary.key(d)
        var l = days[k] ?? DayLog()
        l[keyPath: kp] += n
        days[k] = l
        totals[keyPath: kp] += n
        prune(now: d)
    }

    mutating func addSleep(_ seconds: Double, on d: Date = Date()) {
        let k = Diary.key(d)
        var l = days[k] ?? DayLog()
        l.sleep += seconds
        days[k] = l
        totals.sleep += seconds
    }

    /// Kaç gün üst üste mola verildi (bugün henüz verilmediyse dünden geriye sayar)
    func breakStreak(now: Date = Date(), calendar: Calendar = .current) -> Int {
        var day = now
        if log(on: day).breaks == 0 { day = calendar.date(byAdding: .day, value: -1, to: day) ?? day }
        var n = 0
        while log(on: day).breaks > 0, n < Diary.keepDays {
            n += 1
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return n
    }

    private mutating func prune(now: Date) {
        guard days.count > Diary.keepDays else { return }
        let cutoff = Diary.key(Calendar.current.date(byAdding: .day, value: -(Diary.keepDays - 1), to: now) ?? now)
        days = days.filter { $0.key >= cutoff }
    }

    // MARK: Kayıt

    func save(to d: UserDefaults) {
        if let data = try? JSONEncoder().encode(days) { d.set(data, forKey: "diary") }
        if let data = try? JSONEncoder().encode(totals) { d.set(data, forKey: "diaryTotals") }
    }

    static func load(from d: UserDefaults) -> Diary {
        var diary = Diary()
        if let data = d.data(forKey: "diary"), let days = try? JSONDecoder().decode([String: DayLog].self, from: data) {
            diary.days = days
        }
        if let data = d.data(forKey: "diaryTotals"), let t = try? JSONDecoder().decode(DayLog.self, from: data) {
            diary.totals = t
        } else {
            // toplam henüz yok (eski sürüm): günlükteki günlerden başla
            diary.totals = diary.days.values.reduce(DayLog(), +)
        }
        return diary
    }

    // MARK: Yazı

    /// Günün satırları (boş olanlar yazılmaz)
    static func lines(_ l: DayLog) -> [String] {
        var out: [String] = []
        if l.plays > 0 { out.append("🎾 \(l.plays) kez oynadık") }
        if l.meals > 0 { out.append("🍖 \(l.meals) öğün mama yedim") }
        if l.treats > 0 { out.append("🍪 \(l.treats) ödül kazandım") }
        if l.pets > 0 { out.append("🤲 \(l.pets) kez sevildim") }
        if l.sleep >= 60 { out.append("💤 \(duration(l.sleep)) uyudum") }
        if l.tricks > 0 { out.append("⭐ \(l.tricks) numara yaptım") }
        if l.learned > 0 { out.append("🎓 \(l.learned) kez yeni bir şey öğrendim") }
        if l.commands > 0 { out.append("🗣 \(l.commands) komut dinledim") }
        if l.dances > 0 { out.append("🎵 \(l.dances) kez dans ettim") }
        if l.greets > 0 { out.append("👋 seni \(l.greets) kez karşıladım") }
        if l.breaks > 0 { out.append("☕ \(l.breaks) mola verdin") }
        if l.photos > 0 { out.append("📷 \(l.photos) fotoğrafım çekildi") }
        if l.focus > 0 { out.append("🎯 \(l.focus) kez odaklandık (\(l.focusMinutes) dk)") }
        if l.found > 0 { out.append("🙈 saklambaçta beni \(l.found) kez buldun") }
        if l.baths > 0 { out.append("🛁 banyo yaptım, mis gibiyim") }
        if l.brushes > 0 { out.append("🪮 \(l.brushes) kez tarandım") }
        if l.parties > 0 { out.append("🎂 doğum günü partim vardı!") }
        if l.shows > 0 { out.append("🎪 \(l.shows) numara gösterdim") }
        if l.highFives > 0 { out.append("✋ \(l.highFives) kez beşlik çaktık") }
        if l.treasures > 0 { out.append("🪙 kazıp \(l.treasures) hazine buldum") }
        if l.meetings > 0 { out.append("🤫 \(l.meetings) görüşmende sessizce bekledim") }
        if l.catPets > 0 { out.append("🐱 \(Cat.name)'i \(l.catPets) kez sevdin") }
        if l.catHisses > 0 { out.append("😾 \(Cat.name) bana \(l.catHisses) kez tısladı") }
        if l.catMeals > 0 { out.append("🐟 \(Cat.name) \(l.catMeals) öğün mama yedi") }
        if l.catTreats > 0 { out.append("🐠 \(Cat.name)'e \(l.catTreats) balık ödülü verdin") }
        if l.catBrushes > 0 { out.append("🪮 \(Cat.name)'i \(l.catBrushes) kez taradın") }
        if l.catBedSteals > 0 { out.append("🛏 \(Cat.name) yatağıma \(l.catBedSteals) kez kuruldu 😤") }
        return out
    }

    static func duration(_ s: Double) -> String {
        let m = Int(s / 60)
        if m < 60 { return "\(max(1, m)) dk" }
        return m % 60 == 0 ? "\(m / 60) saat" : "\(m / 60) sa \(m % 60) dk"
    }

    /// Karamel'in o gün için kısa notu. hungry: şu an aç mı (yalnızca bugün için; açken mama ister)
    static func note(_ l: DayLog, hour: Int = 12, hungry: Bool = false) -> String {
        if hungry { return l.meals == 0 ? "Karnım acıktı, mama kabım nerede? 🥺" : "Yine acıktım! 🍖" }
        if l.isEmpty { return "Sakin bir gün... Benimle oynar mısın?" }
        var parts: [String] = []
        if l.plays >= 5 { parts.append("Bugün çok oynadık, bayıldım!") } else if l.plays > 0 { parts.append("Biraz oynadık.") }
        if l.pets >= 5 { parts.append("Bol bol sevildim 💕") }
        if l.breaks > 0 { parts.append("Mola verdin, aferin sana!") }
        if l.sleep > 3 * 3600 { parts.append("Uykumu da aldım.") }
        if l.learned > 0 { parts.append("Yeni şeyler öğrendim!") }
        if parts.isEmpty { parts.append("Güzel bir gündü.") }
        return parts.prefix(2).joined(separator: " ")
    }

    /// Menü başlığı için gün adı: Bugün, Dün, 15 Aralık Salı
    static func dayTitle(_ key: String, today: Date = Date(), calendar: Calendar = .current) -> String {
        if key == Diary.key(today) { return "Bugün" }
        if let y = calendar.date(byAdding: .day, value: -1, to: today), key == Diary.key(y) { return "Dün" }
        let p = DateFormatter()
        p.locale = Locale(identifier: "en_US_POSIX")
        p.dateFormat = "yyyy-MM-dd"
        guard let d = p.date(from: key) else { return key }
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "d MMMM EEEE"
        return f.string(from: d)
    }
}

/// Günlük menüsü: bugün en üstte, önceki günler alt menüde
final class DiaryMenu: NSObject {
    @objc private func noop(_ sender: NSMenuItem) {}

    private func item(_ s: String, font: NSFont = .menuFont(ofSize: 0), color: NSColor = .labelColor) -> NSMenuItem {
        let i = NSMenuItem(title: s, action: #selector(noop(_:)), keyEquivalent: "")
        i.target = self
        i.attributedTitle = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
        return i
    }

    private func fill(_ m: NSMenu, _ l: DayLog, hour: Int, hungry: Bool = false) {
        let note = NSFont(descriptor: NSFont.menuFont(ofSize: 0).fontDescriptor.withSymbolicTraits(.italic), size: 0)
            ?? .menuFont(ofSize: 0)
        m.addItem(item("“\(Diary.note(l, hour: hour, hungry: hungry))”", font: note, color: .secondaryLabelColor))
        for line in Diary.lines(l) { m.addItem(item(line)) }
    }

    func menu(_ diary: Diary, name: String, hungry: Bool = false, now: Date = Date()) -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        let hour = Calendar.current.component(.hour, from: now)
        let header = NSMenuItem(title: "\(Turkish.genitive(name)) günlüğü — Bugün", action: nil, keyEquivalent: "")
        header.isEnabled = false
        m.addItem(header)
        fill(m, diary.log(on: now), hour: hour, hungry: hungry)
        let todayKey = Diary.key(now)
        let past = diary.days.keys.filter { $0 < todayKey }.sorted(by: >)
        let nonEmpty = past.filter { !(diary.days[$0]?.isEmpty ?? true) }
        if !nonEmpty.isEmpty {
            m.addItem(.separator())
            let sub = NSMenu()
            sub.autoenablesItems = false
            for k in nonEmpty {
                let dm = NSMenu()
                dm.autoenablesItems = false
                fill(dm, diary.days[k]!, hour: 23)
                let di = NSMenuItem(title: Diary.dayTitle(k, today: now), action: nil, keyEquivalent: "")
                di.submenu = dm
                sub.addItem(di)
            }
            let pi = NSMenuItem(title: "Önceki günler", action: nil, keyEquivalent: "")
            pi.submenu = sub
            m.addItem(pi)
        }
        return m
    }
}
