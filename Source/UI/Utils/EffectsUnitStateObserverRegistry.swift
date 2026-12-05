//
//  EffectsUnitStateObserverRegistry.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//  

import Foundation
import Cocoa

class EffectsUnitStateObserverRegistry {
    
    static let shared: EffectsUnitStateObserverRegistry = .init()
    
    private var registry: [EffectsUnitType: [FXUnitStateObserver]] = [:]
    private var observedNativeUnits: [EffectsUnitType: EffectsUnitProtocol] = [:]
    
    // AU ID -> Observer
    private var auRegistry: [String: [FXUnitStateObserver]] = [:]
    
    private var auCompositeStateObservers: [FXUnitStateObserver] = []
    private var reverseRegistry: [NSObject: any EffectsUnitProtocol] = [:]
    
    private var auReverseRegistry: [NSObject: String] = [:]
    
    private init() {}

    var compositeAUState: EffectsUnitState {audioGraph.audioUnitsState}

    private func observeNativeUnit(_ unit: EffectsUnitProtocol) {
        let type = unit.unitType
        guard observedNativeUnits[type] !== unit else {return}

        observedNativeUnits[type] = unit
        unit.observeState { [weak self, weak unit] _ in
            self?.updateOnMain { [weak self, weak unit] in
                guard let self, let unit, self.observedNativeUnits[type] === unit else {return}
                for observer in self.registry[type] ?? [] {
                    observer.unitStateChanged(to: unit.state)
                }
            }
        }
    }

    func observeAU(_ au: HostedAudioUnitProtocol) {
        au.observeState { [weak self, weak au] _ in
            self?.updateOnMain { [weak self, weak au] in
                guard let self, let au else {return}
                for observer in self.auRegistry[au.id] ?? [] {
                    observer.unitStateChanged(to: au.state)
                }
                self.compositeAUStateUpdated()
            }
        }
    }

    private func updateOnMain(_ update: @escaping () -> Void) {
        if Thread.isMainThread {
            update()
        } else {
            DispatchQueue.main.async(execute: update)
        }
    }

    func compositeAUStateUpdated() {
        guard !auCompositeStateObservers.isEmpty else {return}

        let newCompositeAUState = compositeAUState
        
        for observer in auCompositeStateObservers {
            observer.unitStateChanged(to: newCompositeAUState)
        }
    }
    
    func registerObservers(_ observers: [FXUnitStateObserver], forFXUnit fxUnit: any EffectsUnitProtocol) {
        
        for observer in observers {
            registerObserver(observer, forFXUnit: fxUnit)
        }
    }
    
    func registerObserver(_ observer: FXUnitStateObserver, forFXUnit fxUnit: any EffectsUnitProtocol) {
        
        let unitType = fxUnit.unitType
        
        if unitType != .au {
            observeNativeUnit(fxUnit)
            
            if registry[unitType] == nil {
                registry[unitType] = []
            }
            
            registry[unitType]!.append(observer)
            
            if let object = observer as? NSObject {
                reverseRegistry[object] = fxUnit
            }
            
        } else {
            
            guard let auDelegate = fxUnit as? HostedAudioUnitProtocol else {return}
            
            if auRegistry[auDelegate.id] == nil {
                auRegistry[auDelegate.id] = []
            }
            
            auRegistry[auDelegate.id]!.append(observer)
            
            if let object = observer as? NSObject {
                auReverseRegistry[object] = auDelegate.id
            }
        }
        
        observer.unitStateChanged(to: fxUnit.state)
    }
    
    func registerAUCompositeStateObserver(_ observer: FXUnitStateObserver) {
        
        auCompositeStateObservers.append(observer)
        
        if let object = observer as? NSObject {
            auReverseRegistry[object] = "_composite_"
        }
        
        observer.unitStateChanged(to: compositeAUState)
    }
    
    func currentState(forObserver observer: FXUnitStateObserver) -> EffectsUnitState {
        
        guard let object = observer as? NSObject else {return .bypassed}
        
        if let state = reverseRegistry[object]?.state {
            return state
        }
        
        if let auID = auReverseRegistry[object] {
            if auID == "_composite_" {
                return compositeAUState
            }
            return audioGraph.audioUnits.first(where: {$0.id == auID})?.state ?? .bypassed
        }

        return .bypassed
    }
    
    func removeNativeAndCompositeObservers(_ observers: [EffectsUnitTabButton]) {
        for observer in observers {
            if let unit = reverseRegistry.removeValue(forKey: observer) {
                registry[unit.unitType]?.removeAll { $0 === observer }
            }
            if auReverseRegistry.removeValue(forKey: observer) != nil {
                auCompositeStateObservers.removeAll { $0 === observer }
            }
        }
    }

    func removeAllObservers() {
        
        registry.removeAll()
        reverseRegistry.removeAll()
        
        auRegistry.removeAll()
        auReverseRegistry.removeAll()
        auCompositeStateObservers.removeAll()
    }
}

let fxUnitStateObserverRegistry: EffectsUnitStateObserverRegistry = .shared

protocol FXUnitStateObserver: AnyObject {
    
    func unitStateChanged(to newState: EffectsUnitState)
    
    func redraw()
}

extension FXUnitStateObserver {
    
    func unitStateChanged(to newState: EffectsUnitState) {
        redraw()
    }
    
    func redraw() {}
}

protocol TintableFXUnitStateObserver: FXUnitStateObserver {
    
    var contentTintColor: NSColor? {get set}
}

extension TintableFXUnitStateObserver {
    
    func unitStateChanged(to newState: EffectsUnitState) {
        contentTintColor = systemColorScheme.colorForEffectsUnitState(newState)
    }
}

protocol TextualFXUnitStateObserver: FXUnitStateObserver {
    
    var textColor: NSColor? {get set}
}

extension TextualFXUnitStateObserver {
    
    func unitStateChanged(to newState: EffectsUnitState) {
        textColor = systemColorScheme.colorForEffectsUnitState(newState)
    }
    
    func colorForCurrentStateChanged(to newColor: NSColor) {
        textColor = newColor
    }
}
