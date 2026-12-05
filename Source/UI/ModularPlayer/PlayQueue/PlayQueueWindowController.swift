//
//  PlayQueueWindowController.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//  

import Cocoa

class PlayQueueWindowController: NSWindowController, ColorSchemeObserver {

    override var windowNibName: NSNib.Name? {"PlayQueueWindow"}
    
    @IBOutlet weak var rootContainer: NSBox!
    @IBOutlet weak var btnClose: TintedImageButton!
    @IBOutlet weak var containerView: NSView!
    private lazy var btnCloseConstraints: LayoutConstraintsManager = LayoutConstraintsManager(for: btnClose)
    
    private lazy var containerViewController: PlayQueueContainerViewController = .init()
    private let sidebarController = PlaylistSidebarViewController()
    private let playlistSplit = NSSplitView()
    private let sidebarPane = NSView()
    private let tracksPane = NSView()
    private var sidebarWidth = PlaylistSidebarViewController.savedWidth(for: "modular")
    private let minimumTracksWidth: CGFloat = 240
    
    var eventMonitor: EventMonitor! = EventMonitor()
    
    lazy var messenger: Messenger = Messenger(for: self)
    
    override func windowDidLoad() {
        
        super.windowDidLoad()
        
        theWindow.isMovableByWindowBackground = true
        
        installPlaylistLayout()
        
        // Bring the 'X' (Close) button to the front and constrain it.
        btnClose.bringToFront()

        btnCloseConstraints.setWidth(10)
        btnCloseConstraints.setHeight(10)
        btnCloseConstraints.setLeading(relatedToLeadingOf: btnClose.superview!, offset: 10)
        btnCloseConstraints.setTop(relatedToTopOf: btnClose.superview!, offset: 15)
        
        colorSchemesManager.registerSchemeObserver(self)
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.backgroundColor, changeReceiver: rootContainer)
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.buttonColor, changeReceiver: btnClose)
        
        changeWindowCornerRadius(playerUIState.cornerRadius)
        messenger.subscribe(to: .View.changeWindowCornerRadius, handler: changeWindowCornerRadius(_:))
        messenger.subscribeAsync(to: .Player.trackTransitioned, handler: trackTransitioned(_:))
        
        messenger.subscribe(to: .Application.willExit, handler: saveSidebarWidth)
        setUpEventHandling()
    }
    
    private func installPlaylistLayout() {
        sidebarController.onSelection = { [weak self] in self?.containerViewController.playlistSelectionChanged() }
        containerViewController.onSearchPlaylistRevealed = { [weak self] in self?.sidebarController.reloadPlaylists() }
        containerViewController.togglePlaylistSidebar = { [weak self] in
            playQueueUIState.isModularSidebarShown.toggle()
            self?.updateSidebarVisibility()
        }

        let sidebar = sidebarController.view
        sidebarPane.addSubview(sidebar)
        sidebar.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            sidebar.leadingAnchor.constraint(equalTo: sidebarPane.leadingAnchor),
            sidebar.trailingAnchor.constraint(equalTo: sidebarPane.trailingAnchor),
            sidebar.topAnchor.constraint(equalTo: sidebarPane.topAnchor, constant: 24),
            sidebar.bottomAnchor.constraint(equalTo: sidebarPane.bottomAnchor)
        ])

        let tracks = containerViewController.view
        tracksPane.addSubview(tracks)
        tracks.anchorToSuperview()

        playlistSplit.isVertical = true
        playlistSplit.dividerStyle = .thin
        playlistSplit.arrangesAllSubviews = false
        playlistSplit.frame = containerView.bounds
        playlistSplit.addArrangedSubview(tracksPane)
        playlistSplit.delegate = self
        containerView.addSubview(playlistSplit)
        playlistSplit.anchorToSuperview()
        updateSidebarVisibility()
    }

    private func updateSidebarVisibility() {
        let shown = playQueueUIState.isModularSidebarShown
        if shown, sidebarPane.superview == nil {
            playlistSplit.insertArrangedSubview(sidebarPane, at: 0)
            sidebarPane.frame.size.width = sidebarWidth
        } else if !shown, sidebarPane.superview != nil {
            saveSidebarWidth()
            sidebarWidth = sidebarPane.frame.width
            playlistSplit.removeArrangedSubview(sidebarPane)
            sidebarPane.removeFromSuperview()
        }
        resizePlaylistPanes()
        containerViewController.setPlaylistSidebarVisible(shown)
    }

    private func saveSidebarWidth() {
        guard sidebarPane.superview != nil else { return }
        PlaylistSidebarViewController.saveWidth(sidebarPane.frame.width, for: "modular")
    }

    private func resizePlaylistPanes() {
        var tracksFrame = playlistSplit.bounds
        if sidebarPane.superview != nil {
            let upperBound = max(0, tracksFrame.width - playlistSplit.dividerThickness)
            let maximumWidth = max(0, upperBound - minimumTracksWidth)
            let minimumWidth = min(PlaylistSidebarViewController.minimumWidth, upperBound)
            let requestedWidth = NSEvent.pressedMouseButtons & 1 != 0 && NSApp.currentEvent?.type == .leftMouseDragged
                ? sidebarPane.frame.width : sidebarWidth
            let width = max(minimumWidth, min(requestedWidth, maximumWidth))
            sidebarPane.frame = NSRect(x: tracksFrame.minX, y: tracksFrame.minY,
                                       width: width, height: tracksFrame.height)
            let sidebarSpace = min(tracksFrame.width, width + playlistSplit.dividerThickness)
            tracksFrame.origin.x += sidebarSpace
            tracksFrame.size.width -= sidebarSpace
        }
        tracksPane.frame = tracksFrame
    }

    func isQueueDragArea(at windowPoint: NSPoint) -> Bool {
        let point = playlistSplit.convert(windowPoint, from: nil)
        let bounds = playlistSplit.bounds
        let distanceFromTop = playlistSplit.isFlipped ? point.y - bounds.minY : bounds.maxY - point.y
        guard bounds.contains(point), (4..<32).contains(distanceFromTop) else { return false }

        let sidebarShown = sidebarPane.superview != nil
        if sidebarShown {
            let divider = sidebarPane.frame.maxX + playlistSplit.dividerThickness / 2
            if abs(point.x - divider) <= 5 { return false }
            if point.x < divider && distanceFromTop >= 24 { return false }
        }
        return true
    }

    func trackTransitioned(_ notif: TrackTransitionNotification) {
        
        windowLayoutsManager.updatePlaybackWindow(.chaptersList) {
            if player.chapterCount == 0 {
                windowLayoutsManager.hideWindow(withId: .chaptersList)
            } else if preferences.playQueuePreferences.showChaptersList {
                windowLayoutsManager.showWindow(withId: .chaptersList)
            }
        }
    }
    
    func colorSchemeChanged() {
        
        rootContainer.fillColor = systemColorScheme.backgroundColor
        btnClose.contentTintColor = systemColorScheme.buttonColor
    }
    
    // MARK: Actions ----------------------------------------------------------------------------------
    
    @IBAction func closeAction(_ sender: NSButton) {
        
        windowLayoutsManager.toggleWindow(withId: .playQueue)
        appDelegate.playQueueMenuRootItem.disable()
    }
    
    // MARK: Notification handling ----------------------------------------------------------------------------------
    
    private func changeWindowCornerRadius(_ radius: CGFloat) {
        rootContainer.cornerRadius = radius
    }
    
    override func destroy() {
        saveSidebarWidth()
        close()
        
        containerViewController.destroy()
        sidebarController.destroy()
        messenger.unsubscribeFromAll()
        
        eventMonitor.stopMonitoring()
        eventMonitor = nil
    }
}


extension PlayQueueWindowController: NSSplitViewDelegate {
    func splitViewDidResizeSubviews(_ notification: Notification) {
        guard sidebarPane.superview != nil, NSEvent.pressedMouseButtons & 1 != 0 else { return }
        sidebarWidth = sidebarPane.frame.width
        PlaylistSidebarViewController.saveWidth(sidebarWidth, for: "modular")
    }

    func splitView(_ splitView: NSSplitView, resizeSubviewsWithOldSize oldSize: NSSize) {
        resizePlaylistPanes()
    }

    func splitView(_ splitView: NSSplitView, constrainMinCoordinate proposedMinimumPosition: CGFloat,
                   ofSubviewAt dividerIndex: Int) -> CGFloat {
        proposedMinimumPosition + PlaylistSidebarViewController.minimumWidth
    }

    func splitView(_ splitView: NSSplitView, constrainMaxCoordinate proposedMaximumPosition: CGFloat,
                   ofSubviewAt dividerIndex: Int) -> CGFloat {
        max(splitView.bounds.minX + PlaylistSidebarViewController.minimumWidth,
            proposedMaximumPosition - minimumTracksWidth)
    }
}
