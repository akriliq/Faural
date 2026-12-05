//
// PlaybackOrchestrator+Sequencing.swift
// Aural
// 
// Copyright © 2025 Kartik Venugopal. All rights reserved.
// 
// This software is licensed under the MIT software license.
// See the file "LICENSE" in the project root directory for license terms.
//

import Foundation

extension PlaybackOrchestrator {
    
    var repeatMode: RepeatMode {
        player.sourceQueue.repeatMode
    }
    
    func toggleRepeatMode() {
        
        let modes = player.sourceQueue.toggleRepeatMode()
        ui?.repeatAndShuffleModesChanged(newRepeatMode: modes.repeatMode, newShuffleMode: modes.shuffleMode)
    }
    
    func setRepeatMode(_ repeatMode: RepeatMode) {
        
        let modes = player.sourceQueue.setRepeatMode(repeatMode)
        ui?.repeatAndShuffleModesChanged(newRepeatMode: modes.repeatMode, newShuffleMode: modes.shuffleMode)
    }
    
    var shuffleMode: ShuffleMode {
        player.sourceQueue.shuffleMode
    }
    
    func toggleShuffleMode() {
        
        let modes = player.sourceQueue.toggleShuffleMode()
        ui?.repeatAndShuffleModesChanged(newRepeatMode: modes.repeatMode, newShuffleMode: modes.shuffleMode)
    }
    
    func setShuffleMode(_ shuffleMode: ShuffleMode) {
        
        let modes = player.sourceQueue.setShuffleMode(shuffleMode)
        ui?.repeatAndShuffleModesChanged(newRepeatMode: modes.repeatMode, newShuffleMode: modes.shuffleMode)
    }
}
