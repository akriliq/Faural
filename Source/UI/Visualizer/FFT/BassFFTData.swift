//
//  BassFFTData.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//
final class BassFFTData {

    private let maxBassFrequency: Float = 160
    private var bins: Range<Int> = 0..<1
    private(set) var peakBassMagnitude: Float = 0

    func setUp(for fft: FFT) {
        bins = 0..<fft.binIndex(atOrAbove: maxBassFrequency)
    }

    func update(with fft: FFT) {
        peakBassMagnitude = fft.peakMagnitude(in: bins)
    }
}
