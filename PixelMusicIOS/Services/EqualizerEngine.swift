import Foundation
import AVFoundation

/// Real 10-band AVAudioEngine equalizer used for local & downloaded offline audio files.
final class EqualizerAudioGraph {
    private var generation = UUID()
    let engine = AVAudioEngine()
    let playerNode = AVAudioPlayerNode()
    let eqNode = AVAudioUnitEQ(numberOfBands: 10)

    private(set) var currentFile: AVAudioFile?
    private(set) var fileLengthFrames: AVAudioFramePosition = 0
    private(set) var sampleRate: Double = 44100
    private(set) var seekOffsetSeconds: Double = 0
    private(set) var isLoaded: Bool = false

    init() {
        engine.attach(playerNode)
        engine.attach(eqNode)
        for (i, freq) in EqualizerPreset.frequencies.enumerated() {
            let band = eqNode.bands[i]
            band.filterType = .parametric
            band.frequency = freq
            band.bandwidth = 1.0
            band.gain = 0
            band.bypass = false
        }
        engine.connect(playerNode, to: eqNode, format: nil)
        engine.connect(eqNode, to: engine.mainMixerNode, format: nil)
    }

    func apply(enabled: Bool, bands: [Float], bassBoost: Double) {
        eqNode.bypass = !enabled
        for i in 0..<min(10, bands.count) {
            let extraBass: Float = (i <= 1) ? Float(bassBoost * 6.0) : 0
            let clamped = max(-12.0, min(12.0, bands[i] + extraBass))
            eqNode.bands[i].gain = clamped
        }
    }

    func load(fileURL: URL) throws -> Double {
        stop()
        let file = try AVAudioFile(forReading: fileURL)
        currentFile = file
        fileLengthFrames = file.length
        sampleRate = file.processingFormat.sampleRate
        seekOffsetSeconds = 0
        isLoaded = true
        engine.disconnectNodeOutput(playerNode)
        engine.disconnectNodeOutput(eqNode)
        engine.connect(playerNode, to: eqNode, format: file.processingFormat)
        engine.connect(eqNode, to: engine.mainMixerNode, format: file.processingFormat)
        if !engine.isRunning {
            try engine.start()
        }
        return Double(file.length) / max(sampleRate, 1)
    }

    func play(from seconds: Double, onComplete: @escaping () -> Void) {
        guard let file = currentFile else { return }
        if !engine.isRunning {
            try? engine.start()
        }
        let ticket = UUID()
        generation = ticket
        playerNode.stop()
        let startFrame = AVAudioFramePosition(max(0, min(seconds, Double(fileLengthFrames) / max(sampleRate, 1))) * sampleRate)
        let remaining = AVAudioFrameCount(max(0, fileLengthFrames - startFrame))
        guard remaining > 0 else {
            onComplete()
            return
        }
        seekOffsetSeconds = Double(startFrame) / max(sampleRate, 1)
        playerNode.scheduleSegment(file, startingFrame: startFrame, frameCount: remaining, at: nil,
                                   completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async {
                guard self?.generation == ticket else { return }
                onComplete()
            }
        }
        playerNode.play()
    }

    func pause() {
        playerNode.pause()
    }

    func resume() {
        if !engine.isRunning {
            try? engine.start()
        }
        playerNode.play()
    }

    func stop() {
        generation = UUID()
        playerNode.stop()
        engine.stop()
        currentFile = nil
        isLoaded = false
        seekOffsetSeconds = 0
    }

    var currentTimeSeconds: Double {
        guard isLoaded,
              let nodeTime = playerNode.lastRenderTime,
              let playerTime = playerNode.playerTime(forNodeTime: nodeTime) else {
            return seekOffsetSeconds
        }
        return max(0, seekOffsetSeconds + Double(playerTime.sampleTime) / max(sampleRate, 1))
    }

    var volume: Float {
        get { engine.mainMixerNode.outputVolume }
        set { engine.mainMixerNode.outputVolume = newValue }
    }
}
