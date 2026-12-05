//
//  TimeStretchUnit.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//
import AVFoundation

///
/// An effects unit that applies a "time stretch" effect to an audio signal,
/// i.e. changes the playback rate of the signal. Optionally, the pitch of the input signal can also be
/// adjusted, thus syncing the pitch and playback rate.
///
/// - SeeAlso: `TimeUnitProtocol`
///
class TimeStretchUnit: EffectsUnit, TimeStretchUnitProtocol {
    
    private let node: VariableRateNode = .init()
    let presets: TimeStretchPresets = .init()
    
    let minRate: Float = 1.0/4
    let maxRate: Float = 4
    private lazy var rateRange: ClosedRange<Float> = minRate...maxRate
    
    init(persistentState: TimeStretchUnitPersistentState? = nil) {
        super.init(unitType: .time, unitState: persistentState?.state ?? .bypassed,
                   renderQuality: persistentState?.renderQuality)

        if let rate = persistentState?.rate { self.rate = rate }
        if let shiftPitch = persistentState?.shiftPitch { self.shiftPitch = shiftPitch }
    }
    
    override var avNodes: [AVAudioNode] {node.avNodes}

    var rate: Float {
        
        get {node.rate}
        set {node.rate = newValue.clamped(to: rateRange)}
    }
    
    var effectiveRate: Float {
        isActive ? rate : 1.0
    }
    
    var shiftPitch: Bool {
        
        get {node.shiftPitch}
        set {node.shiftPitch = newValue}
    }
    
    var pitch: Float {
        node.pitch
    }
    
    override func stateChanged() {
        
        super.stateChanged()
        node.bypass = !isActive
    }
    
    func increaseRate(by increment: Float, ensureActive: Bool) -> Float {
        
        if ensureActive {
            ensureActiveAndReset()
        }
        
        rate = (rate + increment).clamped(to: rateRange)
        return rate
    }
    
    func decreaseRate(by decrement: Float, ensureActive: Bool) -> Float {
        
        if ensureActive {
            ensureActiveAndReset()
        }
        
        rate = (rate - decrement).clamped(to: rateRange)
        return rate
    }
    
    override func savePreset(named presetName: String) {
        
        let newPreset = TimeStretchPreset(name: presetName, state: .active, rate: node.rate,
                                          shiftPitch: node.shiftPitch, systemDefined: false)
        presets.addObject(newPreset)
    }
    
    override func applyPreset(named presetName: String) {
        
        if let preset = presets.object(named: presetName) {
            applyPreset(preset)
        }
    }
    
    override func applyPreset(_ preset: EffectsUnitPreset) {
        guard let preset = preset as? TimeStretchPreset else {return}
        applyPreset(preset)
        state = preset.state == .suppressed ? .active : preset.state
    }

    func applyPreset(_ preset: TimeStretchPreset) {
        
        rate = preset.rate
        shiftPitch = preset.shiftPitch
    }
    
    override func reset() {
        node.rate = 1
    }
    
    var settingsAsPreset: TimeStretchPreset {
        
        TimeStretchPreset(name: "timeSettings", state: state, rate: rate,
                          shiftPitch: shiftPitch, systemDefined: false)
    }
    
    var persistentState: TimeStretchUnitPersistentState {

        TimeStretchUnitPersistentState(state: state,
                                       userPresets: presets.userDefinedObjects.map {TimeStretchPresetPersistentState(preset: $0)},
                                       renderQuality: renderQualityPersistentState,
                                       rate: rate,
                                       shiftPitch: shiftPitch)
    }
}
