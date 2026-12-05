//
//  HistoryPreferences.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//
import Foundation

///
/// Encapsulates all user preferences pertaining to the track history lists.
///
class HistoryPreferences {
    
    @UserPreference(key: "history.recentItems.listSize", defaultValue: 50)
    private var recentItemsLimit: Int

    var recentItemsListSize: Int? {
        get { recentItemsLimit > 0 ? recentItemsLimit : nil }
        set { recentItemsLimit = newValue ?? 0 }
    }
    
    init(legacyPreferences: LegacyHistoryPreferences?) {
        legacyPreferences?.deleteAll()
    }
}

// TODO: ???
enum TrackListMenuItemAction: String, Codable {
    
    case enqueue
    case enqueueAndPlay
}
