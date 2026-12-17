import Foundation
import WinSDK

/// Koddan üretilen havlama / miyav sesleri: WAV bellekte hazırlanır, PlaySound ile çalınır.
final class BarkPlayer {
    var enabled = true
    /// 0 … 1
    var volume: Float = 0.6 {
        didSet { if volume != oldValue { built = [:] } }
    }
    var quiet = false

    private var samples: [BarkKind: [Float]] = [:]
    private var built: [BarkKind: UnsafeMutableRawBufferPointer] = [:]

    init() {
        for (k, s) in SoundBank.allSounds() { samples[k] = s }
    }

    func play(_ kind: BarkKind) {
        guard enabled, !quiet, volume > 0 else { return }
        let buf = built[kind] ?? build(kind)
        guard let base = buf.baseAddress else { return }
        _ = PlaySoundW(base.assumingMemoryBound(to: WCHAR.self), nil, DWORD(SND_MEMORY | SND_ASYNC | SND_NODEFAULT))
    }

    /// Ses verisi çalarken bellekte kalmalı: eski tamponlar bırakılmaz (birkaç yüz KB)
    private func build(_ kind: BarkKind) -> UnsafeMutableRawBufferPointer {
        let v = volume
        let wav = SoundBank.wav((samples[kind] ?? []).map { $0 * v })
        let buf = UnsafeMutableRawBufferPointer.allocate(byteCount: max(1, wav.count), alignment: 16)
        wav.withUnsafeBytes { buf.copyMemory(from: $0) }
        built[kind] = buf
        return buf
    }
}
