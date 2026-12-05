//
//  CompactPlayQueueSearchResultsTableView.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//  

import AppKit

class CompactPlayQueueSearchResultsTableView: AuralTableView {
    
    @IBOutlet weak var btnPlay: NSButton!
    @IBOutlet weak var btnBox: NSBox!
    
    var searchResultsProvider: (() -> SearchResults?)?
    var onRevealResult: ((PlayQueue, Track) -> Void)?

    private var playButtonRow: Int?
    private var lastPlayedResult: PlayQueueSearchResultLocation?
    
    override func awakeFromNib() {
        
        super.awakeFromNib()
        target = self
        action = #selector(playClickedRow)
        doubleAction = #selector(revealClickedRow)
        colorSchemesManager.registerSchemeObserver(self)
    }
    
    func reset() {
        
        searchUpdated()
        stopTracking()
    }
    
    func searchUpdated() {
        btnBox.hide()
        playButtonRow = nil
        lastPlayedResult = nil
    }
    
    private var lastScrollEventTime: Double = 0
    private static let minTimeIntervalBetweenButtonHideAndShow: Double = 0.125
    
    override func scrollWheel(with event: NSEvent) {
        
        super.scrollWheel(with: event)
        
        btnBox.hide()
        
        lastScrollEventTime = CFAbsoluteTimeGetCurrent()
        
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.minTimeIntervalBetweenButtonHideAndShow) {
            
            let timePassedBetweenEvents = (CFAbsoluteTimeGetCurrent() - self.lastScrollEventTime) > Self.minTimeIntervalBetweenButtonHideAndShow
            
            if timePassedBetweenEvents, let window = self.window {
                self.showAtLocation(window.mouseLocationOutsideOfEventStream)
            }
        }
    }
    
    override func mouseMoved(with event: NSEvent) {
        
        super.mouseMoved(with: event)
        showAtLocation(event.locationInWindow)
    }
    
    private func showAtLocation(_ location: NSPoint) {
        
        playButtonRow = nil
        btnBox.hide()
        
        // If no results displayed, do nothing
        guard numberOfRows > 0 else {return}
        
        let row = row(at: self.convert(location, from: nil))
        
        guard row >= 0,
              let rowView = view(atColumn: 0, row: row, makeIfNecessary: false) else {return}
        
        let rowHeight = rowView.height / 2
        let btnHeight = btnBox.height / 2
        
        guard let containerView = self.enclosingScrollView?.superview else {return}
        
        let scrollViewX = self.enclosingScrollView!.frame.minX
        
        var btnLocationInContainerView = containerView.convert(NSMakePoint(rowView.frame.minX,
                                                                           rowView.frame.minY + rowHeight - btnHeight - 1),
                                                               from: rowView)
        
        btnLocationInContainerView.x -= scrollViewX
        
        let contViewFrame = enclosingScrollView!.frame
        let boxRect = NSRect(origin: btnLocationInContainerView, size: btnBox.size)
        
        guard NSContainsRect(contViewFrame, boxRect) else {return}
        
        btnBox.fillColor = systemColorScheme.backgroundColor
        btnPlay.contentTintColor = systemColorScheme.activeControlColor
        
        btnBox.setFrameOrigin(btnLocationInContainerView)
        btnBox.bringToFront()
        btnBox.show()
        
        playButtonRow = row
    }

    @objc private func playClickedRow() {
        guard let event = NSApp.currentEvent,
              (event.type == .leftMouseDown || event.type == .leftMouseUp),
              event.clickCount == 1 else { return }
        activateResult(at: clickedRow, reveal: false)
    }

    @objc private func revealClickedRow() {
        activateResult(at: clickedRow, reveal: true)
    }

    @IBAction func playResultAction(_ sender: NSButton) {
        guard let row = playButtonRow else { return }

        let event = NSApp.currentEvent
        let isMouseClick = event?.type == .leftMouseDown || event?.type == .leftMouseUp
        let clickCount = isMouseClick ? (event?.clickCount ?? 1) : 1
        guard clickCount <= 2 else { return }
        activateResult(at: row, reveal: clickCount == 2)
    }

    private func activateResult(at row: Int, reveal: Bool) {
        guard let results = searchResultsProvider?()?.results, results.indices.contains(row),
              let location = results[row].location as? PlayQueueSearchResultLocation,
              let playlist = location.playlist, playlistCatalog.contains(playlist),
              let index = location.currentIndex(in: playlist) else {
            lastPlayedResult = nil
            return
        }

        // The first click has already started playback when both clicks hit the same result.
        let alreadyPlayed = reveal && lastPlayedResult == location
        lastPlayedResult = reveal ? nil : location
        if !alreadyPlayed {
            playbackOrch.playTrack(atIndex: index, in: playlist)
        }
        if reveal {
            onRevealResult?(playlist, location.track)
        }
    }
}

extension CompactPlayQueueSearchResultsTableView: ColorSchemeObserver {
    
    override func colorSchemeChanged() {
        
        super.colorSchemeChanged()
        btnPlay.contentTintColor = systemColorScheme.activeControlColor
    }
}
