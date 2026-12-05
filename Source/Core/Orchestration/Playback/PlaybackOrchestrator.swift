//
// PlaybackOrchestrator.swift
// Aural
// 
// Copyright © 2025 Kartik Venugopal. All rights reserved.
// 
// This software is licensed under the MIT software license.
//

import Foundation

class PlaybackOrchestrator: PlaybackOrchestratorProtocol {
    
    let player: DiscretePlayer
    let playQueue: PlayQueue
    let playbackPreferences: PlaybackPreferences
    
    var ui: PlaybackUI?
    
    init(player: DiscretePlayer, playQueue: PlayQueue, playbackPreferences: PlaybackPreferences) {
        
        self.player = player
        self.playQueue = playQueue
        self.playbackPreferences = playbackPreferences
    }
    
    func registerUI(ui: any PlaybackUI) {
        self.ui = ui
    }
    
    func deregisterUI(ui: any PlaybackUI) {
        
        if ui.id == self.ui?.id {
            self.ui = nil
        }
    }
    
    var state: PlaybackState {
        player.state
    }
    
    var isPlaying: Bool {
        state.isPlaying
    }
    
    var playbackPosition: PlaybackPosition? {
        player.seekPosition
    }
    
    var playingTrack: Track? {
        player.playingTrack
    }
    
    var playbackLoop: PlaybackLoop? {
        player.playbackLoop
    }
    
    var playbackLoopState: PlaybackLoopState {
        player.playbackLoopState
    }
}
