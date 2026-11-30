import AVFoundation
import Foundation
import KillerGorillaCore

@MainActor
public final class AudioEngine {
    private let engine = AVAudioEngine()
    private let mixer = AVAudioMixerNode()
    private let sampleRate: Double = 48_000.0
    private let format: AVAudioFormat
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayerIndex = 0
    private var started = false
    private var hammerPulseTimer: Double = 0
    private var hammerBeatIndex: Int = 0

    public var isMuted: Bool = false {
        didSet { updateGain() }
    }

    public var volume: Float = 0.8 {
        didSet { updateGain() }
    }

    public init() {
        self.format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        engine.attach(mixer)
        engine.connect(mixer, to: engine.mainMixerNode, format: format)

        for _ in 0..<14 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: mixer, format: format)
            players.append(p)
        }
        updateGain()
    }

    public func ensureStarted() {
        guard !started else { return }
        do {
            try engine.start()
            started = true
        } catch {
            started = false
        }
    }

    public func silenceAmbient() {}

    public func process(events: [GameSoundEvent], isHoldingHammer: Bool, dt: Double) {
        guard !isMuted else { return }
        ensureStarted()

        if isHoldingHammer {
            hammerPulseTimer -= dt
            if hammerPulseTimer <= 0 {
                hammerPulseTimer = 0.14
                let notes: [Double] = [523.25, 659.25, 783.99, 659.25]
                let f = notes[hammerBeatIndex % notes.count]
                hammerBeatIndex += 1
                play(makeSquareTone(freqStart: f, freqEnd: f * 1.02, duration: 0.09, amp: 0.14, pan: 0))
            }
        } else {
            hammerPulseTimer = 0
        }

        for event in events {
            switch event {
            case .footstep:
                play(makeSquareTone(freqStart: 145, freqEnd: 105, duration: 0.045, amp: 0.12, pan: 0))
            case .ladderStep:
                play(makeSquareTone(freqStart: 320, freqEnd: 380, duration: 0.04, amp: 0.11, pan: 0))
            case let .jump(x):
                play(makeSquareTone(freqStart: 220, freqEnd: 620, duration: 0.16, amp: 0.22, pan: x))
            case let .jumpOverScore(_, x):
                play(makeArpeggio(freqs: [587.3, 880.0], noteDur: 0.055, amp: 0.20, pan: x))
            case let .hammerPickup(x):
                play(makeArpeggio(freqs: [440, 554.4, 659.3, 880], noteDur: 0.055, amp: 0.24, pan: x))
            case let .smashEnemy(_, x):
                play(makeNoiseBurst(duration: 0.16, amp: 0.28, pan: x))
                play(makeSquareTone(freqStart: 560, freqEnd: 160, duration: 0.14, amp: 0.22, pan: x))
            case let .barrelThrow(isBlue, x):
                play(makeSquareTone(freqStart: isBlue ? 420 : 180, freqEnd: isBlue ? 260 : 95, duration: 0.12, amp: 0.18, pan: x))
            case let .fireballSpawn(x):
                play(makeSquareTone(freqStart: 280, freqEnd: 540, duration: 0.14, amp: 0.16, pan: x))
            case let .springBounce(x):
                play(makeSquareTone(freqStart: 180, freqEnd: 690, duration: 0.18, amp: 0.20, pan: x))
            case let .rivetPop(x):
                play(makeArpeggio(freqs: [660, 990], noteDur: 0.05, amp: 0.24, pan: x))
            case let .bonusPickup(_, x):
                play(makeArpeggio(freqs: [523.3, 659.3, 784.0, 1046.5], noteDur: 0.05, amp: 0.22, pan: x))
            case .lowBonusTick:
                play(makeSquareTone(freqStart: 780, freqEnd: 740, duration: 0.06, amp: 0.14, pan: 0))
            case let .playerDeath(x):
                play(makeArpeggio(freqs: [440, 392, 349.2, 293.7, 220], noteDur: 0.11, amp: 0.28, pan: x))
            case .stageStart:
                play(makeArpeggio(freqs: [261.6, 329.6, 392.0, 523.3, 659.3], noteDur: 0.08, amp: 0.24, pan: 0))
            case .stageClear:
                play(makeArpeggio(freqs: [523.3, 659.3, 784.0, 1046.5, 784.0, 1046.5], noteDur: 0.09, amp: 0.26, pan: 0))
            case .gorillaFall:
                play(makeSquareTone(freqStart: 360, freqEnd: 70, duration: 0.65, amp: 0.30, pan: 0))
                play(makeNoiseBurst(duration: 0.45, amp: 0.25, pan: 0))
            case .extraLife:
                play(makeArpeggio(freqs: [523.3, 659.3, 784.0, 1046.5, 1318.5], noteDur: 0.075, amp: 0.28, pan: 0))
            }
        }
    }

    private func updateGain() {
        mixer.outputVolume = isMuted ? 0.0 : volume
    }

    private func play(_ buffer: AVAudioPCMBuffer?) {
        guard started, let buffer else { return }
        let node = players[nextPlayerIndex]
        nextPlayerIndex = (nextPlayerIndex + 1) % players.count
        node.stop()
        node.scheduleBuffer(buffer, at: nil, options: [])
        node.play()
    }

    private func makeSquareTone(freqStart: Double, freqEnd: Double, duration: Double, amp: Float, pan: Float) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(max(1, Int(sampleRate * duration)))
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buf.frameLength = frames
        guard let left = buf.floatChannelData?[0], let right = buf.floatChannelData?[1] else { return nil }

        let p = max(-1.0, min(1.0, pan))
        let lGain = sqrtf(0.5 * (1.0 - p))
        let rGain = sqrtf(0.5 * (1.0 + p))
        var phase = 0.0

        for i in 0..<Int(frames) {
            let t = Double(i) / Double(frames)
            let freq = freqStart + (freqEnd - freqStart) * t
            phase += freq / sampleRate
            let sq: Float = (phase.truncatingRemainder(dividingBy: 1.0) < 0.5) ? 1.0 : -1.0
            let env = Float(1.0 - t) * Float(min(1.0, Double(i) / 160.0))
            let s = sq * amp * env
            left[i] = s * lGain
            right[i] = s * rGain
        }
        return buf
    }

    private func makeArpeggio(freqs: [Double], noteDur: Double, amp: Float, pan: Float) -> AVAudioPCMBuffer? {
        let totalDur = Double(freqs.count) * noteDur
        let frames = AVAudioFrameCount(max(1, Int(sampleRate * totalDur)))
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buf.frameLength = frames
        guard let left = buf.floatChannelData?[0], let right = buf.floatChannelData?[1] else { return nil }

        let p = max(-1.0, min(1.0, pan))
        let lGain = sqrtf(0.5 * (1.0 - p))
        let rGain = sqrtf(0.5 * (1.0 + p))
        var phase = 0.0

        for i in 0..<Int(frames) {
            let sec = Double(i) / sampleRate
            let idx = min(freqs.count - 1, Int(sec / noteDur))
            let localT = (sec - Double(idx) * noteDur) / noteDur
            phase += freqs[idx] / sampleRate
            let sq: Float = (phase.truncatingRemainder(dividingBy: 1.0) < 0.45) ? 1.0 : -1.0
            let env = Float(max(0.0, 1.0 - localT * 0.7))
            let s = sq * amp * env
            left[i] = s * lGain
            right[i] = s * rGain
        }
        return buf
    }

    private func makeNoiseBurst(duration: Double, amp: Float, pan: Float) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(max(1, Int(sampleRate * duration)))
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buf.frameLength = frames
        guard let left = buf.floatChannelData?[0], let right = buf.floatChannelData?[1] else { return nil }

        let p = max(-1.0, min(1.0, pan))
        let lGain = sqrtf(0.5 * (1.0 - p))
        let rGain = sqrtf(0.5 * (1.0 + p))
        var lfsr: UInt16 = 0xACE1

        for i in 0..<Int(frames) {
            if i % 6 == 0 {
                let bit = ((lfsr >> 0) ^ (lfsr >> 2) ^ (lfsr >> 3) ^ (lfsr >> 5)) & 1
                lfsr = (lfsr >> 1) | (bit << 15)
            }
            let n: Float = (lfsr & 1 == 1) ? 1.0 : -1.0
            let env = Float(1.0 - Double(i) / Double(frames))
            let s = n * amp * env * env
            left[i] = s * lGain
            right[i] = s * rGain
        }
        return buf
    }
}
