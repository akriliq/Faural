//
// SoundOrchestrator.swift
// Aural
// 
// Copyright © 2025 Kartik Venugopal. All rights reserved.
// 
// This software is licensed under the MIT software license.
// See the file "LICENSE" in the project root directory for license terms.
//

import Foundation

class SoundOrchestrator: SoundOrchestratorProtocol {
    
    private var audioGraph: AudioGraphProtocol
    let soundPreferences: SoundPreferences
    
    var uis: [SoundUI] = []
    
    init(audioGraph: AudioGraphProtocol, soundPreferences: SoundPreferences) {
        self.audioGraph = audioGraph
        self.soundPreferences = soundPreferences
    }
    
    func registerUI(ui: any SoundUI) {
        
        if !uis.contains(where: {$0.id == ui.id}) {
            uis.append(ui)
        }
    }
    
    func deregisterUI(ui: any SoundUI) {
        uis.removeAll(where: {$0.id == ui.id})
    }
    
    var volume: Float {
        
        get {audioGraph.volume * SoundUnits.uiVolumeFactor}
        
        set {
            audioGraph.volume = (newValue * SoundUnits.volumeFactor).clamped(to: SoundUnits.volumeRange)
            for ui in uis {ui.volumeChanged(newVolume: volume, displayedVolume: displayedVolume, muted: muted)}
        }
    }
    
    var displayedVolume: String {
        ValueFormatter.formatVolume(volume)
    }
    
    func increaseVolume(inputMode: UserInputMode) {
        
        let delta = inputMode == .discrete ? soundPreferences.volumeDelta : soundPreferences.volumeDelta_continuous
        volume += delta
    }
    
    func decreaseVolume(inputMode: UserInputMode) {
        
        let delta = inputMode == .discrete ? soundPreferences.volumeDelta : soundPreferences.volumeDelta_continuous
        volume -= delta
    }
    
    var pan: Float {
        
        get {audioGraph.pan * SoundUnits.uiPanFactor}
        
        set {
            audioGraph.pan = (newValue * SoundUnits.panFactor).clamped(to: SoundUnits.panRange)
            for ui in uis {ui.panChanged(newPan: pan, displayedPan: displayedPan)}
        }
    }
    
    var displayedPan: String {
        ValueFormatter.formatPan(pan)
    }
    
    func panLeft() {
        pan -= soundPreferences.panDelta
    }
    
    func panRight() {
        pan += soundPreferences.panDelta
    }
    
    var muted: Bool {
        
        get {audioGraph.muted}
        
        set {
            audioGraph.muted = newValue
            for ui in uis {ui.mutedChanged(newMuted: muted, volume: volume, displayedVolume: displayedVolume)}
        }
    }
    
    func toggleMuted() {
        muted.toggle()
    }
    
    func tearDown() {
        audioGraph.tearDown()
    }
}
