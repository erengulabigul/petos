import AVFoundation

/// Koddan üretilen köpek sesleri (hiçbir ses dosyası yok).
/// Ses teli sinyali (harmonikler) → zaman içinde kayan ağız rezonansları (formantlar) → yumuşak zarf.
/// Havlama "vu-AF" gibi sesli harf geçişiyle, hırlama düşük perde + "grrr" titreşimiyle, inleme ince ve titrek.
enum BarkKind {
    case single, double, small, loud, growl, whine
    /// Reçel (kedi): miyav, kısa "mrr?", mırlama, tıslama
    case meow, mew, purr, hiss
}

final class BarkPlayer {
    static let sampleRate = 44100.0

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
        for (k, s) in BarkPlayer.allSounds() { sounds[k] = BarkPlayer.wav(s) }
    }

    func play(_ kind: BarkKind) {
        guard enabled, !quiet, volume > 0, let data = sounds[kind], let p = try? AVAudioPlayer(data: data) else { return }
        playing.removeAll { !$0.isPlaying }
        p.volume = volume
        p.play()
        playing.append(p)
        lastPlayed = CACurrentMediaTime()
    }

    // MARK: - Ses tarifleri

    static func allSounds() -> [(BarkKind, [Float])] {
        let hav1 = woof(duration: 0.36, f0: (260, 400, 220), open: 1.0, seed: 1)
        let hav2 = woof(duration: 0.32, f0: (270, 420, 230), open: 0.9, seed: 2)
        let whine1 = whine(duration: 0.85, base: 950, rise: 420, seed: 5)
        let whine2 = whine(duration: 0.55, base: 820, rise: 260, seed: 6)
        return [
            (.single, hav1),
            (.double, hav1 + silence(0.13) + hav2),
            (.small, woof(duration: 0.24, f0: (360, 520, 320), open: 0.8, seed: 3, gain: 0.7)),
            (.loud, woof(duration: 0.46, f0: (220, 360, 190), open: 1.15, seed: 4, gain: 0.95)),
            (.growl, growl(duration: 1.6, seed: 7)),
            (.whine, whine1 + silence(0.08) + whine2),
            (.meow, meow(duration: 0.62, f0: (560, 820, 470), seed: 11)),
            (.mew, meow(duration: 0.28, f0: (430, 640, 600), seed: 12, gain: 0.45, closed: true)),
            (.purr, purr(duration: 1.6, seed: 13)),
            (.hiss, hiss(duration: 0.9, seed: 14)),
        ]
    }

    /// Miyav: "mi-yaaav". İnce perde yükselip iner; ağız "i"den "a"ya açılıp "u"ya kapanır.
    /// closed: kısa "mrr?" (ağız az açılır, sonu yükselir)
    static func meow(duration: Double, f0: (Double, Double, Double), seed: UInt64,
                     gain: Double = 0.5, closed: Bool = false) -> [Float] {
        var spec = Voice(duration: duration)
        spec.f0 = { u, t in
            let base = u < 0.35 ? f0.0 + (f0.1 - f0.0) * (u / 0.35) : f0.1 + (f0.2 - f0.1) * ((u - 0.35) / 0.65)
            return base * (1 + 0.012 * sin(2 * .pi * 7 * t))
        }
        let open: (Double) -> Double = { u in closed ? 0.35 * sin(.pi * u) : (u < 0.15 ? 0 : sin(.pi * min(1, (u - 0.15) / 0.85))) }
        spec.formants = [
            Formant(freq: { u in 420 + 600 * open(u) }, q: 2.5, gain: 1.0),
            Formant(freq: { u in 2300 - 900 * open(u) - 500 * max(0, u - 0.7) }, q: 3.5, gain: 0.7),
            Formant(freq: { _ in 3400 }, q: 4.0, gain: 0.25),
        ]
        spec.env = { u, t in min(1, t / 0.04) * pow(sin(.pi * min(1, u * 1.05)), 0.6) }
        spec.harmonics = 10; spec.tilt = 1.1
        spec.breath = 0.04; spec.jitter = 0.006
        spec.smooth = 0.6
        spec.gain = gain
        return synth(spec, seed: seed)
    }

    /// Mırlama: çok alçak, düzenli darbeler; nefes alıp verirken iki dalga
    static func purr(duration: Double, seed: UInt64) -> [Float] {
        var spec = Voice(duration: duration)
        spec.pulses = true
        spec.f0 = { _, _ in 26 }
        spec.formants = [
            Formant(freq: { _ in 160 }, q: 1.0, gain: 1.0),
            Formant(freq: { _ in 420 }, q: 1.5, gain: 0.5),
        ]
        spec.env = { u, t in
            let breath = 0.55 + 0.45 * sin(.pi * min(1, (u.truncatingRemainder(dividingBy: 0.5)) / 0.5))
            return min(1, t / 0.1) * min(1, (1 - u) * duration / 0.2) * breath
        }
        spec.breath = 0.25; spec.jitter = 0.05; spec.shimmer = 0.3
        spec.smooth = 0.15
        spec.gain = 0.35
        return synth(spec, seed: seed)
    }

    /// Tıslama: yalnızca nefes gürültüsü, tiz bölgelerde süzülmüş; ani başlar, yavaş söner
    static func hiss(duration: Double, seed: UInt64) -> [Float] {
        var spec = Voice(duration: duration)
        spec.am = { _ in 0 }          // ses teli yok
        spec.harmonics = 1
        spec.formants = [
            Formant(freq: { _ in 3800 }, q: 1.4, gain: 1.0),
            Formant(freq: { u in 6500 - 1200 * u }, q: 1.8, gain: 0.7),
            Formant(freq: { _ in 2200 }, q: 2.0, gain: 0.3),
        ]
        spec.env = { u, t in min(1, t / 0.02) * pow(1 - u, 0.8) * (1 + 0.15 * sin(2 * .pi * 11 * t)) }
        spec.breath = 1.0; spec.jitter = 0
        spec.smooth = 0.9
        spec.gain = 0.45
        return synth(spec, seed: seed)
    }

    /// Havlama: "vu-AF". Ses teli darbeleri (düzensiz, bir güçlü bir zayıf) + göğüs rezonansı. f0 = (başlangıç, tepe, bitiş)
    static func woof(duration: Double, f0: (Double, Double, Double), open: Double,
                     seed: UInt64, gain: Double = 0.85) -> [Float] {
        var spec = Voice(duration: duration)
        spec.pulses = true
        spec.f0 = { u, _ in
            u < 0.2 ? f0.0 + (f0.1 - f0.0) * (u / 0.2)
                    : f0.1 + (f0.2 - f0.1) * pow((u - 0.2) / 0.8, 0.8)
        }
        // ağız kapalı (u) → açık (a) → kapalı
        let mouth: (Double) -> Double = { u in sin(.pi * min(1, u * 1.3)) * open }
        spec.formants = [
            Formant(freq: { _ in 220 }, q: 1.3, gain: 0.9),                    // göğüs: kalınlık
            Formant(freq: { u in 320 + 330 * mouth(u) }, q: 2.0, gain: 1.0),
            Formant(freq: { u in 720 + 450 * mouth(u) }, q: 2.6, gain: 0.65),
            Formant(freq: { _ in 2000 }, q: 3.5, gain: 0.15),
        ]
        spec.env = { u, t in min(1, t / 0.012) * pow(1 - u, 1.5) }
        spec.subharmonic = { u in 0.45 * max(0, 1 - u * 1.4) }   // pürüz: başta güçlü
        spec.breath = 0.18; spec.jitter = 0.035; spec.shimmer = 0.25
        spec.smooth = 0.32
        spec.gain = gain
        return synth(spec, seed: seed)
    }

    /// Hırlama: çok alçak, düzensiz aralıklı darbeler (boğuk çatlama), yavaşça kabarıp sönen iki dalga
    static func growl(duration: Double, seed: UInt64) -> [Float] {
        var spec = Voice(duration: duration)
        spec.pulses = true
        spec.f0 = { u, t in 78 + 8 * sin(2 * .pi * 0.9 * t) - 10 * u }
        spec.am = { t in 0.75 + 0.25 * sin(2 * .pi * 4.5 * t) }
        spec.formants = [
            Formant(freq: { _ in 180 }, q: 1.2, gain: 0.9),                     // göğüs
            Formant(freq: { u in 330 + 50 * sin(.pi * u) }, q: 1.6, gain: 1.0),
            Formant(freq: { _ in 820 }, q: 2.2, gain: 0.45),
            Formant(freq: { _ in 1900 }, q: 3.0, gain: 0.1),
        ]
        // iki kabarma: "grrrRRrr... grrRRr"
        spec.env = { u, t in
            let swell = 0.55 + 0.45 * pow(sin(.pi * min(1, u * 2.2)), 2) + 0.35 * pow(sin(.pi * max(0, (u - 0.5) * 2)), 2)
            return min(1, t / 0.15) * min(1, (1 - u) * duration / 0.35) * min(1, swell)
        }
        spec.subharmonic = { _ in 0.3 }
        spec.breath = 0.12; spec.jitter = 0.14; spec.shimmer = 0.5
        spec.smooth = 0.2
        spec.gain = 0.85
        return synth(spec, seed: seed)
    }

    /// Üzgün inleme: ince, titrek, yükselip düşen perde
    static func whine(duration: Double, base: Double, rise: Double, seed: UInt64) -> [Float] {
        var spec = Voice(duration: duration)
        spec.f0 = { u, t in
            (base + rise * sin(.pi * min(1, u * 1.3)) * (1 - 0.6 * u)) * (1 + 0.03 * sin(2 * .pi * 6.5 * t))
        }
        spec.formants = [
            Formant(freq: { _ in 1300 }, q: 1.5, gain: 1.0),
            Formant(freq: { _ in 2600 }, q: 3.0, gain: 0.3),
        ]
        spec.env = { u, _ in pow(sin(.pi * u), 0.7) }
        spec.harmonics = 4; spec.tilt = 2.2
        spec.breath = 0.03; spec.jitter = 0.004
        spec.gain = 0.55
        return synth(spec, seed: seed)
    }

    // MARK: - Sentezleyici

    struct Formant {
        var freq: (Double) -> Double   // u (0..1) → Hz
        var q: Double
        var gain: Double
    }

    struct Voice {
        var duration: Double
        var f0: (Double, Double) -> Double = { _, _ in 400 }   // (u, saniye) → Hz
        var formants: [Formant] = []
        var env: (Double, Double) -> Double = { _, _ in 1 }    // (u, saniye) → genlik
        var am: (Double) -> Double = { _ in 1 }                // saniye → genlik modülasyonu
        var harmonics = 12
        var tilt = 1.2           // harmonik zayıflaması (pulses=false iken)
        var pulses = false       // ses teli darbe dizisi (daha doğal, pürüzlü)
        var shimmer = 0.0        // darbe başına güç değişimi
        var subharmonic: (Double) -> Double = { _ in 0 }   // tek darbeleri zayıflatma (pürüz)
        var smooth = 0.45        // son yumuşatma (küçük = daha boğuk)
        var breath = 0.05        // nefes gürültüsü
        var jitter = 0.01        // perde titremesi
        var gain = 0.8
    }

    private struct Biquad {
        var b0 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
        var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

        /// RBJ bant geçiren (tepe kazancı 0 dB); durum korunur, katsayılar zamanla değişebilir
        mutating func tune(_ f: Double, _ q: Double) {
            let w0 = 2 * Double.pi * min(f, BarkPlayer.sampleRate * 0.45) / BarkPlayer.sampleRate
            let alpha = sin(w0) / (2 * q)
            let a0 = 1 + alpha
            b0 = alpha / a0; b2 = -alpha / a0
            a1 = -2 * cos(w0) / a0; a2 = (1 - alpha) / a0
        }

        mutating func process(_ x: Double) -> Double {
            let y = b0 * x + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1; x1 = x; y2 = y1; y1 = y
            return y
        }
    }

    /// Rosenberg ses teli darbesinin türevi (bir periyot içinde p: 0..1)
    static func glottal(_ p: Double) -> Double {
        let open = 0.42, close = 0.16
        if p < open { return sin(.pi * p / open) * (.pi / open) * 0.5 }
        if p < open + close { return -sin(.pi / 2 * (p - open) / close) * (.pi / 2 / close) }
        return 0
    }

    static func synth(_ v: Voice, seed: UInt64) -> [Float] {
        var rng = SplitMix(seed: seed)
        let n = Int(v.duration * sampleRate)
        var out = [Double](repeating: 0, count: n)
        var filters = v.formants.map { _ in Biquad() }
        var phase = 0.0, jit = 0.0, noise = 0.0, lp = 0.0
        var cycle = 0, cycleMul = 1.0, cycleAmp = 1.0

        for i in 0..<n {
            let t = Double(i) / sampleRate
            let u = Double(i) / Double(n)
            if i % 32 == 0 {
                for k in 0..<filters.count { filters[k].tune(v.formants[k].freq(u), v.formants[k].q) }
                jit += (rng.next() - 0.5 - jit) * 0.3
            }
            var src = 0.0
            if v.pulses {
                let f = v.f0(u, t) * cycleMul
                phase += f / sampleRate
                if phase >= 1 {
                    // yeni ses teli darbesi: süre ve güç biraz rastgele
                    phase -= 1
                    cycle += 1
                    cycleMul = 1 + v.jitter * (rng.next() * 2 - 1)
                    cycleAmp = (1 + v.shimmer * (rng.next() * 2 - 1)) * (cycle % 2 == 1 ? 1 - v.subharmonic(u) : 1)
                }
                src = glottal(phase) * cycleAmp * 0.25
            } else {
                let f = v.f0(u, t) * (1 + v.jitter * jit * 2)
                phase += f / sampleRate
                phase -= floor(phase)
                for k in 1...v.harmonics where Double(k) * f < sampleRate * 0.45 {
                    src += sin(2 * .pi * Double(k) * phase) / pow(Double(k), v.tilt)
                }
            }
            noise += (rng.next() * 2 - 1 - noise) * 0.5
            src = src * v.am(t) + noise * v.breath * 4 * (v.pulses ? 0.25 : 1)

            var y = 0.0
            for k in 0..<filters.count { y += filters[k].process(src) * v.formants[k].gain }
            y = y * 0.85 + src * 0.04          // biraz doğrudan ses: daha "gövdeli"
            lp += (y - lp) * v.smooth          // sert tizleri yumuşat
            out[i] = lp * v.env(u, t)
        }
        let peak = out.map { abs($0) }.max() ?? 1
        return out.map { Float($0 / max(peak, 1e-9) * v.gain) }
    }

    static func silence(_ seconds: Double) -> [Float] {
        Array(repeating: 0, count: Int(seconds * sampleRate))
    }

    /// 16-bit mono WAV
    static func wav(_ samples: [Float]) -> Data {
        var d = Data()
        func u32(_ v: UInt32) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: UInt16) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 2)) }
        let sr = UInt32(sampleRate)
        let dataBytes = UInt32(samples.count * 2)
        d.append("RIFF".data(using: .ascii)!); u32(36 + dataBytes)
        d.append("WAVE".data(using: .ascii)!)
        d.append("fmt ".data(using: .ascii)!); u32(16); u16(1); u16(1); u32(sr); u32(sr * 2); u16(2); u16(16)
        d.append("data".data(using: .ascii)!); u32(dataBytes)
        for s in samples { u16(UInt16(bitPattern: Int16(max(-1, min(1, s)) * 32000))) }
        return d
    }
}

/// Tekrarlanabilir rastgele sayı (her açılışta aynı ses)
struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 }
    mutating func next() -> Double {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z ^= z >> 31
        return Double(z >> 11) / Double(1 << 53)
    }
}
