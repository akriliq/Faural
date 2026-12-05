//
//  FFT.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//
import Accelerate
import Foundation

/// Performs FFT computations on complete mono PCM frames on the main thread.
final class FFT {

    private static let log2Size: vDSP_Length = 11
    static let frameCount = 1 << log2Size

    private let setup = vDSP_create_fftsetup(log2Size, FFTRadix(kFFTRadix2))
    private var window = [Float](repeating: 0, count: frameCount)
    private var windowedSamples = [Float](repeating: 0, count: frameCount)
    private var real = [Float](repeating: 0, count: frameCount / 2)
    private var imaginary = [Float](repeating: 0, count: frameCount / 2)
    private var magnitudes = [Float](repeating: 0, count: frameCount / 2)
    private var normalizedMagnitudes = [Float](repeating: 0, count: frameCount / 2)

    private(set) var sampleRate: Float = 44_100
    private var frequencyInterval: Float {sampleRate / Float(Self.frameCount)}
    private var binCount: Int {normalizedMagnitudes.count}

    init() {
        vDSP_hann_window(&window, vDSP_Length(Self.frameCount), Int32(vDSP_HANN_NORM))
    }

    deinit {
        if let setup {
            vDSP_destroy_fftsetup(setup)
        }
    }

    func analyze(samples: [Float], sampleRate: Float) {
        guard let setup, samples.count == Self.frameCount, sampleRate.isFinite, sampleRate > 0 else {return}
        self.sampleRate = sampleRate
        let binCount = vDSP_Length(self.binCount)
        vDSP_vmul(samples, 1, window, 1, &windowedSamples, 1, vDSP_Length(Self.frameCount))

        real.withUnsafeMutableBufferPointer { real in
            imaginary.withUnsafeMutableBufferPointer { imaginary in
                var output = DSPSplitComplex(realp: real.baseAddress!, imagp: imaginary.baseAddress!)
                windowedSamples.withUnsafeBufferPointer { input in
                    input.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: Int(binCount)) {
                        vDSP_ctoz($0, 2, &output, 1, binCount)
                    }
                }
                vDSP_fft_zrip(setup, &output, 1, Self.log2Size, FFTDirection(FFT_FORWARD))

                // The packed real FFT stores the Nyquist component in the imaginary part of bin zero.
                output.imagp[0] = 0
                vDSP_zvmags(&output, 1, &magnitudes, 1, binCount)
            }
        }

        var reference: Float = 0.1
        var scale: Float = 1.0 / 150.0
        normalizedMagnitudes.withUnsafeMutableBufferPointer { output in
            let values = output.baseAddress!
            vDSP_vthr(magnitudes, 1, &reference, values, 1, binCount)
            vDSP_vdbcon(values, 1, &reference, values, 1, binCount, 0)
            vDSP_vsmul(values, 1, &scale, values, 1, binCount)
        }
    }

    func binIndex(atOrAbove frequency: Float) -> Int {
        Int(min(Float(binCount), (frequency / frequencyInterval).rounded(.up)))
    }

    func peakMagnitude(in bins: Range<Int>) -> Float {
        guard !bins.isEmpty else {return 0}
        var peak: Float = 0
        normalizedMagnitudes.withUnsafeBufferPointer { values in
            vDSP_maxv(values.baseAddress!.advanced(by: bins.lowerBound), 1, &peak, vDSP_Length(bins.count))
        }
        return peak.isFinite ? min(1, max(0, peak)) : 0
    }
}
