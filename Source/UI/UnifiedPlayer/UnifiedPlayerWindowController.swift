//
//  UnifiedPlayerWindowController.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//  

import Cocoa

class UnifiedPlayerWindowController: NSWindowController {
    
    override var windowNibName: NSNib.Name? {"UnifiedPlayerWindow"}
    
    @IBOutlet weak var logoImage: TintedImageView!
    @IBOutlet weak var rootContainerBox: NSBox!
    
    @IBOutlet weak var btnQuit: TintedImageButton!
    @IBOutlet weak var btnMinimize: TintedImageButton!
    @IBOutlet weak var btnPresentationModeMenu: NSPopUpButton!
    @IBOutlet weak var btnViewMenu: NSPopUpButton!
    
    private var viewPopupMenuContainer: ViewPopupMenuContainer = .init()
    private let visualizerWindow = WindowLoader(windowID: .visualizer, windowControllerType: VisualizerWindowController.self)
    private var effectShortcutButtons: [EffectsUnitTabButton] = []

    var isShowingVisualizer: Bool { visualizerWindow.isWindowVisible }
    private lazy var settingsMenuIconItem: TintedIconMenuItem = viewPopupMenuContainer.menuIconItem
    
    @IBOutlet weak var rootSplitView: NSSplitView!
    @IBOutlet weak var browserSplitView: NSSplitView!
    
    // The tab group that switches between the 4 playlist views
    @IBOutlet weak var tabGroup: NSTabView!
    
    lazy var buttonColorChangeReceivers: [ColorSchemePropertyChangeReceiver] = [btnQuit, btnPresentationModeMenu, btnMinimize, settingsMenuIconItem]
    
    // MARK: View Controllers ----------------------------------------
    
    let playerViewController: UnifiedPlayerViewController = .init()
    let waveformViewController: UnifiedPlayerWaveformContainerViewController = .init()
    
    private let sidebarController = PlaylistSidebarViewController()
    private let playQueueController: PlayQueueContainerViewController = .init()
    
    private lazy var effectsViewLoader: LazyViewLoader<EffectsSheetViewController> = .init()
    var effectsSheetViewController: EffectsSheetViewController {effectsViewLoader.controller}
    
    private lazy var lyricsViewLoader: LazyViewLoader<LyricsSheetViewController> = .init()
    var lyricsSheetViewController: LyricsSheetViewController {lyricsViewLoader.controller}
    
    private lazy var chaptersListViewLoader: LazyViewLoader<ChaptersListViewController> = .init()
    private var chaptersListController: ChaptersListViewController {chaptersListViewLoader.controller}
    
//    private lazy var libraryTracksController: LibraryTracksViewController = LibraryTracksViewController()
//    private lazy var libraryArtistsController: LibraryArtistsViewController = LibraryArtistsViewController()
//    private lazy var libraryAlbumsController: LibraryAlbumsViewController = LibraryAlbumsViewController()
//    private lazy var libraryGenresController: LibraryGenresViewController = LibraryGenresViewController()
//    private lazy var libraryDecadesController: LibraryDecadesViewController = LibraryDecadesViewController()
//    
//    private lazy var tuneBrowserViewController: TuneBrowserViewController = TuneBrowserViewController()
//    
//    private lazy var playlistsViewController: PlaylistsViewController = PlaylistsViewController()
    
    lazy var messenger: Messenger = Messenger(for: self)
    
    var eventMonitor: EventMonitor! = EventMonitor()
    
    var gesturesPreferences: GesturesControlsPreferences {preferences.controlsPreferences.gestures}
    
    // One-time setup
    override func windowDidLoad() {
        
        super.windowDidLoad()

        if #available(macOS 13.0, *) {
            // Set the role before first showing the window. After a mode switch, Stage Manager
            // can otherwise move the window back when the user finishes dragging it.
            theWindow.collectionBehavior.insert(.primary)
        }
        
        initWindow()
        theWindow.delegate = self

        if let frame = unifiedPlayerUIState.windowFrame {
            theWindow.setFrame(frame, display: false)
            if !NSScreen.screens.contains(where: { $0.visibleFrame.contains(theWindow.frame) }) {
                theWindow.center()
            }
        }

