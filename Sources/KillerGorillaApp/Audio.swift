import AVFoundation
import Foundation
import os

/// Real-time 48 kHz chip synthesiser: polyBLEP square, warm triangle/sine and LFSR-noise voices with reverb.
final class AudioEngine {
    enum Wave: UInt8 { case square, triangle, sine, noise, periodic }

    struct Voice {
        var active = false
        var wave: Wave = .square
        var delay: Double = 0
        var t: Double = 0
        var dur: Double = 0.1
        var f0: Double = 440
        var f1: Double = 440
        var vol: Double = 0.2
        var attack: Double = 0.002
        var curve: Double = 1
        var duty: Double = 0.5
        var phase: Double = 0
        var lfsr: UInt16 = 0x4000
        var noiseOut: Double = 1
        var pan: Double = 0
        var vib: Double = 0
        var vibRate: Double = 0
        var lp: Double = 0
        var lpCoef: Double = 0.6
    }

    var masterMuted = false
    var hammerOn = false
    var musicVolume: Double = 0.5

    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode!
    private let reverb = AVAudioUnitReverb()
    private let lock = OSAllocatedUnfairLock()
    private var pending: [Voice] = []
    private var voices = [Voice](repeating: Voice(), count: 32)
    private let sampleRate: Double = 48_000

    // Continuous hammer rhythmic loop
    private var hammerTimer = 0.0
    private var hammerBeat = 0

    // Music sequencer
    private var song: Song?
    private var songStep = 0
    private var stepClock = 0.0
    private var songLoop = true
    private var pendingSong: (Song?, Bool)?
    private var musicVoices = [MusicVoice](repeating: MusicVoice(), count: 4)

    private(set) var running = false

    init() {
        let fmt = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        source = AVAudioSourceNode(format: fmt) { [unowned self] _, _, frameCount, abl -> OSStatus in
            self.render(frames: Int(frameCount), abl: abl)
            return noErr
        }
        engine.attach(source)
        engine.attach(reverb)
        reverb.loadFactoryPreset(.mediumHall)
        reverb.wetDryMix = 14
        engine.connect(source, to: reverb, format: fmt)
        engine.connect(reverb, to: engine.mainMixerNode, format: fmt)
        engine.mainMixerNode.outputVolume = 0.9
    }

    func start() {
        guard !running else { return }
        do {
            try engine.start()
            running = true
        } catch {
            NSLog("Killer Gorilla: audio unavailable: \(error)")
        }
    }

    func play(_ v: Voice) {
        guard !masterMuted else { return }
        lock.withLock {
            if pending.count < 64 { pending.append(v) }
        }
    }

    func startSong(_ s: Song?, loop: Bool) {
        lock.withLock { pendingSong = (s, loop) }
    }

    // MARK: - Game SFX

    func footstep() {
        play(Voice(active: true, wave: .square, dur: 0.042, f0: 150, f1: 105, vol: 0.075, curve: 1.5, duty: 0.25, lpCoef: 0.35))
    }

    func ladderStep() {
        play(Voice(active: true, wave: .square, dur: 0.038, f0: 340, f1: 410, vol: 0.065, curve: 1.3, duty: 0.25, lpCoef: 0.4))
    }

    func jump(pan: Double) {
        play(Voice(active: true, wave: .square, dur: 0.16, f0: 210, f1: 620, vol: 0.14, curve: 1.1, duty: 0.5, pan: pan, lpCoef: 0.5))
    }

    func jumpOverScore(points: Int, pan: Double) {
        let f = points >= 300 ? 784.0 : 587.3
        for (i, m) in [1.0, 1.5].enumerated() {
            play(Voice(active: true, wave: .square, delay: Double(i) * 0.055, dur: 0.08, f0: f * m, f1: f * m,
                       vol: 0.11, duty: 0.25, pan: pan, lpCoef: 0.5))
        }
    }

    func hammerPickup(pan: Double) {
        for (i, f) in [440.0, 554.4, 659.3, 880.0].enumerated() {
            play(Voice(active: true, wave: .square, delay: Double(i) * 0.05, dur: 0.09, f0: f, f1: f,
                       vol: 0.12, duty: 0.25, pan: pan, lpCoef: 0.5))
        }
    }

