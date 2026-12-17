import Foundation
import WinSDK

// petos — Windows kabuğu. Gizli bir ana pencere zamanlayıcıyı, saatin yanındaki simgeyi ve menüyü yönetir;
// Karamel, Reçel ve eşyalar kendi saydam pencerelerinde yaşar (PetShell).

// Aynı anda iki kopya çalışmasın
let instanceMutex = withWide("petos.tek.kopya") { CreateMutexW(nil, true, $0) }
if GetLastError() == DWORD(ERROR_ALREADY_EXISTS) {
    messageBox("petos zaten çalışıyor. Menüsü saatin yanındaki simgede (görünmüyorsa ^ okuna tıkla).")
    exit(0)
}

// Ekran ölçeği (%125, %150 …): pikselleri kendimiz ölçekleriz, Windows bulanık büyütmesin
_ = SetProcessDPIAware()
do {
    let dc = GetDC(nil)
    uiScale = max(1, CGFloat(GetDeviceCaps(dc, LOGPIXELSX)) / 96)
    _ = ReleaseDC(nil, dc)
}

final class WinApp {
    static var shared: WinApp!
    let mainWindow: HWND
    var shell: PetShell!
    var tray: TrayIcon!
    let barks = BarkPlayer()
    var menuActions: [Int: () -> Void] = [:]
    var openMenu: PopupMenu?
    var tickMS: UINT = 0
    let taskbarCreated = withWide("TaskbarCreated") { RegisterWindowMessageW($0) }
    static let timerID: UINT_PTR = 1
    /// CI duman testi: birkaç saniye çalışıp sonucu bu dosyaya yazar ve kapanır
    var smokeFile = ProcessInfo.processInfo.environment["PETOS_SMOKE"]
    var smokeStart = 0.0
    var smokeTicks = 0

    init() {
        let cls = "petos.main"
        withWide(cls) { name in
            var wc = WNDCLASSEXW()
            wc.cbSize = UINT(MemoryLayout<WNDCLASSEXW>.size)
            wc.lpfnWndProc = { hwnd, msg, wParam, lParam in
                if let app = WinApp.shared, hwnd == app.mainWindow {
                    return app.handle(msg, wParam, lParam)
                }
                return DefWindowProcW(hwnd, msg, wParam, lParam)
            }
            wc.hInstance = hInstance
            wc.lpszClassName = name
            _ = RegisterClassExW(&wc)
        }
        mainWindow = withWide(cls) { c in
            withWide("petos") { t in
                CreateWindowExW(DWORD(WS_EX_TOOLWINDOW), c, t, DWORD(WS_POPUP), 0, 0, 0, 0, nil, nil, hInstance, nil)
            }
        }!
    }

    func start() {
        let sys = ShellSystem(
            makeWindow: { LayerWindow(clickThrough: $0) },
            cursor: cursorPoint,
            buttonDown: mouseButtonDown,
            now: Clock.now,
            playSound: { [unowned self] k in barks.play(k) },
            setSound: { [unowned self] on in barks.enabled = on },
            startAtLogin: { StartAtLogin.enabled },
            setStartAtLogin: { on in StartAtLogin.set(on) },
            showMenu: { [unowned self] in showMenu() },
            quit: { [unowned self] in quit() })
        shell = PetShell(sys: sys)
        shell.start()

        let icon = makeIcon(Sprites.image(.stand(0)))
        tray = TrayIcon(hwnd: mainWindow, icon: icon, tip: "petos — \(shell.dog.name) ve Reçel")
        tray.add()
        setTimer(16)

        let d = UserDefaults.standard
        if smokeFile != nil {
            smokeStart = Clock.now()
            shell.throwToy(.ball)
            shell.dog.say("Duman testi 🐶", for: 3)
        } else if !d.bool(forKey: "winWelcomed") {
            d.set(true, forKey: "winWelcomed")
            shell.dog.say("Hav! Merhaba! 🐶 Menüm saatin yanında", for: 5)
            tray.notify(title: "petos çalışıyor 🐶",
                        text: "Karamel ve Reçel masaüstünde. Menü için saatin yanındaki köpek simgesine tıkla (görünmüyorsa ^ okuna).")
            let ask = withWide("Windows açılınca petos da başlasın mı?\n(Sonra menüden değiştirebilirsin.)") { t in
                withWide("petos") { c in MessageBoxW(nil, t, c, UINT(MB_YESNO | MB_ICONQUESTION)) }
            }
            if ask == IDYES { StartAtLogin.set(true) }
        } else if StartAtLogin.enabled {
            // program taşındıysa başlangıç kaydı yeni yeri göstersin
            StartAtLogin.set(true)
        }
    }

    func setTimer(_ ms: UINT) {
        guard ms != tickMS else { return }
        tickMS = ms
        _ = SetTimer(mainWindow, WinApp.timerID, ms, nil)
    }

    func handle(_ msg: UINT, _ wParam: WPARAM, _ lParam: LPARAM) -> LRESULT {
        switch msg {
        case UINT(WM_TIMER):
            shell?.tick()
            if let shell { setTimer(shell.lively ? 16 : 66) }
            if let smokeFile { smokeCheck(smokeFile) }
            return 0
        case TrayIcon.callbackMessage:
            let event = UINT(lParam & 0xFFFF)
            if event == UINT(WM_LBUTTONUP) || event == UINT(WM_RBUTTONUP) { showMenu() }
            return 0
        case UINT(WM_COMMAND):
            let id = Int(wParam & 0xFFFF)
            menuActions[id]?()
            menuActions = [:]
            return 0
        case UINT(WM_DISPLAYCHANGE):
            shell?.world.refresh()
            return 0
        case UINT(WM_QUERYENDSESSION):
            shell?.save()
            return 1
        case UINT(WM_ENDSESSION):
            shell?.save()
            return 0
        default:
            if msg == taskbarCreated, tray != nil { tray.add() }   // Explorer yeniden başladı: simgeyi geri koy
            return DefWindowProcW(mainWindow, msg, wParam, lParam)
        }
    }

    func showMenu() {
        let menu = PopupMenu()
        func add(_ entries: [MenuEntry], to m: PopupMenu) {
            for e in entries {
                switch e {
                case .info(let t): m.info(t)
                case .item(let t, let checked, let action): m.item(t, checked: checked, action)
                case .separator: m.separator()
                case .submenu(let t, let sub): m.submenu(t) { add(sub, to: $0) }
                }
            }
        }
        add(shell.menu(version: appVersion), to: menu)
        menuActions = menu.actions
        openMenu = menu
        menu.show(owner: mainWindow)
    }

    private func smokeCheck(_ path: String) {
        smokeTicks += 1
        guard Clock.now() - smokeStart > 5 else { return }
        let w = shell.world
        let report = "ok ticks=\(smokeTicks) scale=\(uiScale) screens=\(w.screens.count) platforms=\(w.platforms.count) "
            + "dog=\(shell.dog.state) cat=\(shell.cat.state) menu=\(shell.menu(version: appVersion).count) "
            + "text=\(textMask("Hav! Merhaba 🐶", size: 12, bold: true, maxWidth: 200).w)\n"
        try? report.write(toFile: path, atomically: true, encoding: .utf8)
        smokeFile = nil
        quit()
    }

    func quit() {
        shell.save()
        tray.remove()
        PostQuitMessage(0)
    }
}

WinApp.shared = WinApp()
WinApp.shared.start()

var message = MSG()
while ok(GetMessageW(&message, nil, 0, 0)) {
    _ = TranslateMessage(&message)
    _ = DispatchMessageW(&message)
}
WinApp.shared.shell?.save()
_ = instanceMutex
