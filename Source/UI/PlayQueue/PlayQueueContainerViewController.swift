//
//  PlayQueueContainerViewController.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//

import Cocoa

class PlayQueueContainerViewController: NSViewController {
    
    override var nibName: NSNib.Name? {"PlayQueueContainer"}
    
    @IBOutlet weak var containerTabGroup: NSTabView!
    @IBOutlet weak var containerView: NSView!
    
    @IBOutlet weak var lblCaption: NSTextField!
    @IBOutlet weak var lblTracksSummary: NSTextField!
    @IBOutlet weak var lblDurationSummary: NSTextField!
    
    // Spinner that shows progress when tracks are being added to the play queue.
    @IBOutlet weak var progressSpinner: NSProgressIndicator!
    
    @IBOutlet weak var tabButtonsContainer: NSBox!
    
    // The tab group that switches between the PQ views
    @IBOutlet weak var playQueueTabGroup: NSTabView!
    
    @IBOutlet weak var btnSimpleView: TrackListTabButton!
    @IBOutlet weak var btnExpandedView: TrackListTabButton!
    @IBOutlet weak var btnTabularView: TrackListTabButton!
    
    var displayedPlaylist: PlayQueue {playlistCatalog.selected}
    private var presentedPlaylist: PlayQueue?
    var togglePlaylistSidebar: (() -> Void)?
    var onSearchPlaylistRevealed: (() -> Void)?
    private lazy var btnPlaylists = TintedImageButton(frame: .zero)
    let specialPlaylistView = SpecialPlaylistView()

    var buttonColorChangeReceivers: [ColorSchemePropertyChangeReceiver] = []
    
    lazy var tabButtons: [TrackListTabButton] = [btnSimpleView, btnExpandedView, btnTabularView]
    
    @IBOutlet weak var sortOrderMenuItemView: SortOrderMenuItemView!
    
    @IBOutlet weak var simpleViewController: PlayQueueSimpleViewController!
    @IBOutlet weak var expandedViewController: PlayQueueExpandedViewController!
    @IBOutlet weak var tabularViewController: PlayQueueTabularViewController!
    
    lazy var searchViewController: PlayQueueSearchViewController = PlayQueueSearchViewController()
    
    lazy var controllers: [PlayQueueViewController] = [simpleViewController, expandedViewController, tabularViewController]
    
    lazy var fileOpenDialog = DialogsAndAlerts.openFilesAndFoldersDialog
    
    lazy var saveDialog = DialogsAndAlerts.savePlaylistDialog
    
    var currentViewController: PlayQueueViewController {
        
        switch playQueueUIState.currentView {
            
        case .simple:
            return simpleViewController
            
        case .expanded:
            return expandedViewController
            
        case .tabular:
            return tabularViewController
        }
    }
    
    lazy var messenger: Messenger = Messenger(for: self)
    
    override func viewDidLoad() {
        
        super.viewDidLoad()
        
        initializeView()
        setUpTheming()
        initSubscriptions()
        playlistSelectionChanged()
        if let index = playlistCatalog.startupSelection {
            controllers.forEach { $0.selectTrack(at: index) }
        }
    }
    
