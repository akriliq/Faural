//
//  MenuBarPlayQueueContainer.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//  

import AppKit

class MenuBarPlayQueueContainer: PlayQueueContainer {
    
    @IBOutlet weak var btnSort: NSButton!
    @IBOutlet weak var sortOptionsBox: NSBox!
    
    override func setUpSubviewsForAutoHide() {
        if btnSearch == nil {
            let search = TintedImageButton(frame: NSRect(x: 0, y: 0, width: 16, height: 20))
            search.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: "Search the play queue")
            search.imagePosition = .imageOnly
            search.isBordered = false
            search.toolTip = "Search the play queue"
            search.target = self
            search.action = #selector(searchPlaylist)
            addSubview(search)
            btnSearch = search
        }
        
        viewsToShowOnMouseOver = [btnImportTracks, btnExport,
                                  btnRemoveTracks, btnCropTracks, btnRemoveAllTracks,
                                  btnMoveTracksUp, btnMoveTracksDown, btnMoveTracksToTop, btnMoveTracksToBottom,
                                  btnSort, btnSearch]
        
        viewsToHideOnMouseOver = [lblTracksSummary, lblDurationSummary]
        
        allButtons = [btnImportTracks, btnExport,
                      btnRemoveTracks, btnCropTracks, btnRemoveAllTracks,
                      btnMoveTracksUp, btnMoveTracksDown, btnMoveTracksToTop, btnMoveTracksToBottom,
                      btnSort, btnSearch]
    }
    
    @objc private func searchPlaylist() { Messenger.publish(.PlayQueue.search) }

    override func mouseExited(with event: NSEvent) {
        
        super.mouseExited(with: event)
        
        if sortOptionsBox.isShown {
            sortOptionsBox.hide()
        }
    }
}
