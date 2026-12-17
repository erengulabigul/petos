import Carbon

/// Uygulama öndeyken olmasa da çalışan genel kısayol (izin gerektirmez)
final class HotKey {
    private var ref: EventHotKeyRef?
    private let id: UInt32
    private static var actions: [UInt32: () -> Void] = [:]
    private static var installed = false

    /// Kısayolu kaydeder; başka bir uygulama kullanıyorsa nil döner.
    static func register(id: UInt32, keyCode: UInt32, modifiers: UInt32, action: @escaping () -> Void) -> HotKey? {
        installHandler()
        var ref: EventHotKeyRef?
        let hid = EventHotKeyID(signature: OSType(0x7065_746F), id: id)   // "peto"
        let status = RegisterEventHotKey(keyCode, modifiers, hid, GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else {
            NSLog("petos: kısayol kaydedilemedi (kod \(status))")
            return nil
        }
        actions[id] = action
        return HotKey(id: id, ref: ref)
    }

    private init(id: UInt32, ref: EventHotKeyRef) {
        self.id = id
        self.ref = ref
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        HotKey.actions[id] = nil
    }

    deinit { unregister() }

    private static func installHandler() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            DispatchQueue.main.async { HotKey.actions[hk.id]?() }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
