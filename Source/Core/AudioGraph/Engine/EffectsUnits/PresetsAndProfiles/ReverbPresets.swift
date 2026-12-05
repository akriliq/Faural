//
//  ReverbPresets.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//
import Foundation

///
/// Manages a mapped collection of presets that can be applied to the Reverb effects unit.
///
class ReverbPresets: EffectsUnitPresets<ReverbPreset> {
    
    func initialize(persistentState: ReverbUnitPersistentState?) {
        
        let userDefinedPresets = (persistentState?.userPresets ?? []).compactMap {ReverbPreset(persistentState: $0)}
        let systemDefinedPresets = ReverbSpace.allCases.map {
            ReverbPreset(name: $0.description, state: .active, space: $0,
                         amount: AudioGraphDefaults.reverbAmount, systemDefined: true)
        }
        super.initialize(systemDefinedObjects: systemDefinedPresets, userDefinedObjects: userDefinedPresets)
    }
}

///
/// Represents a single Reverb effects unit preset.
///
class ReverbPreset: EffectsUnitPreset {
    
    let space: ReverbSpace
    let amount: Float
    
    init(name: String, state: EffectsUnitState, space: ReverbSpace, amount: Float, systemDefined: Bool) {
        
        self.space = space
        self.amount = amount
        super.init(name: name, state: state, systemDefined: systemDefined)
    }
    
    init?(persistentState: ReverbPresetPersistentState) {
        
        guard let name = persistentState.name, let unitState = persistentState.state,
              let space = persistentState.space,
              let amount = persistentState.amount else {return nil}
        
        self.space = space
        self.amount = amount
        
        super.init(name: name, state: unitState, systemDefined: false)
    }
}
