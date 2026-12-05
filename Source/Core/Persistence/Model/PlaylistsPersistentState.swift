//
//  PlaylistPersistentState.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//
import Foundation

///
/// Persistent state for all playlists.
///
/// - SeeAlso:  `PlaylistsManager`
///
struct PlaylistsPersistentState: Codable {

    let playlists: [PlaylistPersistentState]?

    var selectedPlaylistID: UUID? = nil
    var lastTrack: PlaylistCatalog.LastTrack? = nil

    func playlistByName(_ name: String) -> PlaylistPersistentState? {
        playlists?.first(where: {$0.name == name})
    }
}

///
/// Persistent state for a single playlist.
///
/// - SeeAlso:  `Playlist`
///
struct PlaylistPersistentState: Codable {
    
    let name: String?
    
    // List of track files (as URL paths).
    let tracks: [URL]?
    
    let dateCreated: Date?
    var id: UUID? = nil
    var cueSheetMetadata: [URL: CueSheetMetadata]? = nil
}
