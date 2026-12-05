//
//  TableDragDropContext.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//  

import Cocoa

class TableDragDropContext {

    static var indices: IndexSet?
    static var data: Any?
    
    static weak var sourcePlaylist: PlayQueue?
    static var sourceTable: NSTableView?
    
    private static let dummyObject: [URL] = []
    
    static func reset() {
        
        indices = nil
        data = nil
        sourceTable = nil
        sourcePlaylist = nil
    }
    
    static func setIndicesAndData(_ indices: IndexSet, _ data: Any, from sourceTable: NSTableView, pasteboard: NSPasteboard) {
        
        // Do this to prevent the pasteboard from complaining when dragging / dropping.
        pasteboard.sourceIndexes = indices
        
        sourcePlaylist = nil
        Self.indices = indices
        Self.data = data
        Self.sourceTable = sourceTable
    }
    
    static func setData(_ data: Any, from sourceTable: NSTableView, pasteboard: NSPasteboard) {
        
        // Do this to prevent the pasteboard from complaining when dragging / dropping.
        pasteboard.sourceIndexes = .empty
        sourcePlaylist = nil
        
        Self.data = data
        Self.sourceTable = sourceTable
    }
}

/// Shared validation for Favorites transfers. Bookmarks only supports local reordering.
enum SpecialPlaylistDragDrop {
    static func source(in info: NSDraggingInfo) -> PlayQueue? {
        guard let table = info.draggingSource as? NSTableView,
              table === TableDragDropContext.sourceTable else { return nil }
        return TableDragDropContext.sourcePlaylist
    }

    static func operation(_ info: NSDraggingInfo, to destination: PlayQueue) -> NSDragOperation {
        guard let source = source(in: info), source !== destination,
              !source.isBeingModified, !destination.isBeingModified,
              !player.isInGaplessPlaybackMode else { return [] }
        if destination.kind == .favorites, !source.isSpecial,
           let tracks = TableDragDropContext.data as? [Track], !tracks.isEmpty { return .copy }
        if source.kind == .favorites, !destination.isSpecial,
           let items = TableDragDropContext.data as? [SpecialPlaylistItem], !items.isEmpty {
            return NSEvent.modifierFlags.contains(.command) ? .move : .copy
        }
        return []
    }

    static func accept(_ info: NSDraggingInfo, to destination: PlayQueue, at position: Int? = nil) -> Bool {
        let operation = operation(info, to: destination)
        guard !operation.isEmpty, let source = source(in: info) else { return false }
        if destination.kind == .favorites, let tracks = TableDragDropContext.data as? [Track] {
            playlistCatalog.addFavoriteTracks(tracks, at: position)
        } else if let items = TableDragDropContext.data as? [SpecialPlaylistItem] {
            playlistCatalog.copySpecialItems(items, from: source, to: destination,
                                            move: operation == .move, atPosition: position)
        } else { return false }
        return true
    }
}
