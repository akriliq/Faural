//
//  AppDelegate+TearDown.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//  

import Foundation

fileprivate var recurringPersistenceOpQueue: OperationQueue = OperationQueue(opCount: 1, qos: .background)

fileprivate var tearDownOpQueue: OperationQueue = OperationQueue(opCount: 2, qos: .userInteractive)

extension AppDelegate {
    
    // Called when app exits
    func tearDown() {
        
        // App state persistence and shutting down the audio engine can be performed concurrently
        // on two background threads to save some time when exiting the app.
        
        // Persist the shared settings with track-specific overrides removed.
        audioGraph.restoreSystemSoundProfile()
        let _persistentStateOnExit = persistentStateOnExit
        
        tearDownOpQueue.addOperations([
            
            // Persist app state to disk.
            BlockOperation {
                
                recurringPersistenceOpQueue.waitUntilAllOperationsAreFinished()
                persistenceManager.save(persistentState: _persistentStateOnExit)
            },
            
            // Tear down the player and audio engine.
            BlockOperation {
                
                player.tearDown()
                soundOrch.tearDown()
            },
            
            // Metadata state
            BlockOperation {
                persistenceManager.save(metadataState: metadataRegistry.persistentState)
            }
            
        ], waitUntilFinished: true)
    }
}
