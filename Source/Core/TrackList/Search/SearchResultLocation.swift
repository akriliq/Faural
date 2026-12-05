//
//  SearchResultLocation.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//  

import Foundation

///
/// Encapsulates information used to locate a single search result within a playlist view.
///
class SearchResultLocation: Equatable {
    
    let scope: SearchScope
    
    // The track whose location is being described.
    var track: Track
    
    var description: String {
        ""
    }
    
    fileprivate init(scope: SearchScope, track: Track) {
        self.scope = scope
        self.track = track
    }
    
    static func == (lhs: SearchResultLocation, rhs: SearchResultLocation) -> Bool {
        lhs.scope == rhs.scope && lhs.track == rhs.track &&
            (lhs as? PlayQueueSearchResultLocation)?.playlistID == (rhs as? PlayQueueSearchResultLocation)?.playlistID &&
            (lhs as? PlayQueueSearchResultLocation)?.playlistEntryKey == (rhs as? PlayQueueSearchResultLocation)?.playlistEntryKey
    }
    
//    // Only for flat playlists.
//    var trackIndex: Int?
//    
//    // Only for grouping playlists.
//    var groupInfo: GroupedTrack?
//    
//    // Two locations are equal if they describe the location of the same track
//    public static func ==(lhs: SearchResultLocation, rhs: SearchResultLocation) -> Bool {
//        return lhs.track == rhs.track
//    }
}

class PlayQueueSearchResultLocation: SearchResultLocation {
    
    let index: Int
    
    let playlistID: UUID
    fileprivate let playlistEntryKey: URL?
    weak var playlist: PlayQueue?

    init(scope: SearchScope, track: Track, index: Int, playlist: PlayQueue) {
        
        self.index = index
        self.playlistID = playlist.playlistID
        self.playlistEntryKey = playlist.sequenceKey(at: index)
        self.playlist = playlist
        super.init(scope: scope, track: track)
    }

    func currentIndex(in playlist: PlayQueue) -> Int? {
        if let playlistEntryKey { return playlist.indexOfSequenceKey(playlistEntryKey) }
        return playlist.indexOfTrack(track)
    }
    
    override var description: String {
        "Play Queue: #\(index + 1)"
    }
}
