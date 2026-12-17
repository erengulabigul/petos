import AVFoundation
import QuartzCore

final class BarkPlayer {

    var enabled = true
    /// 0 … 1
    var volume: Float = 0.6
    /// Geçici olarak sessiz (ör. görüşme sırasında)
    var quiet = false

    private var sounds: [BarkKind: Data] = [:]
    private var playing: [AVAudioPlayer] = []
    /// En son ne zaman ses çaldı (müzik algılamada kendi havlamalarını saymamak için)
    private(set) var lastPlayed: Double = -100

    init() {
        for (k, s) in SoundBank.allSounds() { sounds[k] = SoundBank.wav(s) }
    }

    func play(_ kind: BarkKind) {
        guard enabled, !quiet, volume > 0, let data = sounds[kind], let p = try? AVAudioPlayer(data: data) else { return }
        playing.removeAll { !$0.isPlaying }
        p.volume = volume
        p.play()
        playing.append(p)
        lastPlayed = CACurrentMediaTime()
    }
}