        setUpEventHandling()
        
        if unifiedPlayerUIState.sidebarItems.contains(.chaptersListItem) {
            addChaptersListView()
        }
        
        messenger.subscribe(to: .UnifiedPlayer.showModule, handler: showModule(forItem:))
        messenger.subscribe(to: .UnifiedPlayer.hideModule, handler: hideModule(forItem:))
        
        messenger.subscribe(to: .View.togglePlayQueue, handler: showPlayQueue)
        messenger.subscribe(to: .View.toggleEffects, handler: toggleEffects)
        messenger.subscribe(to: .Effects.sheetDismissed) { [weak self] in
            guard let self else { return }
            appDelegate.playQueueMenuRootItem.enableIf(self.isShowingPlayQueue)
        }
        messenger.subscribe(to: .View.toggleChaptersList, handler: viewChaptersList)
        messenger.subscribe(to: .View.toggleLyrics, handler: toggleLyrics)
        messenger.subscribe(to: .View.toggleVisualizer, handler: toggleVisualizer)
        messenger.subscribe(to: .View.toggleWaveform, handler: toggleWaveform)
        messenger.subscribe(to: .View.changeWindowCornerRadius, handler: changeWindowCornerRadius(to:))
        
        messenger.subscribe(to: .Player.trackTransitioned, handler: trackTransitioned(notif:))
        
        
        messenger.subscribe(to: .Application.willExit, handler: preApplicationExit)
        