    func smashEnemy(pan: Double) {
        play(Voice(active: true, wave: .noise, dur: 0.20, f0: 4200, f1: 420, vol: 0.24, curve: 1.5, pan: pan, lpCoef: 0.4))
        play(Voice(active: true, wave: .square, dur: 0.14, f0: 560, f1: 140, vol: 0.14, curve: 1.2, duty: 0.5, pan: pan, lpCoef: 0.4))
    }

    func barrelThrow(isBlue: Bool, pan: Double) {
        play(Voice(active: true, wave: .square, dur: 0.12, f0: isBlue ? 440 : 195, f1: isBlue ? 260 : 95,
                   vol: 0.10, curve: 1.3, duty: 0.5, pan: pan, lpCoef: 0.35))
    }

    func fireballSpawn(pan: Double) {
        play(Voice(active: true, wave: .square, dur: 0.15, f0: 280, f1: 560, vol: 0.10, duty: 0.25, pan: pan, lpCoef: 0.45))
        play(Voice(active: true, wave: .noise, dur: 0.14, f0: 3600, f1: 1800, vol: 0.08, pan: pan, lpCoef: 0.35))
    }

    func springBounce(pan: Double) {
        play(Voice(active: true, wave: .square, dur: 0.18, f0: 190, f1: 700, vol: 0.12, curve: 1.1, duty: 0.25, pan: pan, vib: 0.04, vibRate: 18, lpCoef: 0.5))
    }

    func rivetPop(pan: Double) {
        for (i, f) in [659.25, 987.77].enumerated() {
            play(Voice(active: true, wave: .square, delay: Double(i) * 0.048, dur: 0.08, f0: f, f1: f,
                       vol: 0.13, duty: 0.25, pan: pan, lpCoef: 0.55))
        }
    }

    func bonusPickup(pan: Double) {
        for (i, f) in [523.25, 659.25, 783.99, 1046.5].enumerated() {
            play(Voice(active: true, wave: .square, delay: Double(i) * 0.045, dur: 0.09, f0: f, f1: f,
                       vol: 0.12, duty: 0.25, pan: pan, lpCoef: 0.5))
        }
    }

    func lowBonusTick() {
        play(Voice(active: true, wave: .square, dur: 0.055, f0: 780, f1: 720, vol: 0.075, duty: 0.25, lpCoef: 0.4))
    }

    func playerDeath(pan: Double) {
        play(Voice(active: true, wave: .noise, dur: 0.55, f0: 2600, f1: 200, vol: 0.25, curve: 1.6, pan: pan, lpCoef: 0.35))
        for (i, f) in [440.0, 392.0, 349.2, 293.7, 220.0].enumerated() {
            play(Voice(active: true, wave: .square, delay: Double(i) * 0.10, dur: 0.13, f0: f, f1: f * 0.96,
                       vol: 0.14, duty: 0.5, pan: pan, lpCoef: 0.45))
        }
    }

    func stageStart() {
        for (i, f) in [196.00, 261.63, 329.63, 392.0, 523.25].enumerated() {
            play(Voice(active: true, wave: .triangle, delay: Double(i) * 0.075, dur: 0.14, f0: f, f1: f,
                       vol: 0.17, lpCoef: 0.24))
        }
    }

    func stageClear() {
        for (i, f) in [261.63, 329.63, 392.0, 523.25, 392.0, 523.25].enumerated() {
            play(Voice(active: true, wave: .triangle, delay: Double(i) * 0.085, dur: 0.16, f0: f, f1: f,
                       vol: 0.18, lpCoef: 0.24))
        }
    }

    func gorillaFall() {
        play(Voice(active: true, wave: .square, dur: 0.72, f0: 380, f1: 68, vol: 0.20, curve: 1.0, duty: 0.5, vib: 0.03, vibRate: 12, lpCoef: 0.4))
        play(Voice(active: true, wave: .noise, dur: 0.55, f0: 2800, f1: 180, vol: 0.22, curve: 1.4, lpCoef: 0.35))
    }

    func extraLife() {
        for (i, f) in [523.25, 659.25, 783.99, 1046.5, 1318.5].enumerated() {
            play(Voice(active: true, wave: .square, delay: Double(i) * 0.065, dur: 0.11, f0: f, f1: f,
                       vol: 0.14, duty: 0.25, lpCoef: 0.55))
        }
    }

