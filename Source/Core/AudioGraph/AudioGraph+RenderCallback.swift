//
// AudioGraph+RenderCallback.swift
// Aural
// 
// Copyright © 2025 Kartik Venugopal. All rights reserved.
// 
// This software is licensed under the MIT software license.
// See the file "LICENSE" in the project root directory for license terms.
//

import AVFoundation

extension AudioGraph {

    func installVisualizationTap(_ onBuffer: @escaping (AVAudioPCMBuffer) -> Void) -> Bool {
        let mixer = engine.mainMixerNode
        let format = mixer.outputFormat(forBus: 0)
        guard format.sampleRate.isFinite, format.sampleRate > 0, format.channelCount > 0,
              format.commonFormat == .pcmFormatFloat32 else {return false}

        let bufferSize = AVAudioFrameCount((format.sampleRate / 10).rounded(.up))
        mixer.installTap(onBus: 0, bufferSize: bufferSize, format: nil) { buffer, _ in
            onBuffer(buffer)
        }
        return true
    }

    func removeVisualizationTap() {
        engine.mainMixerNode.removeTap(onBus: 0)
    }
}