        colorSchemesManager.registerSchemeObserver(self)
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.captionTextColor, changeReceiver: logoImage)
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.backgroundColor, changeReceiver: rootContainerBox)
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.buttonColor, changeReceivers: buttonColorChangeReceivers)
    }
    
    // Set window properties
    private func initWindow() {
        
        changeWindowCornerRadius(to: playerUIState.cornerRadius)
        playerViewController.forceLoadingOfView()
        
        rootSplitView.addAndAnchorSubView(playerViewController.view, underArrangedSubviewAt: 0)
        rootSplitView.addAndAnchorSubView(waveformViewController.view, underArrangedSubviewAt: 1)
        showOrHideWaveform()
        
        sidebarController.onSelection = { [weak self] in
            self?.showPlayQueue()
            self?.playQueueController.playlistSelectionChanged()
        }
        sidebarController.onChapters = { [weak self] in self?.showChaptersList() }
        playQueueController.togglePlaylistSidebar = { [weak self] in self?.togglePlaylistSidebar() }
        playQueueController.onSearchPlaylistRevealed = { [weak self] in self?.sidebarController.reloadPlaylists() }
        browserSplitView.addAndAnchorSubView(sidebarController.view, underArrangedSubviewAt: 0)
        browserSplitView.delegate = self
        DispatchQueue.main.async { [weak self] in self?.restorePlaylistSidebarWidth() }
        browserSplitView.subviews.first?.showIf(unifiedPlayerUIState.isSidebarShown)
        
        tabGroup.addAndAnchorSubView(forController: playQueueController)
        showPlayQueue()
        playQueueController.setPlaylistSidebarVisible(unifiedPlayerUIState.isSidebarShown)
        
        viewPopupMenuContainer.forceLoadingOfView()
        btnViewMenu.menu?.importItems(from: viewPopupMenuContainer.popupMenu)
        installEffectShortcuts()
        
//        tabGroup.addAndAnchorSubView(forController: libraryTracksController)
//        tabGroup.addAndAnchorSubView(forController: libraryArtistsController)
//        tabGroup.addAndAnchorSubView(forController: libraryAlbumsController)
//        tabGroup.addAndAnchorSubView(forController: libraryGenresController)
//        tabGroup.addAndAnchorSubView(forController: libraryDecadesController)
//
//        tabGroup.addAndAnchorSubView(forController: tuneBrowserViewController)
//
//        tabGroup.addAndAnchorSubView(forController: playlistsViewController)
    }
    
    override func destroy() {
        savePlaylistSidebarWidth()
        close()
        
        eventMonitor.stopMonitoring()
        eventMonitor = nil
        
//        [playerController, sidebarController, playQueueController, libraryTracksController, libraryArtistsController, libraryAlbumsController, libraryGenresController, libraryDecadesController, tuneBrowserViewController, playlistsViewController].forEach {$0.destroy()}
        
        [playerViewController, sidebarController, playQueueController, waveformViewController, lyricsSheetViewController].forEach {$0.destroy()}
        
        fxUnitStateObserverRegistry.removeNativeAndCompositeObservers(effectShortcutButtons)
        effectsViewLoader.destroy()
        visualizerWindow.destroy()
        chaptersListViewLoader.destroy()
        
        messenger.unsubscribeFromAll()
    }
    
    // MARK: Actions -----------------------------------------------------------
    
    // Quits the app
    @IBAction func quitAction(_ sender: AnyObject) {
        
        preApplicationExit()
        NSApp.terminate(self)
    }
    
    private func preApplicationExit() {
        savePlaylistSidebarWidth()
        unifiedPlayerUIState.windowFrame = theWindow.frame
    }
    
    // Minimizes the window (and any child windows)
    @IBAction func minimizeAction(_ sender: AnyObject) {
        theWindow.miniaturize(self)
    }
    
    @IBAction func showEffectsPanelAction(_ sender: AnyObject) {
        showEffects()
    }
    
    private func installEffectShortcuts() {
        guard let titleBar = btnViewMenu.superview else { return }
        let units: [EffectsUnitType] = [.master, .eq, .pitch, .time, .reverb, .delay, .filter, .au, .devices]
        let effectsUnits = audioGraph.allUnits
        effectShortcutButtons = units.map { unit in
            let cell = EffectsUnitTabButtonCell()
            let button = EffectsUnitTabButton(frame: .zero)
            button.cell = cell
            button.setButtonType(.momentaryChange)
            button.imagePosition = .imageOnly
            button.isBordered = false
            button.translatesAutoresizingMaskIntoConstraints = false
            button.tag = unit.rawValue
            button.target = self
            button.action = #selector(openEffectShortcut(_:))
            button.setAccessibilityLabel(unit.caption)

            switch unit {
            case .master:
                (cell.imgWidth, cell.imgHeight) = System.osVersion.majorVersion == 11 ? (13, 13) : (18, 12)
                button.image = unit.icon
            case .au:
                (cell.imgWidth, cell.imgHeight) = (18, 13)
                button.image = unit.icon
            case .devices:
                (cell.imgWidth, cell.imgHeight) = (12, 15)
                button.image = NSImage(systemSymbolName: "hifispeaker.fill", accessibilityDescription: nil)
            default:
                button.image = unit.icon
            }

            if unit == .devices {
                button.toolTip = unit.caption
            } else {
                button.offStateTooltip = "\(unit.caption) (Bypassed)"
                button.onStateTooltip = "\(unit.caption) (Active)"
                button.mixedStateTooltip = "\(unit.caption) (Bypassed by Master unit)"
                if unit == .au {
                    fxUnitStateObserverRegistry.registerAUCompositeStateObserver(button)
                } else if let effect = effectsUnits.first(where: { $0.unitType == unit }) {
                    fxUnitStateObserverRegistry.registerObserver(button, forFXUnit: effect)
                }
            }
            NSLayoutConstraint.activate([
                button.widthAnchor.constraint(equalToConstant: 20),
                button.heightAnchor.constraint(equalToConstant: 22)
            ])
            return button
        }

        let shortcuts = NSStackView(views: effectShortcutButtons)
        shortcuts.orientation = .horizontal
        shortcuts.spacing = 4
        shortcuts.translatesAutoresizingMaskIntoConstraints = false
        titleBar.addSubview(shortcuts)
        NSLayoutConstraint.activate([
            shortcuts.trailingAnchor.constraint(equalTo: btnViewMenu.leadingAnchor, constant: -10),
            shortcuts.centerYAnchor.constraint(equalTo: btnViewMenu.centerYAnchor)
        ])
        colorSchemesManager.registerPropertyObserver(self, forProperties: [
            \.activeControlColor, \.inactiveControlColor, \.suppressedControlColor
        ]) { [weak self] _ in
            self?.effectShortcutButtons.forEach { $0.redraw() }
        }
    }

    @objc private func openEffectShortcut(_ sender: EffectsUnitTabButton) {
        guard let unit = EffectsUnitType(rawValue: sender.tag) else { return }
        showEffects(on: unit)
    }

    private func savePlaylistSidebarWidth() {
        guard unifiedPlayerUIState.isSidebarShown, let sidebar = browserSplitView.subviews.first else { return }
        PlaylistSidebarViewController.saveWidth(sidebar.frame.width, for: "unified")
    }

    private func restorePlaylistSidebarWidth() {
        guard unifiedPlayerUIState.isSidebarShown else { return }
        let width = min(PlaylistSidebarViewController.savedWidth(for: "unified"), max(PlaylistSidebarViewController.minimumWidth, browserSplitView.bounds.width - 240))
        browserSplitView.setPosition(width, ofDividerAt: 0)
    }

    private func togglePlaylistSidebar() {
        if unifiedPlayerUIState.isSidebarShown, let sidebar = browserSplitView.subviews.first {
            PlaylistSidebarViewController.saveWidth(sidebar.frame.width, for: "unified")
        }
        unifiedPlayerUIState.isSidebarShown.toggle()
        browserSplitView.subviews.first?.showIf(unifiedPlayerUIState.isSidebarShown)
        playQueueController.setPlaylistSidebarVisible(unifiedPlayerUIState.isSidebarShown)
        if unifiedPlayerUIState.isSidebarShown { restorePlaylistSidebarWidth() }
    }
    
    // MARK: Message handling -----------------------------------------------------------
    
    private func toggleEffects() {
        isShowingEffects ? hideEffects() : showEffects()
    }
    
    private func showEffects(on tab: EffectsUnitType = .master) {
        let sheet = effectsSheetViewController
        if sheet.isGlassPresented {
            sheet.effectsViewController.showTab(tab)
            return
        }

        dismissAttachedSheet()
        sheet.initialTab = tab
        sheet.presentGlass(from: playerViewController)
        appDelegate.playQueueMenuRootItem.disable()
    }
    
    private func hideEffects() {
        effectsSheetViewController.endSheet()
    }
    
    func changeWindowCornerRadius(to radius: CGFloat) {
        rootContainerBox.cornerRadius = radius.clamped(to: 0...20)
    }
    
    private func showModule(forItem item: UnifiedPlayerSidebarItem) {
        
////        if tab == .playlists {
////            messenger.publish(.playlists_showPlaylist, payload: item.displayName)
////            
////        } else if tab == .fileSystem,
////                  let folder = item.tuneBrowserFolder, let tree = item.tuneBrowserTree {
////                       
////                   tuneBrowserViewController.showFolder(folder, inTree: tree, updateHistory: true)
////               }

        switch item.module {
            
        case .playQueue:
            showPlayQueue()
            
        case .chaptersList:
            showChaptersList()
            
        default:
            
            return
        }
    }
    
    private func toggleVisualizer() {
        if visualizerWindow.isWindowVisible {
            visualizerWindow.close()
            return
        }

        if !visualizerWindow.isWindowLoaded {
            visualizerWindow.restore()
            visualizerWindow.window.center()
        }
        visualizerWindow.showWindow()
        let window = visualizerWindow.window!
        window.ensureVisible()
        if preferences.viewPreferences.windowMagnetism, window.parent !== theWindow {
            theWindow.addChildWindow(window, ordered: .above)
        }
    }

    private func toggleWaveform() {
        
        unifiedPlayerUIState.isWaveformShown.toggle()
        showOrHideWaveform()
    }
    
    private func showOrHideWaveform() {
        rootSplitView.subviews[1].showIf(unifiedPlayerUIState.isWaveformShown)
    }
    
    private func showPlayQueue() {
        
        tabGroup.selectTabViewItem(at: 0)
        unifiedPlayerUIState.sidebarSelectedItem = .playQueueItem
        appDelegate.playQueueMenuRootItem.enable()
    }
    
    private func showChaptersList() {
        
        tabGroup.selectLastTabViewItem(self)
        unifiedPlayerUIState.sidebarSelectedItem = .chaptersListItem
        appDelegate.playQueueMenuRootItem.disable()
    }
    
    private func toggleLyrics() {
        attachedSheetViewController == lyricsSheetViewController ? hideLyrics() : showLyrics()
    }
    
    private func showLyrics() {
        if isShowingEffects { hideEffects() }
        
        dismissAttachedSheet()
        playerViewController.presentAsSheet(lyricsSheetViewController)
        appDelegate.playQueueMenuRootItem.disable()
    }
    
    private func hideLyrics() {
        lyricsSheetViewController.endSheet()
    }
    
    private func hideModule(forItem item: UnifiedPlayerSidebarItem) {
        
        switch item.module {
            
        case .chaptersList:
            closeChaptersList()
            
        default:
            return
        }
    }
    
    private func viewChaptersList() {
        
        addChaptersListView()
        showChaptersList()
    }
    
    private func addChaptersListView() {
        
        if tabGroup.tabViewItems.count == 1 {
            tabGroup.addAndAnchorSubView(forController: chaptersListController)
        }
        sidebarController.showChaptersButton(true)
    }
    
    private func closeChaptersList() {
        
        if tabGroup.tabViewItems.count > 1 {
            let wasShowingChapters = tabGroup.selectedIndex != 0
            tabGroup.removeTabViewItem(tabGroup.tabViewItem(at: 1))
            sidebarController.showChaptersButton(false)
            if wasShowingChapters {
                showPlayQueue()
            }
        }
    }
    
    private func trackTransitioned(notif: TrackTransitionNotification) {
        
        if let newTrack = notif.endTrack {
            let isShowingSpecialPlayback = playlistCatalog.selected.isSpecial && playlistCatalog.selected === playbackQueue
            
            if newTrack.hasChapters, preferences.playQueuePreferences.showChaptersList {
                addChaptersListView()
                if !playQueueUIState.isShowingSearch && !isShowingSpecialPlayback {
                    showChaptersList()
                }
                
            } else {
                closeChaptersList()
            }
            
            if !playQueueUIState.isShowingSearch, !isShowingSpecialPlayback, preferences.metadataPreferences.lyrics.showWindowWhenPresent,
                PlaybackSession.currentSession?.allowsAutomaticLyricsWindow == true, newTrack.hasLyrics {
                
                showLyrics()
            }
            
        } else {
            closeChaptersList()
        }
    }
    

}