    func menuMove() {
        play(Voice(active: true, wave: .square, dur: 0.04, f0: 1050, f1: 1050, vol: 0.08, duty: 0.25, lpCoef: 0.5))
    }

    func menuSelect() {
        play(Voice(active: true, wave: .square, dur: 0.05, f0: 880, f1: 880, vol: 0.10, duty: 0.25, lpCoef: 0.5))
        play(Voice(active: true, wave: .square, delay: 0.05, dur: 0.09, f0: 1320, f1: 1320, vol: 0.10, duty: 0.25, lpCoef: 0.5))
    }

    // MARK: - Audio Render Thread

    private func render(frames: Int, abl: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(abl)
        guard buffers.count >= 2,
              let l = buffers[0].mData?.assumingMemoryBound(to: Float.self),
              let r = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return }

        lock.withLock {
            for v in pending {
                if let i = voices.firstIndex(where: { !$0.active }) { voices[i] = v }
            }
            pending.removeAll(keepingCapacity: true)
            if let ps = pendingSong {
                song = ps.0
                songLoop = ps.1
                songStep = 0
                stepClock = 0
                for i in musicVoices.indices { musicVoices[i].gate = false }
                pendingSong = nil
            }
        }

        let dt = 1.0 / sampleRate
        let muted = masterMuted
        let musicVol = muted ? 0 : musicVolume

        if !muted && hammerOn {
            hammerTimer -= Double(frames) * dt
            if hammerTimer <= 0 {
                hammerTimer += 0.135
                let notes = [261.63, 329.63, 392.00, 329.63]
                let f = notes[hammerBeat % notes.count]
                hammerBeat += 1
                if let i = voices.firstIndex(where: { !$0.active }) {
                    voices[i] = Voice(active: true, wave: .triangle, dur: 0.11, f0: f, f1: f * 1.01, vol: 0.13, curve: 1.2, lpCoef: 0.22)
                }
            }
        } else {
            hammerTimer = 0
            hammerBeat = 0
        }

        for n in 0..<frames {
            var outL = 0.0, outR = 0.0

            for i in voices.indices where voices[i].active {
                var v = voices[i]
                if v.delay > 0 {
                    v.delay -= dt
                    voices[i] = v
                    continue
                }
                let x = v.t / v.dur
                if x >= 1 {
                    v.active = false
                    voices[i] = v
                    continue
                }
                var f = v.f0 * pow(v.f1 / v.f0, x)
                if v.vib > 0 { f *= 1 + v.vib * sin(v.t * v.vibRate * 2 * .pi) }
                var s: Double
                switch v.wave {
                case .square:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= 1 }
                    s = polyBlepSquare(phase: v.phase, inc: f * dt, duty: v.duty)
                case .triangle:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= 1 }
                    let tri = 1.0 - 4.0 * abs(v.phase - 0.5)
                    s = tri * 0.78 + sin(v.phase * 2.0 * .pi) * 0.22
                case .sine:
                    v.phase += f * dt
                    if v.phase >= 1 { v.phase -= 1 }
                    s = sin(v.phase * 2.0 * .pi)
                case .noise, .periodic:
                    v.phase += f * dt
                    while v.phase >= 1 {
                        v.phase -= 1
                        let fb: UInt16 = v.wave == .noise ? ((v.lfsr ^ (v.lfsr >> 1)) & 1) : (v.lfsr & 1)
                        v.lfsr = (v.lfsr >> 1) | (fb << 14)
                        if v.wave == .periodic && v.lfsr == 0 { v.lfsr = 0x4000 }
                        v.noiseOut = (v.lfsr & 1) == 1 ? 1 : -1
                    }
                    s = v.noiseOut
                }
                v.lp += (s - v.lp) * v.lpCoef
                let env = min(1, v.t / v.attack) * pow(1 - x, v.curve)
                let amp = v.lp * env * v.vol
                outL += amp * (1 - max(0, v.pan))
                outR += amp * (1 + min(0, v.pan))
                v.t += dt
                voices[i] = v
            }

            if let song {
                stepClock += dt
                if stepClock >= song.stepDuration {
                    stepClock -= song.stepDuration
                    advanceSong(song)
                }
                for i in musicVoices.indices {
                    let s = musicVoices[i].sample(dt: dt) * musicVol
                    outL += s * (1 - max(0, musicVoices[i].pan))
                    outR += s * (1 + min(0, musicVoices[i].pan))
                }
            }

            l[n] = Float(tanh(outL * 1.1))
            r[n] = Float(tanh(outR * 1.1))
        }
    }

    private func advanceSong(_ s: Song) {
        songStep += 1
        if songStep >= s.length {
            if songLoop {
                songStep = 0
            } else {
                song = nil
                for i in musicVoices.indices { musicVoices[i].gate = false }
                return
            }
        }
        for (ch, track) in s.tracks.enumerated() where ch < musicVoices.count {
            let note = track[songStep % track.count]
            if note > 0 {
                musicVoices[ch].trigger(midi: note, config: s.voices[ch])
            } else if note == 0 {
                musicVoices[ch].gate = false
            }
        }
    }

    @inline(__always)
    private func polyBlepSquare(phase: Double, inc: Double, duty: Double) -> Double {
        var v = phase < duty ? 1.0 : -1.0
        v += polyBlep(phase, inc)
        var p2 = phase - duty
        if p2 < 0 { p2 += 1 }
        v -= polyBlep(p2, inc)
        return v
    }

    @inline(__always)
    private func polyBlep(_ t: Double, _ dt: Double) -> Double {
        if t < dt {
            let x = t / dt
            return x + x - x * x - 1
        } else if t > 1 - dt {
            let x = (t - 1) / dt
            return x * x + x + x + 1
        }
        return 0
    }
}