    func initializeView() {
        
        let searchView = searchViewController.view
        searchViewController.resultsTable.onRevealResult = { [weak self] playlist, track in
            self?.revealTrack(track, in: playlist)
        }
        
        for (index, controller) in controllers.enumerated() {
            
            playQueueTabGroup.tabViewItem(at: index).view?.addSubview(controller.view)
            controller.view.anchorToSuperview()
        }
        
        for (index, view) in [containerView, searchView].compactMap({$0}).enumerated() {
            
            containerTabGroup.tabViewItem(at: index).view?.addSubview(view)
            view.anchorToSuperview()
        }
        
        doSelectTab(at: playQueueUIState.currentView.rawValue)
        
        installPlaylistToggle()
        specialPlaylistView.onSelectionChanged = { [weak self] in self?.updateSpecialPlaylistControls() }
        containerView.addSubview(specialPlaylistView)
        specialPlaylistView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            specialPlaylistView.leadingAnchor.constraint(equalTo: playQueueTabGroup.leadingAnchor),
            specialPlaylistView.trailingAnchor.constraint(equalTo: playQueueTabGroup.trailingAnchor),
            specialPlaylistView.topAnchor.constraint(equalTo: playQueueTabGroup.topAnchor),
            specialPlaylistView.bottomAnchor.constraint(equalTo: playQueueTabGroup.bottomAnchor)
        ])
    }

    private func installPlaylistToggle() {
        guard let header = lblCaption.superview else { return }
        btnPlaylists.translatesAutoresizingMaskIntoConstraints = false
        (containerView as? PlayQueueContainer)?.btnExport.toolTip = "Export selected tracks to a playlist file"
        btnPlaylists.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: "Playlists")?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .regular))
        btnPlaylists.setButtonType(.pushOnPushOff)
        btnPlaylists.isBordered = false
        btnPlaylists.imagePosition = .imageOnly
        btnPlaylists.target = self
        btnPlaylists.action = #selector(togglePlaylistsAction)
        header.addSubview(btnPlaylists)
        lblCaption.lineBreakMode = .byTruncatingTail
        lblCaption.usesSingleLineMode = true
        (lblCaption as? VALabel)?.vAlign = .center
        NSLayoutConstraint.activate([
            btnPlaylists.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: appModeManager.currentMode == .modular ? 23 : 4),
            btnPlaylists.centerYAnchor.constraint(equalTo: tabButtonsContainer.centerYAnchor, constant: 1),
            btnPlaylists.widthAnchor.constraint(equalToConstant: 20),
            btnPlaylists.heightAnchor.constraint(equalToConstant: 24),
            lblCaption.leadingAnchor.constraint(equalTo: btnPlaylists.trailingAnchor, constant: 4),
            lblCaption.trailingAnchor.constraint(lessThanOrEqualTo: tabButtonsContainer.leadingAnchor, constant: -6)
        ])
    }

    @objc private func togglePlaylistsAction() {
        togglePlaylistSidebar?()
    }

    func setPlaylistSidebarVisible(_ visible: Bool) {
        btnPlaylists.onIf(visible)
        btnPlaylists.toolTip = visible ? "Hide playlists" : "Show playlists"
        updatePlaylistToggleTint()
    }

    private func updatePlaylistToggleTint() {
        btnPlaylists.contentTintColor = btnPlaylists.isOn ? systemColorScheme.buttonColor : systemColorScheme.inactiveControlColor
    }

    func playlistSelectionChanged() {
        let selected = displayedPlaylist
        let caption = selected.favoriteFolder.map { "Favorites — \($0.folder.lastPathComponent)" } ?? selected.playlistName
        lblCaption.stringValue = caption
        lblCaption.toolTip = caption
        guard presentedPlaylist !== selected else {
            updateSpecialPlaylistView()
            return
        }

        if let previous = presentedPlaylist, previous !== playQueue, previous.uiObserver === self {
            previous.removeUIObserver()
        }
        presentedPlaylist = selected
        selected.registerUIObserver(self)
        controllers.forEach {
            $0.clearSelection()
            $0.reloadTable()
            $0.scrollToTop()
        }
        playQueueUIState.selectedRows = .empty
        updateSpecialPlaylistView()
        if playQueueUIState.isShowingSearch { searchDone() }
        updateSummary()
        if selected.isBeingModified {
            doStartedAddingTracks()
        } else {
            progressSpinner.dismiss()
        }
    }

    func setUpTheming() {
        
        buttonColorChangeReceivers = tabButtons.map { $0 as ColorSchemePropertyChangeReceiver }
        
        fontSchemesManager.registerObserver(self)
        
        colorSchemesManager.registerSchemeObserver(self)
        colorSchemesManager.registerPropertyObserver(self, forProperties: [\.buttonColor, \.inactiveControlColor], changeReceivers: buttonColorChangeReceivers)
        colorSchemesManager.registerPropertyObserver(self, forProperties: [\.buttonColor, \.inactiveControlColor]) { [weak self] _ in
            self?.updatePlaylistToggleTint()
        }
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.backgroundColor, changeReceiver: tabButtonsContainer)
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.captionTextColor, changeReceiver: lblCaption)
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.secondaryTextColor, handler: secondaryTextColorChanged(_:))
        specialPlaylistView.registerThemeProperties(for: self)
    }
    
    func initSubscriptions() {
        
        playQueue.registerUIObserver(self)
        
        messenger.subscribe(to: .PlayQueue.addTracks, handler: importFilesAndFolders)
        
        messenger.subscribe(to: .PlayQueue.removeTracks, handler: removeTracks)
        messenger.subscribe(to: .PlayQueue.cropSelection, handler: cropSelection)
        messenger.subscribe(to: .PlayQueue.removeAllTracks, handler: removeAllTracks)
        
//        messenger.subscribe(to: .PlayQueue.enqueueAndPlayNow, handler: enqueueAndPlayNow(_:))
        messenger.subscribe(to: .PlayQueue.enqueueAndPlayNext, handler: enqueueAndPlayNext(_:))
        messenger.subscribe(to: .PlayQueue.enqueueAndPlayLater, handler: enqueueAndPlayLater(_:))
        
        messenger.subscribe(to: .PlayQueue.loadAndPlayNow, handler: loadAndPlayNow(_:))
        
        messenger.subscribe(to: .PlayQueue.playNext, handler: playNext)
        
        messenger.subscribe(to: .PlayQueue.playSelectedTrack, handler: playSelectedTrack)
        
        messenger.subscribe(to: .PlayQueue.selectAllTracks, handler: selectAllTracks)
        messenger.subscribe(to: .PlayQueue.clearSelection, handler: clearSelection)
        messenger.subscribe(to: .PlayQueue.invertSelection, handler: invertSelection)
        
        messenger.subscribe(to: .PlayQueue.pageUp, handler: pageUp)
        messenger.subscribe(to: .PlayQueue.pageDown, handler: pageDown)
        messenger.subscribe(to: .PlayQueue.scrollToTop, handler: scrollToTop)
        messenger.subscribe(to: .PlayQueue.scrollToBottom, handler: scrollToBottom)
        
        messenger.subscribe(to: .PlayQueue.showPlayingTrack, handler: showPlayingTrack)
        messenger.subscribe(to: .PlayQueue.specialPlaylistOpened, handler: specialPlaylistOpened)
        messenger.subscribe(to: .PlayQueue.specialPlaylistChanged, handler: refreshSpecialPlaylists)
        messenger.subscribe(to: .PlayQueue.goToPlayingTrack, handler: goToPlayingTrack)
        
        messenger.subscribe(to: .PlayQueue.moveTracksUp, handler: moveTracksUp)
        messenger.subscribe(to: .PlayQueue.moveTracksDown, handler: moveTracksDown)
        messenger.subscribe(to: .PlayQueue.moveTracksToTop, handler: moveTracksToTop)
        messenger.subscribe(to: .PlayQueue.moveTracksToBottom, handler: moveTracksToBottom)
        
        messenger.subscribe(to: .PlayQueue.search, handler: search)
        messenger.subscribe(to: .Search.done, handler: searchDone)
        
        messenger.subscribe(to: .PlayQueue.exportAsPlaylistFile, handler: exportToPlaylistFile)
        
        messenger.subscribeAsync(to: .Player.trackTransitioned, handler: trackTransitioned(_:))
        
        messenger.subscribe(to: .PlayQueue.updateSummary, handler: updateSummary)
        messenger.subscribe(to: .PlayQueue.shuffleModeUpdated, handler: updateSummary)
    }
    
    func playSelectedTrack() {
        if displayedPlaylist.isSpecial {
            specialPlaylistView.activateSelected()
            return
        }
        currentViewController.playSelectedTrack()
    }
    
    func selectAllTracks() {
        if displayedPlaylist.isSpecial {
            specialPlaylistView.selectAll()
        } else {
            currentViewController.selectAll()
        }
    }
    
    func clearSelection() {
        if displayedPlaylist.isSpecial {
            specialPlaylistView.clearSelection()
        } else {
            currentViewController.clearSelection()
        }
    }
    
    func invertSelection() {
        if displayedPlaylist.isSpecial {
            specialPlaylistView.invertSelection()
        } else {
            currentViewController.invertSelection()
        }
    }
    
    // Removes all items from the playlist
    func removeAllTracks() {
        if displayedPlaylist.isSpecial {
            specialPlaylistView.removeAll()
            return
        }
        
        guard displayedPlaylist.isNonEmpty, !checkIfPlayQueueIsBeingModified(),
              !checkForGaplessMode(actionText: "Removing tracks") else {return}

        guard PlaylistClearConfirmation.clear(displayedPlaylist, in: view.window) else { return }
        
        // Tell the play queue UI to refresh its views.
        controllers.forEach {
            $0.tableView.reloadData()
        }
        
        updateSummary()
    }
    
    func showPlayingTrack() {
        if displayedPlaylist.isSpecial {
            if let index = displayedPlaylist.currentTrackIndex { specialPlaylistView.select(index) }
            return
        }
        currentViewController.showPlayingTrack()
    }
    
    func pageUp() {
        if displayedPlaylist.isSpecial {
            specialPlaylistView.pageUp()
        } else {
            currentViewController.pageUp()
        }
    }
    
    func pageDown() {
        if displayedPlaylist.isSpecial {
            specialPlaylistView.pageDown()
        } else {
            currentViewController.pageDown()
        }
    }
    
    func scrollToTop() {
        if displayedPlaylist.isSpecial {
            specialPlaylistView.scrollToTop()
        } else {
            currentViewController.scrollToTop()
        }
    }
    
    func scrollToBottom() {
        if displayedPlaylist.isSpecial {
            specialPlaylistView.scrollToBottom()
        } else {
            currentViewController.scrollToBottom()
        }
    }
    
    func checkIfPlayQueueIsBeingModified() -> Bool {
        
        let playQueueBeingModified = displayedPlaylist.isBeingModified
        
        if playQueueBeingModified {
            
            NSAlert.showError(withTitle: "\(displayedPlaylist.playlistName) is importing tracks",
                              andText: "Wait for the import to finish before modifying this playlist.")
        }
        
        return playQueueBeingModified
    }
    
    // MARK: Notification handling ----------------------------------------------------------------------------------
    
    func trackTransitioned(_ notification: TrackTransitionNotification) {
        if displayedPlaylist.isSpecial {
            specialPlaylistView.reloadData()
            if displayedPlaylist === playbackQueue, specialPlaylistView.selectedCount <= 1 { showPlayingTrack() }
        } else if preferences.playQueuePreferences.showNewTrackInPlayQueue, notification.endTrack != nil {
            showPlayingTrack()
        }
        
        updateSummary()
    }
    
    func updateSummary() {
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
    
    func search() {

        containerTabGroup.selectTabViewItem(at: 1)
        playQueueUIState.isShowingSearch = true
        searchViewController.beginSearch()
    }
    
    private func goToPlayingTrack() {
        guard let track = playbackOrch.playingTrack else { return }
        revealTrack(track, in: playbackQueue)
        if appModeManager.currentMode == .modular {
            view.window?.makeKeyAndOrderFront(self)
        }
    }

    private func revealTrack(_ track: Track, in playlist: PlayQueue) {
        guard let index = playlist.indexOfTrack(track) else { return }

        if playQueueUIState.isShowingSearch { searchDone() }
        if displayedPlaylist !== playlist {
            playlistCatalog.select(playlist)
            playlistSelectionChanged()
            onSearchPlaylistRevealed?()
        }
        if playlist.isSpecial {
            specialPlaylistView.select(index)
        } else {
            currentViewController.selectTrack(at: index)
        }
    }

    private func specialPlaylistOpened() {
        if playQueueUIState.isShowingSearch { searchDone() }
        playlistSelectionChanged()
        if appModeManager.currentMode == .modular {
            view.window?.makeKeyAndOrderFront(self)
        }
    }

    private func refreshSpecialPlaylists() {
        updateSpecialPlaylistView()
        updateSummary()
    }

    private func updateSpecialPlaylistView() {
        let playlist = displayedPlaylist
        specialPlaylistView.isHidden = !playlist.isSpecial
        playQueueTabGroup.isHidden = playlist.isSpecial
        specialPlaylistView.display(playlist.isSpecial ? playlist : nil, mode: playQueueUIState.currentView)
        updateSpecialPlaylistControls()
        updateViewButtons()
    }

    private func updateSpecialPlaylistControls() {
        (containerView as? PlayQueueContainer)?.updateControls(for: displayedPlaylist, specialView: specialPlaylistView)
    }

    func updateViewButtons() {
        let mode = SpecialPlaylistView.effectiveViewMode(playQueueUIState.currentView, for: displayedPlaylist)
        for button in tabButtons {
            button.isEnabled = !(displayedPlaylist.kind == .favoriteFolder && button.tag == PlayQueueView.tabular.rawValue)
            button.isSelected = button.tag == mode.rawValue
        }
    }

    func playlistViewModeChanged() {
        updateViewButtons()
        if displayedPlaylist.isSpecial {
            specialPlaylistView.setViewMode(playQueueUIState.currentView)
        }
    }

    private func searchDone() {
        
        containerTabGroup.selectTabViewItem(at: 0)
        playQueueUIState.isShowingSearch = false
        searchViewController.endSearch()
    }
    
    override func destroy() {
        
        if playQueue.uiObserver === self { playQueue.removeUIObserver() }
        if let presentedPlaylist, presentedPlaylist.uiObserver === self { presentedPlaylist.removeUIObserver() }
        controllers.forEach {$0.destroy()}
        searchViewController.destroy()
        messenger.unsubscribeFromAll()
    }
}

