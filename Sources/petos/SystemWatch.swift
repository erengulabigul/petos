import AppKit
import CoreAudio

/// Sistem durumu: mikrofon kullanımda mı (görüşme), uygulama hangi klasörden çalışıyor
enum SystemWatch {
    /// Varsayılan mikrofonu herhangi bir uygulama kullanıyor mu. İzin gerektirmez, ses kaydı yapmaz.
    static func microphoneInUse() -> Bool {
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &device) == noErr,
              device != 0 else { return false }
        var running: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        addr.mSelector = kAudioDevicePropertyDeviceIsRunningSomewhere
        guard AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &running) == noErr else { return false }
        return running != 0
    }

    /// Uygulamalar klasöründen mi çalışıyor (DMG'den ya da İndirilenler'den değil)
    static var runningFromApplications: Bool {
        let path = Bundle.main.bundleURL.resolvingSymlinksInPath().path
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path.hasPrefix("/Applications/") || path.hasPrefix(home + "/Applications/")
    }

    static var version: String {
        guard Bundle.main.bundleIdentifier == "com.petos.app" else { return "geliştirme sürümü" }
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return b.map { $0 == v ? v : "\(v) (\($0))" } ?? v
    }
}
