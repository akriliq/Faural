//
//  Visualizer.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//  
import AVFoundation

/// Reads PCM from the audio graph and updates the visualization on the main run loop.
final class Visualizer {

    private let fft: FFT
    private let render: (_ formatChanged: Bool) -> Void
    private var timer: Timer?

    init(fft: FFT, render: @escaping (_ formatChanged: Bool) -> Void) {
        self.fft = fft
        self.render = render
    }

    func startAnalysis() {
        guard timer == nil else {return}

        let input = VisualizationSamples()
        guard audioGraph.installVisualizationTap(input.append) else {return}

        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            guard let self, let frame = input.takeFrame() else {return}
            let formatChanged = self.fft.sampleRate != frame.sampleRate
            self.fft.analyze(samples: frame.samples, sampleRate: frame.sampleRate)
            self.render(formatChanged)
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func stopAnalysis() {
        guard let timer else {return}
        timer.invalidate()
        self.timer = nil
        audioGraph.removeVisualizationTap()
    }
}

/// Holds one FFT frame. The tap never waits for the main thread and never retains the engine's buffer.
private final class VisualizationSamples {

    private let lock = NSLock()
    private var samples = [Float](repeating: 0, count: FFT.frameCount)
    private var count = 0
    private var sampleRate: Float = 0

    func append(_ buffer: AVAudioPCMBuffer) {
        let sampleRate = Float(buffer.format.sampleRate)
        let channelCount = Int(buffer.format.channelCount)
        guard sampleRate.isFinite, sampleRate > 0, channelCount > 0,
              buffer.frameLength > 0, let channels = buffer.floatChannelData, lock.try() else {return}
        defer {lock.unlock()}

        if self.sampleRate != sampleRate {
            self.sampleRate = sampleRate
            count = 0
        }

        let frameCount = min(Int(buffer.frameLength), samples.count - count)
        let stride = buffer.stride
        for frame in 0..<frameCount {
            let index = frame * stride
            var sample: Float = 0
            for channel in 0..<channelCount {
                sample += channels[channel][index]
            }
            samples[count + frame] = sample / Float(channelCount)
        }
        count += frameCount
    }

    func takeFrame() -> (samples: [Float], sampleRate: Float)? {
        lock.lock()
        defer {lock.unlock()}

        guard count == samples.count else {return nil}
        count = 0
        // Copy on the main thread so the tap always writes into its preallocated storage.
        return (samples.withUnsafeBufferPointer {Array($0)}, sampleRate)
    }
}