extension PlayQueueContainerViewController: NSTabViewDelegate {
    
    func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        playQueueUIState.currentView = .init(rawValue: playQueueTabGroup.selectedIndex)!
        if !displayedPlaylist.isSpecial {
            playQueueUIState.selectedRows = currentViewController.selectedRows
        }
    }
}

extension PlayQueueContainerViewController: ThemeInitialization {
    
    func initTheme() {
        
        updatePlaylistToggleTint()
        lblCaption.font = systemFontScheme.captionFont
        lblCaption.textColor = systemColorScheme.captionTextColor
        
        updateSummary()
        
        tabButtons.forEach {
            $0.redraw()
        }
        
        tabButtonsContainer.fillColor = systemColorScheme.backgroundColor
    }
}

extension PlayQueueContainerViewController: FontSchemeObserver {
    
    func fontSchemeChanged() {
        specialPlaylistView.reloadThemedCells()
        
        lblCaption.font = systemFontScheme.captionFont
        updateSummary()
    }
}

extension PlayQueueContainerViewController: ColorSchemeObserver {
    
    func colorSchemeChanged() {
        specialPlaylistView.reloadThemedCells()
        
        updatePlaylistToggleTint()
        tabButtons.forEach {
            $0.redraw()
        }
        
        tabButtonsContainer.fillColor = systemColorScheme.backgroundColor
        
        lblCaption.textColor = systemColorScheme.captionTextColor
        updateSummary()
    }
    