// MARK: - Music Sequencer

struct VoiceConfig {
    var wave: AudioEngine.Wave
    var duty: Double
    var volume: Double
    var decay: Double
    var sustain: Double
    var release: Double
    var pan: Double
    var vibrato: Double = 0
    var lpCoef: Double = 0.22
}

struct MusicVoice {
    var gate = false
    var freq = 440.0
    var phase = 0.0
    var level = 0.0
    var t = 0.0
    var cfg = VoiceConfig(wave: .square, duty: 0.5, volume: 0, decay: 0.1, sustain: 0.5, release: 0.1, pan: 0)
    var lfsr: UInt16 = 0x4000
    var out = 1.0
    var lp = 0.0
    var pan: Double { cfg.pan }

    mutating func trigger(midi: Int, config: VoiceConfig) {
        cfg = config
        freq = 440 * pow(2, Double(midi - 69) / 12)
        gate = true
        t = 0
    }

    mutating func sample(dt: Double) -> Double {
        if gate {
            let target = t < cfg.decay ? 1 - (1 - cfg.sustain) * (t / cfg.decay) : cfg.sustain
            level += (target - level) * 0.02
        } else {
            level -= level * min(1, dt / max(0.005, cfg.release) * 4)
        }
        t += dt
        if level < 0.0005 { return 0 }
        var f = freq
        if cfg.vibrato > 0 && t > 0.15 { f *= 1 + cfg.vibrato * sin(t * 2 * .pi * 5.5) }
        phase += f * dt
        var s: Double
        switch cfg.wave {
        case .square:
            if phase >= 1 { phase -= floor(phase) }
            var v = phase < cfg.duty ? 1.0 : -1.0
            let inc = f * dt
            func blep(_ t: Double) -> Double {
                if t < inc { let x = t / inc; return x + x - x * x - 1 }
                if t > 1 - inc { let x = (t - 1) / inc; return x * x + x + x + 1 }
                return 0
            }
            v += blep(phase)
            var p2 = phase - cfg.duty
            if p2 < 0 { p2 += 1 }
            v -= blep(p2)
            s = v
        case .triangle:
            if phase >= 1 { phase -= floor(phase) }
            let tri = 1.0 - 4.0 * abs(phase - 0.5)
            s = tri * 0.75 + sin(phase * 2.0 * .pi) * 0.25
        case .sine:
            if phase >= 1 { phase -= floor(phase) }
            s = sin(phase * 2.0 * .pi)
        case .noise, .periodic:
            while phase >= 1 {
                phase -= 1
                let fb = (lfsr ^ (lfsr >> 1)) & 1
                lfsr = (lfsr >> 1) | (fb << 14)
                out = (lfsr & 1) == 1 ? 1 : -1
            }
            s = out
        }
        lp += (s - lp) * cfg.lpCoef
        return lp * level * cfg.volume
    }
}

