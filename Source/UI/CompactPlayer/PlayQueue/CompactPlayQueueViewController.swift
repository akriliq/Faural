//
//  CompactPlayQueueViewController.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//  

import Cocoa

class CompactPlayQueueViewController: PlayQueueViewController {
    
    override var nibName: NSNib.Name? {"CompactPlayQueue"}
    
    @IBOutlet weak var lblCaption: NSTextField!
    @IBOutlet weak var lblTracksSummary: NSTextField!
    @IBOutlet weak var lblDurationSummary: NSTextField!
    
    // Spinner that shows progress when tracks are being added to the play queue.
    @IBOutlet weak var progressSpinner: NSProgressIndicator!
    let specialPlaylistView = SpecialPlaylistView()
    private weak var observedPlaylist: PlayQueue?
    private let playlistSelector = PlaylistSidebarViewController()
    private let playlistToggle = TintedImageButton(frame: .zero)
    private var showingPlaylistSelector = false

    
    override var playQueueView: PlayQueueView {
        .expanded
    }
    
    override func viewDidLoad() {
        
        super.viewDidLoad()
        
        specialPlaylistView.onSelectionChanged = { [weak self] in self?.updateSpecialPlaylistControls() }
        specialPlaylistView.enableInlineModeButtons()
        specialPlaylistView.registerThemeProperties(for: self)
        if let scrollView = tableView.enclosingScrollView, let parent = scrollView.superview {
            parent.addSubview(specialPlaylistView, positioned: .above, relativeTo: scrollView)
            specialPlaylistView.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                specialPlaylistView.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
                specialPlaylistView.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
                specialPlaylistView.topAnchor.constraint(equalTo: scrollView.topAnchor),
                specialPlaylistView.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor)
            ])
        }
        installPlaylistSelector()
        playlistSelectionChanged()
        
        messenger.subscribe(to: .PlayQueue.showPlayingTrack, handler: showPlayingTrack)
        messenger.subscribe(to: .PlayQueue.specialPlaylistOpened, handler: playlistSelectionChanged)
        messenger.subscribe(to: .PlayQueue.specialPlaylistChanged, handler: refreshSpecialPlaylists)
        messenger.subscribe(to: .PlayQueue.updateSummary, handler: updateSummary)
        
        messenger.subscribe(to: .PlayQueue.addTracks, handler: importFilesAndFolders)
        
        messenger.subscribe(to: .PlayQueue.playNext, handler: playNext)
        
        messenger.subscribe(to: .PlayQueue.removeTracks, handler: removeTracks)
        messenger.subscribe(to: .PlayQueue.cropSelection, handler: cropSelection)
        messenger.subscribe(to: .PlayQueue.removeAllTracks, handler: removeAllTracks)
        
        messenger.subscribe(to: .PlayQueue.playSelectedTrack, handler: playSelectedTrack)
        
        messenger.subscribe(to: .PlayQueue.selectAllTracks, handler: selectAll)
        messenger.subscribe(to: .PlayQueue.clearSelection, handler: clearSelection)
        messenger.subscribe(to: .PlayQueue.invertSelection, handler: invertSelection)
        
        messenger.subscribe(to: .PlayQueue.pageUp, handler: pageUp)
        messenger.subscribe(to: .PlayQueue.pageDown, handler: pageDown)
        messenger.subscribe(to: .PlayQueue.scrollToTop, handler: scrollToTop)
        messenger.subscribe(to: .PlayQueue.scrollToBottom, handler: scrollToBottom)
        
        messenger.subscribe(to: .PlayQueue.moveTracksUp, handler: moveTracksUp)
        messenger.subscribe(to: .PlayQueue.moveTracksDown, handler: moveTracksDown)
        messenger.subscribe(to: .PlayQueue.moveTracksToTop, handler: moveTracksToTop)
        messenger.subscribe(to: .PlayQueue.moveTracksToBottom, handler: moveTracksToBottom)
        
        messenger.subscribe(to: .PlayQueue.exportAsPlaylistFile, handler: exportTrackList)
        
        messenger.subscribe(to: .PlayQueue.shuffleModeUpdated, handler: updateSummary)
        updateSummary()
    }

    private func installPlaylistSelector() {
        guard let scroll = tableView.enclosingScrollView, let parent = scroll.superview,
              let header = lblCaption.superview else { return }
        addChild(playlistSelector)
        parent.addSubview(playlistSelector.view)
        playlistSelector.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            playlistSelector.view.leadingAnchor.constraint(equalTo: scroll.leadingAnchor),
            playlistSelector.view.trailingAnchor.constraint(equalTo: scroll.trailingAnchor),
            playlistSelector.view.topAnchor.constraint(equalTo: scroll.topAnchor),
            playlistSelector.view.bottomAnchor.constraint(equalTo: scroll.bottomAnchor)
        ])
        playlistSelector.view.isHidden = true
        playlistSelector.onSelection = { [weak self] in
            guard let self else { return }
            self.showingPlaylistSelector = false
            self.playlistSelectionChanged()
        }
        let captionFrame = lblCaption.frame
        playlistToggle.translatesAutoresizingMaskIntoConstraints = false
        playlistToggle.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: "Playlists")
        playlistToggle.setButtonType(.pushOnPushOff)
        playlistToggle.imagePosition = .imageOnly
        playlistToggle.isBordered = false
        playlistToggle.target = self
        playlistToggle.action = #selector(togglePlaylistSelector)
        header.addSubview(playlistToggle)
        // XIB's original leading and width constraints otherwise undo frame changes.
        NSLayoutConstraint.deactivate(header.constraints.filter {
            ($0.firstItem === lblCaption && $0.firstAttribute == .leading) ||
            ($0.secondItem === lblCaption && $0.secondAttribute == .leading)
        })
        NSLayoutConstraint.deactivate(lblCaption.constraints.filter { $0.firstAttribute == .width })
        NSLayoutConstraint.activate([
            playlistToggle.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: captionFrame.minX + 2),
            playlistToggle.centerYAnchor.constraint(equalTo: lblCaption.centerYAnchor),
            playlistToggle.widthAnchor.constraint(equalToConstant: 20),
            playlistToggle.heightAnchor.constraint(equalToConstant: 24),
            lblCaption.leadingAnchor.constraint(equalTo: playlistToggle.trailingAnchor, constant: 6),
            lblCaption.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -10)
        ])
        lblCaption.lineBreakMode = .byTruncatingTail
        (lblCaption as? VALabel)?.vAlign = .center
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.buttonColor) { [weak self] _ in self?.updatePlaylistToggle() }
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.inactiveControlColor) { [weak self] _ in self?.updatePlaylistToggle() }
        updatePlaylistToggle()
    }

    @objc private func togglePlaylistSelector() {
        showingPlaylistSelector.toggle()
        if showingPlaylistSelector { playlistSelector.reloadPlaylists() }
        playlistSelectionChanged()
    }

    private func updatePlaylistToggle() {
        playlistToggle.onIf(showingPlaylistSelector)
        playlistToggle.toolTip = showingPlaylistSelector ? "Hide playlists" : "Show playlists"
        playlistToggle.contentTintColor = showingPlaylistSelector
            ? systemColorScheme.buttonColor : systemColorScheme.inactiveControlColor
    }

    func playlistSelectionChanged() {
        let playlist = displayedPlaylist
        if observedPlaylist !== playlist {
            if let observedPlaylist, observedPlaylist.uiObserver === self { observedPlaylist.removeUIObserver() }
            observedPlaylist = playlist
            playlist.registerUIObserver(self)
            tableView.deselectAll(nil)
            reloadTable()
        }
        lblCaption.stringValue = playlist.favoriteFolder.map { "Favorites — \($0.folder.lastPathComponent)" } ?? playlist.playlistName
        lblCaption.toolTip = lblCaption.stringValue
        updateSpecialPlaylistView()
        updateSummary()
    }

    private func updateSpecialPlaylistView() {
        let playlist = displayedPlaylist
        specialPlaylistView.isHidden = showingPlaylistSelector || !playlist.isSpecial
        tableView.enclosingScrollView?.isHidden = showingPlaylistSelector || playlist.isSpecial
        playlistSelector.view.isHidden = !showingPlaylistSelector
        updatePlaylistToggle()
        specialPlaylistView.display(playlist.isSpecial ? playlist : nil)
        updateSpecialPlaylistControls()
    }

    private func updateSpecialPlaylistControls() {
        let container = tableView.enclosingScrollView?.superview as? PlayQueueContainer
        container?.updateControls(for: displayedPlaylist, specialView: specialPlaylistView)
    }

    private func refreshSpecialPlaylists() {
        updateSpecialPlaylistView()
        updateSummary()
    }

    override func playSelectedTrack() {
        if displayedPlaylist.isSpecial {
            specialPlaylistView.activateSelected()
        } else {
            super.playSelectedTrack()
        }
    }

    override func showPlayingTrack() {
        if displayedPlaylist.isSpecial {
            if let index = displayedPlaylist.currentTrackIndex { specialPlaylistView.select(index) }
        } else {
            super.showPlayingTrack()
        }
    }

    func revealPlaylistRow(_ index: Int) {
        showingPlaylistSelector = false
        updateSpecialPlaylistView()
        if displayedPlaylist.isSpecial {
            specialPlaylistView.select(index)
        } else {
            selectTrack(at: index)
        }
    }

    override func destroy() {
        if let observedPlaylist, observedPlaylist.uiObserver === self { observedPlaylist.removeUIObserver() }
        playlistSelector.destroy()
        super.destroy()
    }
    
    // MARK: Notification handling ----------------------------------------------------------------------------------
    
    // TODO: This is a hack ! Re-investigate the superClass method that calls this. eg. doSort()
    override func notifyReloadTable() {
        
        tableView.reloadData()
        updateSummary()
    }
    
    // MARK: Table view delegate / data source --------------------------------------------------------------------------------------------------------
    
    override var rowHeight: CGFloat {45}
    
    override func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        getView(for: tableColumn, row: row)
    }
    
    override func updateSummary() {
        
        let playlist = displayedPlaylist
        let tracksCardinalString = playlist.size == 1 ? "track" : "tracks"
        
        if let playingTrackIndex = playlist.currentTrackIndex {
            
            if playlist.shuffleMode == .on {
                updateShuffleSequenceProgress()
                
            } else {
                
                let playIconAttStr = "▶".attributed(font: futuristicFontSet.mainFont(size: 12), color: systemColorScheme.secondaryTextColor)
                let tracksSummaryAttStr = "  \(playingTrackIndex + 1) / \(playlist.size) \(tracksCardinalString)".attributed(font: systemFontScheme.smallFont,
                                                                                                                                      color: systemColorScheme.secondaryTextColor)
                
                lblTracksSummary.attributedStringValue = playIconAttStr + tracksSummaryAttStr
            }
            
        } else {
            
            lblTracksSummary.stringValue = "\(playlist.size) \(tracksCardinalString)"
            lblTracksSummary.font = systemFontScheme.smallFont
            lblTracksSummary.textColor = systemColorScheme.secondaryTextColor
        }
        
        lblDurationSummary.stringValue = ValueFormatter.formatSecondsToHMS(playlist.duration)
        lblDurationSummary.font = systemFontScheme.smallFont
        lblDurationSummary.textColor = systemColorScheme.secondaryTextColor
    }
    
    private func updateShuffleSequenceProgress() {
        
        let imgAttachment = NSTextAttachment()
        imgAttachment.image = .imgShuffle
        let imgAttrString = NSMutableAttributedString(attachment: imgAttachment)
        
        let playlist = displayedPlaylist
        let sequenceProgress = playlist.shuffleSequence.progress
        let tracksSummaryAttStr = "  \(sequenceProgress.tracksPlayed) / \(playlist.size) tracks".attributed(font: systemFontScheme.smallFont,
                                                                                                                    color: systemColorScheme.secondaryTextColor)
        lblTracksSummary.attributedStringValue = imgAttrString + tracksSummaryAttStr
    }
    
    override func trackTransitioned(_ notification: TrackTransitionNotification) {
        
        super.trackTransitioned(notification)
        if displayedPlaylist.isSpecial {
            specialPlaylistView.reloadData()
            if displayedPlaylist === playbackQueue, specialPlaylistView.selectedCount <= 1 { showPlayingTrack() }
        } else if preferences.playQueuePreferences.showNewTrackInPlayQueue, notification.endTrack != nil {
            showPlayingTrack()
        }
        
        updateSummary()
    }
    
    override func removeTracks() {
        if displayedPlaylist.isSpecial {
            specialPlaylistView.removeSelected()
            return
        }
        
        _ = trackList.removeTracks(at: selectedRows)
        updateSummary()
        
        // Check for at least 1 row (and also get the minimum index).
        if let firstRemovedRow = selectedRows.min() {
            tracksRemoved(firstRemovedRow: firstRemovedRow)
        }
        
        clearSelection()
    }
    
    override func importFilesAndFolders() {
        guard !displayedPlaylist.isSpecial else { return }
        super.importFilesAndFolders()
    }

    override func cropSelection() {
        if displayedPlaylist.isSpecial { specialPlaylistView.cutSelection() } else { super.cropSelection() }
    }

    override func removeAllTracks() {
        if displayedPlaylist.isSpecial { specialPlaylistView.removeAll() } else { super.removeAllTracks() }
    }

    override func selectAll() {
        if displayedPlaylist.isSpecial { specialPlaylistView.selectAll() } else { super.selectAll() }
    }

    override func clearSelection() {
        if displayedPlaylist.isSpecial { specialPlaylistView.clearSelection() } else { super.clearSelection() }
    }

    override func invertSelection() {
        if displayedPlaylist.isSpecial { specialPlaylistView.invertSelection() } else { super.invertSelection() }
    }

    override func moveTracksUp() {
        if displayedPlaylist.isSpecial { specialPlaylistView.move(.up) } else { super.moveTracksUp() }
    }

    override func moveTracksDown() {
        if displayedPlaylist.isSpecial { specialPlaylistView.move(.down) } else { super.moveTracksDown() }
    }

    override func moveTracksToTop() {
        if displayedPlaylist.isSpecial { specialPlaylistView.move(.top) } else { super.moveTracksToTop() }
    }

    override func moveTracksToBottom() {
        if displayedPlaylist.isSpecial { specialPlaylistView.move(.bottom) } else { super.moveTracksToBottom() }
    }

    override func doSort(by fields: [TrackSortField]) {
        if displayedPlaylist.isSpecial {
            sort(by: fields, order: sortOrderMenuItemView.sortOrder)
        } else {
            super.doSort(by: fields)
        }
    }

    override func sort(by fields: [TrackSortField], order: SortOrder) {
        if displayedPlaylist.isSpecial {
            specialPlaylistView.sort(TrackListSort(fields: fields, order: order))
        } else {
            super.sort(by: fields, order: order)
        }
    }

    override func exportTrackList() {
        if displayedPlaylist.isSpecial {
            specialPlaylistView.exportSelection(using: saveDialog)
        } else {
            super.exportTrackList()
        }
    }

    override func pageUp() {
        if displayedPlaylist.isSpecial { specialPlaylistView.pageUp() } else { super.pageUp() }
    }

    override func pageDown() {
        if displayedPlaylist.isSpecial { specialPlaylistView.pageDown() } else { super.pageDown() }
    }

    override func scrollToTop() {
        if displayedPlaylist.isSpecial { specialPlaylistView.scrollToTop() } else { super.scrollToTop() }
    }

    override func scrollToBottom() {
        if displayedPlaylist.isSpecial { specialPlaylistView.scrollToBottom() } else { super.scrollToBottom() }
    }

    override func initTheme() {
        
        super.initTheme()
        
        lblCaption.font = systemFontScheme.captionFont
        lblCaption.textColor = systemColorScheme.captionTextColor
    }
    
    override func fontSchemeChanged() {
        
        super.fontSchemeChanged()
        specialPlaylistView.reloadThemedCells()
        lblCaption.font = systemFontScheme.captionFont
    }
    
    override func colorSchemeChanged() {
        
        super.colorSchemeChanged()
        specialPlaylistView.reloadThemedCells()
        lblCaption.textColor = systemColorScheme.captionTextColor
        updatePlaylistToggle()
    }
}