    func secondaryTextColorChanged(_ newColor: NSColor) {
        updateSummary()
    }
}

final class SpecialPlaylistView: NSView, NSTableViewDataSource, NSTableViewDelegate, ColorSchemePropertyChangeReceiver {
    enum Movement: Int, CaseIterable {
        case up, down, top, bottom

        var title: String {
            switch self {
            case .up: return "Move these items up"
            case .down: return "Move these items down"
            case .top: return "Move these items to the top"
            case .bottom: return "Move these items to the bottom"
            }
        }
    }

    private struct Row {
        let item: SpecialPlaylistItem
        var track: Track? { item.track }

        var name: String {
            switch item {
            case .favorite, .track: return track?.titleOrDefaultDisplayName ?? ""
            case .folder(let folder): return folder.name
            case .bookmark(let bookmark): return bookmark.name
            }
        }

        var time: Double? {
            switch item {
            case .favorite, .track: return track?.duration
            case .folder: return nil
            case .bookmark(let bookmark):
                return bookmark.endPosition.map { max(0, $0 - bookmark.startPosition) } ?? bookmark.startPosition
            }
        }

        var image: NSImage? {
            switch item {
            case .favorite, .track: return track?.art?.downscaledOrOriginalImage ?? .imgPlayedTrack
            case .folder: return .imgFileSystem
            case .bookmark(let bookmark):
                return NSImage(systemSymbolName: bookmark.endPosition == nil ? "bookmark" : "music.note.list",
                               accessibilityDescription: nil)
            }
        }

        var detail: String? {
            guard let track else { return nil }
            let artistAndAlbum = [track.artist, track.album].compactMap { $0 }.joined(separator: " -- ")
            if case .bookmark = item {
                let title = track.titleOrDefaultDisplayName
                let components = [title == name ? nil : title, artistAndAlbum.isEmpty ? nil : artistAndAlbum]
                let detail = components.compactMap { $0 }.joined(separator: " — ")
                return detail.isEmpty ? nil : detail
            }
            return artistAndAlbum.isEmpty ? nil : artistAndAlbum
        }
    }

    private let table = SpecialPlaylistTable()
    private let scrollView = NSScrollView()
    private let tableHeader = NSTableHeaderView(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
    private let headerCorner = NSView()
    private let verticalScroller = PrettyVerticalScroller(frame: NSRect(x: 0, y: 0, width: 15, height: 100))
    private let horizontalScroller = PrettyHorizontalScroller(frame: NSRect(x: 0, y: 0, width: 100, height: 15))
    private let columnsMenu = NSMenu()
    private var playlist: PlayQueue?
    private var rows: [Row] = []
    var onSelectionChanged: (() -> Void)?
    var rowCount: Int { rows.count }
    var selectedCount: Int { table.selectedRowIndexes.count }
    private var items: [SpecialPlaylistItem] { rows.map(\.item) }
    private var selectedItems: [SpecialPlaylistItem] { table.selectedRowIndexes.compactMap { rows.indices.contains($0) ? rows[$0].item : nil } }

    var canEdit: Bool {
        guard let playlist else { return false }
        return playlist.kind != .favoriteFolder && !playlist.isBeingModified && !player.isInGaplessPlaybackMode
    }

    var canMoveSelection: Bool { canEdit && selectedCount > 0 && selectedCount < rowCount }

    private var requestedViewMode: PlayQueueView = .expanded
    private var visibleOptionalColumns: Set<NSUserInterfaceItemIdentifier> = []
    private var hasInlineViewButtons = false
    private lazy var backButton = NSButton(title: "Back to Favorites", target: self, action: #selector(showFavorites))
    private lazy var modeButtons: [TrackListTabButton] = makeModeButtons()
    private lazy var modeBox = NSStackView(views: modeButtons)
    private lazy var toolbar = NSStackView(views: [backButton, NSView(), modeBox])
    private lazy var scrollTopWithToolbar = scrollView.topAnchor.constraint(equalTo: toolbar.bottomAnchor, constant: 5)
    private lazy var scrollTopWithoutToolbar = scrollView.topAnchor.constraint(equalTo: topAnchor, constant: 3)

    static func effectiveViewMode(_ mode: PlayQueueView, for playlist: PlayQueue) -> PlayQueueView {
        playlist.kind == .favoriteFolder && mode == .tabular ? .simple : mode
    }

    private var viewMode: PlayQueueView {
        guard let playlist else { return requestedViewMode }
        return Self.effectiveViewMode(requestedViewMode, for: playlist)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configureTable()

        scrollView.documentView = table
        scrollView.borderType = .noBorder
        scrollView.scrollerStyle = .legacy
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.contentView.drawsBackground = false
        [scrollView, tableHeader, headerCorner, verticalScroller, horizontalScroller].forEach { $0.wantsLayer = true }
        table.cornerView = headerCorner

        verticalScroller.scrollView = scrollView
        verticalScroller.clipView = scrollView.contentView
        verticalScroller.contentView = table
        scrollView.hasVerticalScroller = true
        scrollView.verticalScroller = verticalScroller

        horizontalScroller.scrollView = scrollView
        horizontalScroller.clipView = scrollView.contentView
        horizontalScroller.contentView = table

        backButton.bezelStyle = .inline
        modeBox.spacing = 2
        toolbar.alignment = .centerY
        toolbar.spacing = 4
        toolbar.detachesHiddenViews = true
        addSubview(toolbar)
        addSubview(scrollView)
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            toolbar.leadingAnchor.constraint(equalTo: leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: trailingAnchor),
            toolbar.topAnchor.constraint(equalTo: topAnchor, constant: 3),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            scrollTopWithoutToolbar
        ])
        toolbar.isHidden = true
    }

    required init?(coder: NSCoder) { nil }