extension UnifiedPlayerWindowController: NSSplitViewDelegate {
    func splitViewDidResizeSubviews(_ notification: Notification) {
        guard notification.object as? NSSplitView === browserSplitView,
              unifiedPlayerUIState.isSidebarShown, NSEvent.pressedMouseButtons & 1 != 0,
              let sidebar = browserSplitView.subviews.first else { return }
        PlaylistSidebarViewController.saveWidth(sidebar.frame.width, for: "unified")
    }

    
    func splitView(_ splitView: NSSplitView, constrainMinCoordinate proposedMinimumPosition: CGFloat,
                   ofSubviewAt dividerIndex: Int) -> CGFloat {
        guard splitView === browserSplitView, unifiedPlayerUIState.isSidebarShown else { return proposedMinimumPosition }
        return proposedMinimumPosition + PlaylistSidebarViewController.minimumWidth
    }

    func splitView(_ splitView: NSSplitView, shouldHideDividerAt dividerIndex: Int) -> Bool {
        !unifiedPlayerUIState.isSidebarShown
    }
}

extension UnifiedPlayerWindowController: ColorSchemeObserver {
    
    func colorSchemeChanged() {
        
        logoImage.colorChanged(systemColorScheme.captionTextColor)
        
        rootContainerBox.fillColor = systemColorScheme.backgroundColor
        effectShortcutButtons.forEach { $0.redraw() }
        
        buttonColorChangeReceivers.forEach {
            $0.colorChanged(systemColorScheme.buttonColor)
        }
    }
}

extension UnifiedPlayerWindowController: NSWindowDelegate {
    
    func windowDidResize(_ notification: Notification) {
        playerViewController.windowResized()
    }
}
