//
//  EQUnit.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//
import AVFoundation

///
/// An Equalizer effects unit that controls the volume of sound in
/// different frequency bands. So, it can emphasize or suppress bass (low frequencies),
/// vocals (mid frequencies), or treble (high frequencies).
///
/// - SeeAlso: `EQUnitProtocol`
///
class EQUnit: EffectsUnit, EQUnitProtocol {
    
    private let node: FifteenBandEQNode = .init()
    let presets: EQPresets = .init()
    
    init(persistentState: EQUnitPersistentState? = nil) {
        super.init(unitType: .eq, unitState: persistentState?.state ?? .bypassed,
                   renderQuality: persistentState?.renderQuality)

        if let gain = persistentState?.globalGain { globalGain = gain }
        if let gains = persistentState?.bands { bands = Array(gains.prefix(node.numberOfBands)) }
    }
    
    override func stateChanged() {
        
        super.stateChanged()
        node.bypass = !isActive
    }
    
    var globalGain: Float {
        
        get {node.globalGain}
        set {node.globalGain = newValue}
    }
    
    var bands: [Float] {
        
        get {node.bandGains}
        set {node.bandGains = newValue}
    }
    
    override var avNodes: [AVAudioNode] {[node]}
    
    subscript(_ index: Int) -> Float {
        
        get {node[index]}
        set {node[index] = newValue}
    }
    
    func increaseBass(by increment: Float) -> [Float] {
        
        ensureActiveAndReset()
        return node.increaseBass(by: increment)
    }
    
    func decreaseBass(by decrement: Float) -> [Float] {
        
        ensureActiveAndReset()
        return node.decreaseBass(by: decrement)
    }
    
    func increaseMids(by increment: Float) -> [Float] {
        
        ensureActiveAndReset()
        return node.increaseMids(by: increment)
    }
    
    func decreaseMids(by decrement: Float) -> [Float] {
        
        ensureActiveAndReset()
        return node.decreaseMids(by: decrement)
    }
    
    func increaseTreble(by increment: Float) -> [Float] {
        
        ensureActiveAndReset()
        return node.increaseTreble(by: increment)
    }
    
    func decreaseTreble(by decrement: Float) -> [Float] {
        
        ensureActiveAndReset()
        return node.decreaseTreble(by: decrement)
    }
    
    override func savePreset(named presetName: String) {
        
        let newPreset = EQPreset(name: presetName, state: .active, bands: bands, globalGain: globalGain, systemDefined: false)
        presets.addObject(newPreset)
    }
    
    override func applyPreset(named presetName: String) {
        
        if let preset = presets.object(named: presetName) {
            applyPreset(preset)
        }
    }
    
    override func applyPreset(_ preset: EffectsUnitPreset) {
        guard let preset = preset as? EQPreset else {return}
        applyPreset(preset)
        state = preset.state == .suppressed ? .active : preset.state
    }

    func applyPreset(_ preset: EQPreset) {
        
        bands = (0..<node.numberOfBands).map { index in
            preset.bands.indices.contains(index) ? preset.bands[index] : AudioGraphDefaults.eqBandGain
        }
        globalGain = preset.globalGain
    }
    
    var settingsAsPreset: EQPreset {
        EQPreset(name: "eqSettings", state: state, bands: bands, globalGain: globalGain, systemDefined: false)
    }
    
    override func reset() {
        
        self.globalGain = 0
        self.bands = [Float].init(repeating: 0, count: node.numberOfBands)
    }
    
    var persistentState: EQUnitPersistentState {

        EQUnitPersistentState(state: state,
                              userPresets: presets.userDefinedObjects.map {EQPresetPersistentState(preset: $0)},
                              renderQuality: renderQualityPersistentState,
                              globalGain: globalGain,
                              bands: bands)
    }
}
