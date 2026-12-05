//
// PlayQueueTabularViewController+TableViewDelegate.swift
// Aural
// 
// Copyright © 2025 Kartik Venugopal. All rights reserved.
// 
// This software is licensed under the MIT software license.
// See the file "LICENSE" in the project root directory for license terms.
//

import AppKit

extension PlayQueueTabularViewController {
    
    override func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        
        guard let track = trackList[row], let column = tableColumn?.identifier else {return nil}
        
        let builder = TableCellBuilder()
        
        switch column {
            
        case .cid_index:
            
            if track == displayedPlaylist.currentTrack {
                builder.withImage(image: .imgPlayFilled, inColor: systemColorScheme.activeControlColor)
                
            } else {
                builder.withText(text: "\(row + 1)",
                                        inFont: systemFontScheme.normalFont, andColor: systemColorScheme.tertiaryTextColor,
                                        selectedTextColor: systemColorScheme.tertiarySelectedTextColor,
                                        bottomYOffset: systemFontScheme.tableYOffset)
            }
            
        case .cid_fileName, .cid_title:
            guard let text = PlayQueueTableColumn.text(for: track, column: column) else { return nil }
            builder.withPrimaryText(text)

        case .cid_duration:
            
            builder.withText(text: ValueFormatter.formatSecondsToHMS(track.duration),
                                    inFont: systemFontScheme.normalFont, andColor: systemColorScheme.tertiaryTextColor,
                                    selectedTextColor: systemColorScheme.tertiarySelectedTextColor,
                                    bottomYOffset: systemFontScheme.tableYOffset)
            
        default:
            guard let text = PlayQueueTableColumn.text(for: track, column: column) else { return nil }
            builder.withSecondaryText(text)
        }
        
        return builder.buildCell(forTableView: tableView, forColumnWithId: column, inRow: row)
    }
    
    func tableView(_ tableView: NSTableView, shouldReorderColumn columnIndex: Int, toColumn newColumnIndex: Int) -> Bool {
        tableView.tableColumns[columnIndex].identifier != .cid_index && newColumnIndex != 0
    }
    
    func tableViewColumnDidMove(_ notification: Notification) {
        
        if columnsRestored {
            saveColumnsState()
        }
    }
    
    func tableViewColumnDidResize(_ notification: Notification) {
        
        if columnsRestored {
            saveColumnsState()
        }
    }
    
    func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        
        guard let sortDescriptor = tableView.sortDescriptors.first, let key = sortDescriptor.key else {return}
        let sortOrder = sortDescriptor.sortOrder
        
        switch key {
            
        case "fileName":
            doSort(by: [.fileName], order: sortOrder)
            
        case "title":
            doSort(by: [.title], order: sortOrder)
            
        case "duration":
            doSort(by: [.duration], order: sortOrder)
            
        case "artist":
            doSort(by: [.artist], order: sortOrder)
            
        case "album":
            doSort(by: [.album], order: sortOrder)
            
        case "genre":
            doSort(by: [.genre], order: sortOrder)
            
        case "trackNum":
            doSort(by: [.trackNumber], order: sortOrder)
            
        case "year":
            doSort(by: [.year], order: sortOrder)
            
        case "playCount":
            doSort(by: [.playCount], order: sortOrder)
            
        case "format":
            doSort(by: [.format], order: sortOrder)
                        
        default: return
            
        }
    }
    
    private func doSort(by fields: [TrackSortField], order: SortOrder) {
        
        sort(by: fields, order: order)
        updateSummary()
    }
}

fileprivate extension NSSortDescriptor {
    
    var sortOrder: SortOrder {
        ascending ? .ascending : .descending
    }
}

fileprivate extension TableCellBuilder {
    
    func withPrimaryText(_ text: String) {
        
        withText(text: text,
                 inFont: systemFontScheme.normalFont, andColor: systemColorScheme.primaryTextColor,
                 selectedTextColor: systemColorScheme.primarySelectedTextColor,
                 bottomYOffset: systemFontScheme.tableYOffset)
    }
    
    func withSecondaryText(_ text: String) {
        
        withText(text: text,
                 inFont: systemFontScheme.normalFont, andColor: systemColorScheme.secondaryTextColor,
                 selectedTextColor: systemColorScheme.secondarySelectedTextColor,
                 bottomYOffset: systemFontScheme.tableYOffset)
    }
}


extension PlayQueueTableColumn {
    static let optionalColumns: [(id: NSUserInterfaceItemIdentifier, title: String, width: CGFloat)] = [
        (.cid_title, "Title", 200),
        (.cid_fileName, "Filename", 200),
        (.cid_artist, "Artist", 150),
        (.cid_album, "Album", 150),
        (.cid_genre, "Genre", 125),
        (.cid_trackNum, "Track #", 65),
        (.cid_discNum, "Disc #", 65),
        (.cid_year, "Year", 80),
        (.cid_format, "Format", 150),
        (.cid_specs, "Specs", 200),
        (.cid_playCount, "Play Count", 100),
        (.cid_lastPlayed, "Last Played", 110)
    ]

    static func text(for track: Track, column: NSUserInterfaceItemIdentifier) -> String? {
        switch column {
        case .cid_fileName: return track.fileName
        case .cid_title: return track.titleOrDefaultDisplayName
        case .cid_artist: return track.artist
        case .cid_album: return track.album
        case .cid_genre: return track.genre
        case .cid_trackNum: return formatNumber(track.trackNumber, total: track.totalTracks)
        case .cid_discNum: return formatNumber(track.discNumber, total: track.totalDiscs)
        case .cid_year: return track.year.map { "\($0)" }
        case .cid_format: return track.audioInfo.format?.capitalizingFirstLetter()
        case .cid_specs: return ValueFormatter.formatAudioSpecs(track.audioInfo)
        case .cid_playCount: return "\(history.playCount(forTrack: track))"
        case .cid_lastPlayed: return history.lastPlayedTime(forTrack: track)?.hmsString
        default: return nil
        }
    }

    private static func formatNumber(_ number: Int?, total: Int?) -> String? {
        guard let number else { return nil }
        if let total, total > 0 { return "\(number) / \(total)" }
        return number > 0 ? "\(number)" : nil
    }
}
