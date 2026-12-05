//
// AudioGraph+SoundProfiles.swift
// Aural
// 
// Copyright © 2025 Kartik Venugopal. All rights reserved.
// 
// This software is licensed under the MIT software license.
// See the file "LICENSE" in the project root directory for license terms.
//

import Foundation

extension AudioGraph {
    
    func applySoundProfile(_ profile: SoundProfile) {
        
        self.volume = profile.volume
        self.pan = profile.pan
        if (masterUnit.state == .active) != (profile.effects.state == .active) {
            _ = masterUnit.toggleState()
        }
        masterUnit.applyPreset(profile.effects)
    }
    
    func captureSystemSoundProfile() {
        
        soundProfiles.systemProfile = SoundProfile(file: URL(fileURLWithPath: "system"),
                                                   volume: volume,
                                                   pan: pan,
                                                   effects: settingsAsMasterPreset)
    }
    
    func restoreSystemSoundProfile() {
        
        guard let systemSoundProfile = soundProfiles.systemProfile else {return}
        
        soundProfiles.systemProfile = nil
        applySoundProfile(systemSoundProfile)
    }

    func applySoundProfileBeforePlayback(_ notification: PreTrackPlaybackNotification) {
        let profile = notification.newTrack.flatMap { soundProfiles[$0] }
        guard profile != nil || soundProfiles.systemProfile != nil else {return}

        restoreSystemSoundProfile()
        if let profile {
            captureSystemSoundProfile()
            applySoundProfile(profile)
        }

        messenger.publish(.Effects.unitStateChanged)
        messenger.publish(.Effects.updateEffectsUnitView, payload: EffectsUnitType.master)
        messenger.publish(.Effects.playbackRateChanged, payload: timeStretchUnit.effectiveRate)
    }

    func saveSoundProfileForCurrentTrack() {
        guard let track = playbackQueue.currentTrack else {return}
        soundProfiles[track] = SoundProfile(file: track.file, volume: volume, pan: pan, effects: settingsAsMasterPreset)
    }

    func deleteSoundProfileForCurrentTrack() {
        guard let track = playbackQueue.currentTrack else {return}
        soundProfiles.removeFor(track)
    }
}
