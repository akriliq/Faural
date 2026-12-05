//
// PlayQueueContainerViewController+PlayQueueObserver.swift
// Aural
// 
// Copyright © 2025 Kartik Venugopal. All rights reserved.
// 
// This software is licensed under the MIT software license.
// See the file "LICENSE" in the project root directory for license terms.
//

import AppKit

extension PlayQueueContainerViewController: PlayQueueUIObserver {
    
    var id: String {
        className
    }
    
    func startedAddingTracks(in queue: PlayQueue, params: PlayQueueTrackLoadParams, completionHandler: @escaping () -> Void) {
        
        DispatchQueue.main.async {
            
            if queue === self.displayedPlaylist { self.doStartedAddingTracks() }
            completionHandler()
        }
    }
    
    func doStartedAddingTracks() {
        progressSpinner.animate()
    }
    
    func addedTracks(from queue: PlayQueue, _ tracks: [Track], at trackIndices: IndexSet, params: PlayQueueTrackLoadParams, completionHandler: @escaping () -> Void) {
        
        DispatchQueue.main.async {
            
            if queue === self.displayedPlaylist {
                self.controllers.forEach { $0.tracksAdded(at: trackIndices) }
                self.updateSummary()
            }
            
            completionHandler()
        }
    }
    
    func doneAddingTracks(in queue: PlayQueue, urls: [URL], params: PlayQueueTrackLoadParams, completionHandler: @escaping () -> Void) {
        
        DispatchQueue.main.async {
            
            if queue === self.displayedPlaylist { self.progressSpinner.dismiss() }
            completionHandler()
        }
    }
}