    private func configureTable() {
        table.registerForDraggedTypes([.data, .fileURL])
        table.setDraggingSourceOperationMask([.copy, .move], forLocal: true)
        table.style = .plain
        table.focusRingType = .none
        table.selectionHighlightStyle = .regular
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.headerView = nil
        table.allowsEmptySelection = true
        table.allowsMultipleSelection = true
        table.delegate = self
        table.dataSource = self
        table.target = self
        table.doubleAction = #selector(doubleClickedRow)
        table.itemMenu = { [weak self] row in self?.makeContextMenu(row: row) }

        let nameColumn = addColumn(.cid_trackName, title: "Name", width: 220)
        nameColumn.minWidth = 110
        nameColumn.resizingMask = [.autoresizingMask, .userResizingMask]
        let timeColumn = addColumn(.cid_duration, title: "Duration", width: 80)
        timeColumn.minWidth = 64

        let indexColumn = addColumn(.cid_index, title: "#", width: 46)
        indexColumn.minWidth = 46
        indexColumn.maxWidth = 46
        indexColumn.isHidden = true
        for (id, title, width) in PlayQueueTableColumn.optionalColumns {
            let column = addColumn(id, title: title, width: width)
            column.isHidden = true
            let item = columnsMenu.addItem(withTitle: title, action: #selector(toggleColumn(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = id.rawValue
        }
        if let index = table.tableColumns.firstIndex(where: { $0.identifier == .cid_index }) {
            table.moveColumn(index, toColumn: 0)
        }
        tableHeader.menu = columnsMenu
    }

    @discardableResult
    private func addColumn(_ id: NSUserInterfaceItemIdentifier, title: String, width: CGFloat) -> NSTableColumn {
        let column = NSTableColumn(identifier: id)
        let header = PlayQueueTabularViewTableHeaderCell()
        header.stringValue = title
        header.isBordered = false
        column.headerCell = header
        column.width = width
        column.minWidth = min(70, width)
        column.resizingMask = .userResizingMask
        table.addTableColumn(column)
        return column
    }

    @objc private func toggleColumn(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        let id = NSUserInterfaceItemIdentifier(key)
        if !visibleOptionalColumns.insert(id).inserted {
            visibleOptionalColumns.remove(id)
        }
        updateLayout()
    }

    private func makeModeButtons() -> [TrackListTabButton] {
        let buttons: [(PlayQueueView, String, String)] = [
            (.simple, "Simple view", "list.dash"),
            (.expanded, "Expanded view", "text.below.photo.rtl"),
            (.tabular, "Table view", "table")
        ]
        return buttons.map { mode, title, symbol in
            let button = TrackListTabButton(frame: .zero)
            button.cell = TrackListViewsButtonCell()
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
            button.isBordered = false
            button.tag = mode.rawValue
            button.toolTip = title
            button.setAccessibilityLabel(title)
            button.target = self
            button.action = #selector(selectInlineMode(_:))
            button.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                button.widthAnchor.constraint(equalToConstant: 24),
                button.heightAnchor.constraint(equalToConstant: 24)
            ])
            return button
        }
    }

    @objc private func selectInlineMode(_ sender: TrackListTabButton) {
        guard sender.isEnabled, let mode = PlayQueueView(rawValue: sender.tag) else { return }
        setViewMode(mode)
    }

    func enableInlineModeButtons() {
        hasInlineViewButtons = true
        updateLayout()
    }

    func display(_ playlist: PlayQueue?, mode: PlayQueueView? = nil) {
        let changed = self.playlist !== playlist
        if changed {
            table.deselectAll(nil)
            table.scrollToTop()
        }
        self.playlist = playlist
        if let mode { requestedViewMode = mode }
        updateLayout()
        reloadData()
        if changed, let playlist, playlist === playbackQueue, let index = playlist.currentTrackIndex { select(index) }
    }

    func setViewMode(_ mode: PlayQueueView) {
        requestedViewMode = mode
        updateLayout()
        reloadThemedCells()
    }

    private func updateLayout() {
        let mode = viewMode
        let isTable = mode == .tabular
        let folderOpen = playlist?.kind == .favoriteFolder
        if isTable != (table.headerView != nil) {
            table.headerView = isTable ? tableHeader : nil
            scrollView.hasHorizontalScroller = isTable
            if isTable { scrollView.horizontalScroller = horizontalScroller }
            table.allowsColumnReordering = isTable
            if !isTable {
                let origin = NSPoint(x: 0, y: scrollView.contentView.bounds.minY)
                scrollView.contentView.scroll(to: origin)
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }
        }

        table.tableColumn(withIdentifier: .cid_duration)?.headerCell.stringValue =
            playlist?.kind == .bookmarks && isTable ? "Time" : "Duration"
        table.tableColumn(withIdentifier: .cid_index)?.isHidden = mode == .expanded
        for item in columnsMenu.items {
            guard let key = item.representedObject as? String else { continue }
            let id = NSUserInterfaceItemIdentifier(key)
            let shown = visibleOptionalColumns.contains(id)
            table.tableColumn(withIdentifier: id)?.isHidden = !isTable || !shown
            item.onIf(shown)
        }
        table.rowHeight = mode == .expanded ? 50 : 30
        table.sizeToFit()
        tableHeader.redraw()

        backButton.isHidden = !folderOpen || preferences.viewPreferences.showFavoritesPlaylist
        modeBox.isHidden = !hasInlineViewButtons
        toolbar.isHidden = backButton.isHidden && modeBox.isHidden
        NSLayoutConstraint.deactivate([toolbar.isHidden ? scrollTopWithToolbar : scrollTopWithoutToolbar])
        NSLayoutConstraint.activate([toolbar.isHidden ? scrollTopWithoutToolbar : scrollTopWithToolbar])
        if hasInlineViewButtons {
            for button in modeButtons {
                button.isEnabled = !(folderOpen && button.tag == PlayQueueView.tabular.rawValue)
                button.isSelected = button.tag == mode.rawValue
            }
        }
    }

    func registerThemeProperties(for observer: ColorSchemePropertyObserver) {
        colorSchemesManager.registerPropertyObserver(observer, forProperties: [
            \.backgroundColor, \.textSelectionColor, \.captionTextColor,
            \.primaryTextColor, \.secondaryTextColor, \.tertiaryTextColor,
            \.primarySelectedTextColor, \.secondarySelectedTextColor, \.tertiarySelectedTextColor,
            \.activeControlColor, \.inactiveControlColor, \.buttonColor
        ], changeReceiver: self)
    }

    func colorChanged(_ newColor: NSColor) {
        reloadThemedCells()
    }

    func reloadThemedCells(selection: IndexSet? = nil) {
        let background = systemColorScheme.backgroundColor
        table.setBackgroundColor(background)
        [scrollView, tableHeader, headerCorner, verticalScroller, horizontalScroller].forEach {
            $0.layer?.backgroundColor = background.cgColor
        }
        scrollView.verticalScroller?.redraw()
        scrollView.horizontalScroller?.redraw()
        tableHeader.redraw()
        let title = NSAttributedString(string: backButton.title, attributes: [
            .foregroundColor: systemColorScheme.tertiaryTextColor,
            .font: systemFontScheme.normalFont
        ])
        backButton.attributedTitle = title
        backButton.attributedAlternateTitle = title
        if hasInlineViewButtons { modeButtons.forEach { $0.redraw() } }
        let selectedRows = (selection ?? table.selectedRowIndexes).intersection(IndexSet(integersIn: rows.indices))
        table.reloadData()
        table.selectRowIndexes(selectedRows, byExtendingSelection: false)
        if playlist != nil { playQueueUIState.selectedRows = selectedRows }
        onSelectionChanged?()
    }

    func reloadData() {
        let selectedIDs = Set(selectedItems.map(\.id))
        rows = playlist.map { playlistCatalog.specialPlaylistItems(in: $0).map(Row.init) } ?? []
        let selection = IndexSet(rows.indices.filter { selectedIDs.contains(rows[$0].item.id) })
        reloadThemedCells(selection: selection)
    }

    func select(_ index: Int) {
        guard let key = playlist?.sequenceKey(at: index),
              let row = rows.firstIndex(where: { $0.item.sequenceKey == key }) else { return }
        table.selectRow(row)
        table.scrollRowToVisible(row)
    }

    func selectAll() { table.selectAll(nil) }
    func clearSelection() { table.deselectAll(nil) }
    func invertSelection() {
        let inverted = IndexSet(integersIn: rows.indices).subtracting(table.selectedRowIndexes)
        table.selectRowIndexes(inverted, byExtendingSelection: false)
    }

    func pageUp() { table.pageUp() }
    func pageDown() { table.pageDown() }
    func scrollToTop() { table.scrollToTop() }
    func scrollToBottom() { table.scrollToBottom() }

    func tableView(_ tableView: NSTableView, writeRowsWith indices: IndexSet, to pasteboard: NSPasteboard) -> Bool {
        guard canEdit, let playlist else { return false }
        let selected = indices.compactMap { rows.indices.contains($0) ? rows[$0].item : nil }
        guard !selected.isEmpty else { return false }
        TableDragDropContext.setIndicesAndData(indices, selected, from: tableView, pasteboard: pasteboard)
        TableDragDropContext.sourcePlaylist = playlist
        return true
    }

    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo,
                   proposedRow row: Int, proposedDropOperation operation: NSTableView.DropOperation) -> NSDragOperation {
        guard canEdit, let playlist else { return [] }
        tableView.setDropRow(max(0, min(row, rows.count)), dropOperation: .above)
        if SpecialPlaylistDragDrop.source(in: info) === playlist,
           info.draggingSource as? NSTableView === tableView { return .move }
        if playlist.kind == .favorites {
            if SpecialPlaylistDragDrop.source(in: info) != nil {
                return SpecialPlaylistDragDrop.operation(info, to: playlist)
            }
            if info.draggingSource as? NSTableView == nil,
               (info.urls ?? []).contains(where: { $0.isDirectory || $0.isSupportedAudioFile }) { return .copy }
        }
        return []
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo,
                   row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
        defer { TableDragDropContext.reset() }
        guard canEdit, let playlist else { return false }
        let position = max(0, min(row, rows.count))
        if SpecialPlaylistDragDrop.source(in: info) === playlist,
           info.draggingSource as? NSTableView === tableView,
           let dragged = TableDragDropContext.data as? [SpecialPlaylistItem] {
            let ids = Set(dragged.map(\.id))
            let insertion = position - items.prefix(position).filter { ids.contains($0.id) }.count
            var reordered = items.filter { !ids.contains($0.id) }
            reordered.insert(contentsOf: items.filter { ids.contains($0.id) }, at: insertion)
            playlistCatalog.reorderSpecialPlaylist(playlist, items: reordered)
            return true
        }
        guard playlist.kind == .favorites else { return false }
        if SpecialPlaylistDragDrop.accept(info, to: playlist, at: position) { return true }
        guard info.draggingSource as? NSTableView == nil, let urls = info.urls,
              urls.contains(where: { $0.isDirectory || $0.isSupportedAudioFile }) else { return false }
        playlistCatalog.addFavoriteFiles(urls, at: position)
        return true
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard playlist != nil else { return }
        playQueueUIState.selectedRows = table.selectedRowIndexes
        onSelectionChanged?()
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        AuralTableRowView()
    }

    func tableView(_ tableView: NSTableView, shouldReorderColumn columnIndex: Int, toColumn newColumnIndex: Int) -> Bool {
        columnIndex != 0 && newColumnIndex != 0
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard rows.indices.contains(row), let column = tableColumn?.identifier else { return nil }
        let item = rows[row]
        if column == .cid_trackName {
            return makeNameCell(for: item, row: row)
        }
        if column == .cid_duration {
            let text: String
            if let time = item.time {
                text = ValueFormatter.formatSecondsToHMS(time)
            } else if viewMode == .tabular {
                return nil
            } else {
                text = "—"
            }
            return makeTextCell(text, row: row, alignment: .right, tertiary: true)
        }
        if column == .cid_index {
            return isPlaying(item) ? makePlayMarker() : makeTextCell("\(row + 1)", row: row, tertiary: true)
        }
        guard let track = item.track else { return nil }
        let value = PlayQueueTableColumn.text(for: track, column: column)
        guard let value else { return nil }
        return makeTextCell(value, row: row)
    }

    private func isPlaying(_ item: Row) -> Bool {
        let key = playlist?.currentTrackIndex.flatMap { playlist?.sequenceKey(at: $0) }
        return playlist === playbackQueue && key != nil && item.item.sequenceKey == key
    }

    private func makePlayMarker() -> NSView { SpecialPlaylistPlayMarker() }

    private func makeNameCell(for item: Row, row: Int) -> NSView {
        let name: String
        switch (viewMode, item.item) {
        case (.simple, .track(let track)): name = track.displayName
        case (.simple, .favorite(let favorite)): name = favorite.track.displayName
        default: name = item.name
        }
        let cell = makeCell(name, row: row, regularColor: systemColorScheme.primaryTextColor,
                            selectedColor: systemColorScheme.primarySelectedTextColor)
        let marker = makePlayMarker()
        marker.isHidden = viewMode != .expanded || !isPlaying(item)
        let image = viewMode == .expanded ? item.image : (item.track != nil && playlist?.kind != .bookmarks ? NSImage.imgPlayedTrack : item.image)
        let icon = NSImageView(image: image ?? NSImage())
        icon.imageScaling = .scaleProportionallyDown
        icon.contentTintColor = systemColorScheme.secondaryTextColor
        let label = NSTextField(labelWithString: name)
        label.font = systemFontScheme.normalFont
        label.lineBreakMode = .byTruncatingTail
        label.toolTip = name
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        cell.textField = label

        let titles = NSStackView(views: [label])
        titles.orientation = .vertical
        titles.alignment = .leading
        titles.spacing = 2
        if viewMode == .expanded, let detail = item.detail {
            let secondary = NSTextField(labelWithString: detail)
            secondary.font = systemFontScheme.smallFont
            secondary.lineBreakMode = .byTruncatingTail
            secondary.toolTip = detail
            secondary.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            titles.addArrangedSubview(secondary)
            cell.secondaryLabel = secondary
        }

        let contents = NSStackView(views: [marker, icon, titles])
        contents.alignment = .centerY
        contents.spacing = 7
        contents.edgeInsets = NSEdgeInsets(top: 0, left: 7, bottom: 0, right: 8)
        cell.addSubview(contents)
        contents.anchorToSuperview()
        let iconSize: CGFloat = viewMode == .expanded ? 30 : 16
        NSLayoutConstraint.activate([
            marker.widthAnchor.constraint(equalToConstant: 11),
            marker.heightAnchor.constraint(equalToConstant: 11),
            icon.widthAnchor.constraint(equalToConstant: iconSize),
            icon.heightAnchor.constraint(equalToConstant: iconSize)
        ])
        cell.backgroundStyleChanged()
        return cell
    }

    private func makeTextCell(_ text: String, row: Int, alignment: NSTextAlignment = .left, tertiary: Bool = false) -> NSView {
        let cell = makeCell(text, row: row,
                            regularColor: tertiary ? systemColorScheme.tertiaryTextColor : systemColorScheme.secondaryTextColor,
                            selectedColor: tertiary ? systemColorScheme.tertiarySelectedTextColor : systemColorScheme.secondarySelectedTextColor)
        let label = NSTextField(labelWithString: text)
        label.font = systemFontScheme.normalFont
        label.alignment = alignment
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(label)
        cell.textField = label
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -5),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        cell.backgroundStyleChanged()
        return cell
    }

    private func makeCell(_ text: String, row: Int, regularColor: NSColor, selectedColor: NSColor) -> SpecialPlaylistCell {
        let cell = SpecialPlaylistCell()
        cell.toolTip = text
        cell.rowSelectionStateFunction = { [weak table] in table?.isRowSelected(row) ?? false }
        cell.unselectedTextColor = regularColor
        cell.selectedTextColor = selectedColor
        return cell
    }

    @objc private func showFavorites() {
        playlistCatalog.openSpecialPlaylist(playlistCatalog.favoritesPlaylist)
    }

    @objc private func doubleClickedRow() {
        activateRow(table.clickedRow, params: .trackListDoubleClick)
    }

    func activateSelected() {
        guard selectedCount == 1 else { return }
        activateRow(table.selectedRow, params: .defaultParams)
    }

    private func activateRow(_ index: Int, params: PlaybackParams) {
        guard let playlist, rows.indices.contains(index) else { return }
        let item = rows[index].item
        if case .folder(let folder) = item {
            playlistCatalog.playFavorite(folder, params: params)
            return
        }
        if case .bookmark(let bookmark) = item, !bookmark.track.file.exists {
            NSAlert.showTrackNotPlayedAlertWithError(FileNotFoundError(bookmark.track.file))
            return
        }
        if let key = item.sequenceKey, let trackIndex = playlist.indexOfSequenceKey(key) {
            playbackOrch.playTrack(atIndex: trackIndex, in: playlist, params: params)
        }
    }

    func removeSelected() {
        guard canEdit, let playlist, selectedCount > 0 else { return }
        playlistCatalog.removeSpecialItems(selectedItems, from: playlist)
    }

    func removeAll() {
        guard canEdit, let playlist, !rows.isEmpty else { return }
        PlaylistClearConfirmation.clear(playlist, in: window)
    }

    func cutSelection() {
        guard canEdit, let playlist, selectedCount > 0 else { return }
        playlistCatalog.cutSpecialItems(selectedItems, from: playlist)
    }

    func move(_ movement: Movement) {
        guard canMoveSelection, let playlist else { return }
        let indices = table.selectedRowIndexes
        var updatedItems = items
        let changes: [Int: Int]
        switch movement {
        case .up: changes = updatedItems.moveItemsUp(from: indices)
        case .down: changes = updatedItems.moveItemsDown(from: indices)
        case .top: changes = updatedItems.moveItemsToTop(from: indices)
        case .bottom: changes = updatedItems.moveItemsToBottom(from: indices)
        }
        guard !changes.isEmpty else { return }
        playlistCatalog.reorderSpecialPlaylist(playlist, items: updatedItems)
        let visibleRow = movement == .down || movement == .bottom ? table.selectedRowIndexes.last : table.selectedRowIndexes.first
        if let visibleRow { table.scrollRowToVisible(visibleRow) }
    }

    func sort(_ sort: TrackListSort) {
        guard canEdit, let playlist else { return }
        let tracks = items.filter { $0.track != nil }.sorted {
            guard let lhs = $0.track, let rhs = $1.track else { return false }
            return sort.comparator(lhs, rhs)
        }
        playlistCatalog.reorderSpecialPlaylist(playlist, items: tracks + items.filter { $0.track == nil })
    }

    func exportSelection(using dialog: NSSavePanel) {
        guard let playlist, selectedCount > 0 else { return }
        let selection = selectedItems
        dialog.nameFieldStringValue = playlist.playlistName
        guard dialog.runModal() == .OK, let file = dialog.url else { return }
        playlistCatalog.tracksForExport(in: selection) { tracks in
            DispatchQueue.global(qos: .userInitiated).async {
                PlaylistIO.savePlaylist(tracks: tracks, toFile: file)
            }
        }
    }

    private func makeContextMenu(row: Int) -> NSMenu? {
        guard let playlist, rows.indices.contains(row) else { return nil }
        if !table.isRowSelected(row) { table.selectRow(row) }

        let menu = NSMenu()
        menu.autoenablesItems = false
        let selection = selectedItems
        let allTracks = selection.allSatisfy { $0.track != nil }
        let currentKey = playbackQueue.currentTrackIndex.flatMap(playbackQueue.sequenceKey(at:))
        let includesPlaying = playlist === playbackQueue && selection.contains { $0.sequenceKey != nil && $0.sequenceKey == currentKey }
        func add(_ title: String, _ symbol: String, _ action: Selector) {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            item.target = self
        }
        if allTracks {
            if selection.count == 1 && !includesPlaying {
                add("Play now", "play", #selector(playSelectionNow))
            }
            if playlist === playbackQueue && player.state.isPlayingOrPaused && !includesPlaying &&
                !playlist.isBeingModified && !player.isInGaplessPlaybackMode {
                add("Play next", "list.dash", #selector(playSelectionNext))
            }
            if selection.count == 1 {
                add("Get detailed track info", "info", #selector(showSelectionInfo))
            }
            add("Show these tracks in Finder", "folder", #selector(revealSelectionInFinder))
            menu.addItem(.separator())
        }
        if playlist.kind != .favoriteFolder {
            let remove = menu.addItem(withTitle: "Remove from \(playlist.playlistName)",
                                      action: #selector(removeFromPlaylist), keyEquivalent: "")
            remove.image = NSImage(systemSymbolName: "xmark.bin", accessibilityDescription: nil)
            remove.target = self
            remove.isEnabled = canEdit
        }
        for isMove in [false, true] where !isMove || playlist.kind != .favoriteFolder {
            let title = isMove ? "Move to playlist" : "Copy to playlist"
            let submenu = NSMenu(title: title)
            submenu.autoenablesItems = false
            for destination in playlistCatalog.playlists {
                let action = isMove ? #selector(moveToPlaylist(_:)) : #selector(copyToPlaylist(_:))
                let item = submenu.addItem(withTitle: destination.playlistName, action: action, keyEquivalent: "")
                item.target = self
                item.representedObject = destination
                item.isEnabled = !destination.isBeingModified
            }
            let item = menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
            item.image = NSImage(systemSymbolName: isMove ? "arrow.right" : "doc.on.doc", accessibilityDescription: nil)
            item.submenu = submenu
            item.isEnabled = !playlist.isBeingModified && !player.isInGaplessPlaybackMode
        }
        if playlist.kind != .favoriteFolder {
            menu.addItem(.separator())
            for movement in Movement.allCases {
                let item = menu.addItem(withTitle: movement.title, action: #selector(moveItems(_:)), keyEquivalent: "")
                item.target = self
                switch movement {
                case .up: item.image = NSImage(systemSymbolName: "arrow.up", accessibilityDescription: nil)
                case .down: item.image = NSImage(systemSymbolName: "arrow.down", accessibilityDescription: nil)
                case .top: item.image = .imgMoveToTop
                case .bottom: item.image = .imgMoveToBottom
                }
                item.tag = movement.rawValue
                item.isEnabled = canMoveSelection
            }
        }
        return menu
    }

    @objc private func playSelectionNow() { activateSelected() }

    @objc private func playSelectionNext() {
        guard let playlist, playlist === playbackQueue, !playlist.isBeingModified,
              !player.isInGaplessPlaybackMode, let index = playlist.currentTrackIndex,
              let key = playlist.sequenceKey(at: index) else { return }
        let moving = selectedItems
        guard !moving.isEmpty, moving.allSatisfy({ $0.track != nil && $0.sequenceKey != key }) else { return }
        let ids = Set(moving.map(\.id))
        var order = items.filter { !ids.contains($0.id) }
        guard let current = order.firstIndex(where: { $0.sequenceKey == key }) else { return }
        order.insert(contentsOf: moving, at: current + 1)
        if playlist.kind == .favoriteFolder {
            playlist.replaceFavorites(order.compactMap(\.track))
            Messenger.publish(.PlayQueue.specialPlaylistChanged)
        } else {
            playlistCatalog.reorderSpecialPlaylist(playlist, items: order)
        }
    }

    @objc private func showSelectionInfo() {
        guard selectedCount == 1, let track = selectedItems.first?.track else { return }
        Messenger.publish(.Player.trackInfo, payload: track)
    }

    @objc private func revealSelectionInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting(selectedItems.compactMap { $0.track?.file })
    }

    @objc private func removeFromPlaylist() { removeSelected() }

    @objc private func copyToPlaylist(_ sender: NSMenuItem) { transferSelection(sender, move: false) }
    @objc private func moveToPlaylist(_ sender: NSMenuItem) { transferSelection(sender, move: true) }

    private func transferSelection(_ sender: NSMenuItem, move: Bool) {
        guard let playlist, let destination = sender.representedObject as? PlayQueue,
              !playlist.isBeingModified, !move || canEdit else { return }
        playlistCatalog.copySpecialItems(selectedItems, from: playlist, to: destination, move: move)
    }

    @objc private func moveItems(_ sender: NSMenuItem) {
        if let movement = Movement(rawValue: sender.tag) { move(movement) }
    }
}


private final class SpecialPlaylistTable: NSTableView {
    var itemMenu: ((Int) -> NSMenu?)?

    override func menu(for event: NSEvent) -> NSMenu? {
        itemMenu?(row(at: convert(event.locationInWindow, from: nil)))
    }
}

private final class SpecialPlaylistCell: AuralTableCellView {
    weak var secondaryLabel: NSTextField?

    override func backgroundStyleChanged() {
        super.backgroundStyleChanged()
        secondaryLabel?.textColor = rowIsSelected
            ? systemColorScheme.secondarySelectedTextColor
            : systemColorScheme.secondaryTextColor
    }
}

/// Draw directly so selected-row emphasis cannot replace the active-control color.
private final class SpecialPlaylistPlayMarker: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let side: CGFloat = 10
        let rect = NSRect(x: bounds.midX - side / 2, y: bounds.midY - side / 2, width: side, height: side)
        let path = NSBezierPath()
        path.move(to: NSPoint(x: rect.minX, y: rect.minY))
        path.line(to: NSPoint(x: rect.minX, y: rect.maxY))
        path.line(to: NSPoint(x: rect.maxX, y: rect.midY))
        path.close()
        systemColorScheme.activeControlColor.setFill()
        path.fill()
    }
}