struct Song {
    var stepDuration: Double
    var tracks: [[Int]]
    var voices: [VoiceConfig]
    var length: Int { tracks.map(\.count).max() ?? 0 }

    static func parse(_ text: String) -> [Int] {
        text.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "|" }).map { tok -> Int in
            if tok == "-" { return -1 }
            if tok == "." { return 0 }
            if tok == "x" { return 100 }
            return midi(String(tok))
        }
    }

    static func midi(_ s: String) -> Int {
        let names: [Character: Int] = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]
        var chars = Array(s)
        guard let base = names[chars.removeFirst()] else { return 0 }
        var semis = base
        if let c = chars.first, c == "#" { semis += 1; chars.removeFirst() } else if let c = chars.first, c == "b" { semis -= 1; chars.removeFirst() }
        let octave = Int(String(chars)) ?? 4
        return (octave + 1) * 12 + semis
    }

    static func transpose(_ notes: [Int], by semitones: Int) -> [Int] {
        notes.map { $0 > 0 ? max(1, $0 + semitones) : $0 }
    }

    /// Warm steel-yard arcade anthem for KILLER GORILLA (octave-lower, triangle/sine voices).
    static let title: Song = {
        let lead = """
        C5 - G4 - A4 - Bb4 - | C5 - - - G4 - E4 - | F4 - G4 - A4 - C5 - | G4 - - - . . . . |
        D5 - A4 - Bb4 - C5 - | D5 - - - A4 - F#4 - | G4 - A4 - Bb4 - D5 - | C5 - B4 - C5 - . . |
        E5 - D5 C5 G5 - E5 - | D5 - C5 Bb4 A4 - F4 - | G4 - A4 Bb4 C5 - D5 - | E5 - - - C5 - . . |
        F5 - E5 D5 C5 - A4 - | G4 - A4 Bb4 C5 - G4 - | E4 - F4 G4 A4 - B4 - | C5 - - - . . . .
        """
        let bass = """
        C2 . C3 . G2 . C3 . | C2 . C3 . E2 . G2 . | F2 . C3 . F2 . A2 . | G2 . D3 . G2 . G1 . |
        D2 . D3 . A2 . D3 . | D2 . D3 . F#2 . A2 . | G2 . D3 . G2 . Bb2 . | C2 . G2 . C2 . . . |
        C2 . G2 . C3 . G2 . | Bb1 . F2 . F2 . C3 . | G2 . D3 . C2 . G2 . | C2 . G2 . C2 . . . |
        F2 . C3 . F2 . C3 . | G2 . D3 . C2 . G2 . | G2 . D3 . G2 . G1 . | C2 . . . . . . .
        """
        let drums = String(repeating: "x . . x . . x . | ", count: 16)
        return Song(
            stepDuration: 60.0 / 136.0 / 2.0,
            tracks: [transpose(parse(lead), by: -12), parse(bass), parse(drums).map { $0 == 100 ? 96 : $0 }],
            voices: [
                VoiceConfig(wave: .triangle, duty: 0.5, volume: 0.22, decay: 0.22, sustain: 0.58, release: 0.10, pan: -0.1, vibrato: 0.004, lpCoef: 0.18),
                VoiceConfig(wave: .sine, duty: 0.5, volume: 0.20, decay: 0.12, sustain: 0.45, release: 0.06, pan: 0.1, lpCoef: 0.16),
                VoiceConfig(wave: .noise, duty: 0.5, volume: 0.055, decay: 0.04, sustain: 0.0, release: 0.02, pan: 0, lpCoef: 0.20)
            ])
    }()

    static let gameOver: Song = {
        let lead = "G4 - - E4 - - F4 - - D4 - - C4 - - - . . . ."
        let bass = "C2 - - - - - G1 - - - - - C2 - - - . . . ."
        return Song(
            stepDuration: 60.0 / 112.0 / 2.0,
            tracks: [transpose(parse(lead), by: -12), parse(bass)],
            voices: [
                VoiceConfig(wave: .triangle, duty: 0.5, volume: 0.20, decay: 0.28, sustain: 0.55, release: 0.20, pan: 0, lpCoef: 0.16),
                VoiceConfig(wave: .sine, duty: 0.5, volume: 0.18, decay: 0.2, sustain: 0.45, release: 0.20, pan: 0, lpCoef: 0.14)
            ])
    }()
}
