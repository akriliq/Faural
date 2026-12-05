//
//  SpectrogramFFTData.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//
import Foundation

final class SpectrogramFFTData {

    struct Band {
        let bins: Range<Int>
        var maxVal: Float = 0
    }

    private var fft: FFT?
    private(set) var bands: [Band] = []

    var numberOfBands: Int = 10 {
        didSet {rebuildBands()}
    }

    func setUp(fft: FFT, numberOfBands: Int) {
        self.fft = fft
        self.numberOfBands = numberOfBands
    }

    private func rebuildBands() {
        guard let fft else {return}
        let centers: [Float]
        let edgeRatio: Float
        if numberOfBands == 31 {
            centers = [20, 25, 31.5, 40, 50, 63, 80, 100, 125, 160, 200, 250, 315, 400, 500,
                       630, 800, 1000, 1250, 1600, 2000, 2500, 3150, 4000, 5000, 6300, 8000,
                       10000, 12500, 16000, 20000]
            edgeRatio = pow(2, 1.0 / 6)
        } else {
            centers = [31, 63, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
            edgeRatio = sqrt(2)
        }
        var lowerBin = fft.binIndex(atOrAbove: centers[0] / edgeRatio)
        bands = centers.map { frequency in
            let upperBin = fft.binIndex(atOrAbove: frequency * edgeRatio)
            let band = Band(bins: lowerBin..<upperBin)
            lowerBin = upperBin
            return band
        }
    }

    func update(with fft: FFT) {
        for index in bands.indices {
            bands[index].maxVal = fft.peakMagnitude(in: bands[index].bins)
        }
    }
}
