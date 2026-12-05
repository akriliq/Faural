//
//  ModularPlayerWindowController.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//
import Cocoa

/*
    Window controller for the main application window.
 */
class ModularPlayerWindowController: NSWindowController {
    
    override var windowNibName: NSNib.Name? {"ModularPlayerWindow"}
    
    @IBOutlet weak var logoImage: TintedImageView!
    
    // The box that encloses the Now Playing info section
    @IBOutlet weak var rootContainerBox: NSBox!
    @IBOutlet weak var containerBox: NSBox!
    
    private let playerViewController: ModularPlayerViewController = ModularPlayerViewController()
    
    @IBOutlet weak var btnQuit: TintedImageButton!
    @IBOutlet weak var btnMinimize: TintedImageButton!
    @IBOutlet weak var btnWindowLock: TintedImageButton!
    
    @IBOutlet weak var btnPresentationModeMenu: NSPopUpButton!
    @IBOutlet weak var btnViewMenu: NSPopUpButton!
    
    private var viewPopupMenuContainer: ViewPopupMenuContainer = .init()
    private lazy var settingsMenuIconItem: TintedIconMenuItem = viewPopupMenuContainer.menuIconItem
    
    var eventMonitor: EventMonitor! = EventMonitor()
    
    let controlsPreferences: GesturesControlsPreferences = preferences.controlsPreferences.gestures
    
    lazy var buttonColorChangeReceivers: [ColorSchemePropertyChangeReceiver] = [btnQuit, btnPresentationModeMenu, btnMinimize, settingsMenuIconItem]
    
    lazy var messenger = Messenger(for: self)
    
    // MARK: Setup
    
    // One-time setup
    override func windowDidLoad() {
        
        theWindow.isMovableByWindowBackground = true
        
        initWindow()
        
        setUpEventHandling()
        initSubscriptions()
        
        super.windowDidLoad()
        theWindow.delegate = self
    }
    
    // Set window properties
    private func initWindow() {
        
        containerBox.addSubview(playerViewController.view)
        playerViewController.view.anchorToSuperview()
        
        changeWindowCornerRadius(to: playerUIState.cornerRadius)
        
        viewPopupMenuContainer.forceLoadingOfView()
        btnViewMenu.menu?.importItems(from: viewPopupMenuContainer.popupMenu)
        updateWindowLockButton()
    }
    
    private func initSubscriptions() {
        
        messenger.subscribe(to: .View.togglePlayQueue, handler: togglePlayQueue)
        messenger.subscribe(to: .View.toggleEffects, handler: toggleEffects)
        messenger.subscribe(to: .View.toggleLyrics, handler: toggleLyrics)
        messenger.subscribe(to: .View.toggleChaptersList, handler: toggleChaptersList)
        messenger.subscribe(to: .View.toggleVisualizer, handler: toggleVisualizer)
        messenger.subscribe(to: .View.toggleWaveform, handler: toggleWaveform)
        messenger.subscribe(to: .View.toggleTrackInfo, handler: toggleTrackInfo)
        messenger.subscribe(to: .View.toggleWindowLock, handler: toggleWindowLock)
        messenger.subscribe(to: .View.changeWindowCornerRadius, handler: changeWindowCornerRadius(to:))
        
        
        colorSchemesManager.registerSchemeObserver(self)
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.captionTextColor, changeReceiver: logoImage)
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.backgroundColor, changeReceiver: rootContainerBox)
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.buttonColor, changeReceivers: buttonColorChangeReceivers)
        colorSchemesManager.registerPropertyObserver(self, forProperties: [\.activeControlColor, \.inactiveControlColor],
                                                     handler: { [weak self] _ in self?.updateWindowLockButtonColor() })
    }
    
    override func destroy() {
        
        close()
        
        eventMonitor?.stopMonitoring()
        eventMonitor = nil
        
        playerViewController.destroy()
        messenger.unsubscribeFromAll()
        colorSchemesManager.removePropertyObservers(self, forProperties: \.activeControlColor, \.inactiveControlColor)
        
        SingletonPopoverViewController.destroy()
        StringInputPopoverViewController.destroy()
        SingletonWindowController.destroy()
    }
    
    // MARK: Actions -----------------------------------------------------------
    
    // Quits the app
    @IBAction func quitAction(_ sender: AnyObject) {
        NSApp.terminate(self)
    }
    
    // Minimizes the window (and any child windows)
    @IBAction func minimizeAction(_ sender: AnyObject) {
        theWindow.miniaturize(self)
    }

    @IBAction func toggleWindowLockAction(_ sender: NSButton) {
        toggleWindowLock()
    }

    private func toggleWindowLock() {
        windowLayoutsManager.toggleWindowLock()
        updateWindowLockButton()
    }

    private func updateWindowLockButton() {
        let isLocked = windowLayoutsManager.areWindowsLocked
        let label = isLocked ? "Unlock module positions" : "Lock module positions"
        btnWindowLock.image = NSImage(systemSymbolName: isLocked ? "lock" : "lock.open", accessibilityDescription: label)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .regular))
        btnWindowLock.toolTip = label
        btnWindowLock.setAccessibilityLabel(label)
        updateWindowLockButtonColor()
    }

    private func updateWindowLockButtonColor() {
        btnWindowLock.contentTintColor = windowLayoutsManager.areWindowsLocked
            ? systemColorScheme.activeControlColor : systemColorScheme.inactiveControlColor
    }
    
    // MARK: Message handling -----------------------------------------------------------
    
    private func togglePlayQueue() {
        
        windowLayoutsManager.toggleWindow(withId: .playQueue)
        appDelegate.playQueueMenuRootItem.enableIf(windowLayoutsManager.isShowingPlayQueue)
    }
    
    private func toggleEffects() {
        windowLayoutsManager.toggleWindow(withId: .effects)
    }

    private func toggleLyrics() {
        windowLayoutsManager.toggleWindow(withId: .lyrics)
    }

    private func toggleChaptersList() {
        windowLayoutsManager.toggleWindow(withId: .chaptersList)
    }
    
    private func toggleVisualizer() {
        windowLayoutsManager.toggleWindow(withId: .visualizer)
    }
    
    private func toggleWaveform() {
        windowLayoutsManager.toggleWindow(withId: .waveform)
    }

    private func toggleTrackInfo() {
        if windowLayoutsManager.isShowingWindow(withId: .trackInfo) {
            windowLayoutsManager.hideWindow(withId: .trackInfo)
        } else if player.state.isPlayingOrPaused {
            playerViewController.showTrackInfo(for: nil)
        } else {
            windowLayoutsManager.showWindow(withId: .trackInfo)
        }
    }
    
    func changeWindowCornerRadius(to radius: CGFloat) {
        rootContainerBox.cornerRadius = radius.clamped(to: 0...20)
    }
    

}

extension ModularPlayerWindowController: ColorSchemeObserver {
    
    func colorSchemeChanged() {
        
        logoImage.contentTintColor = systemColorScheme.captionTextColor
        rootContainerBox.fillColor = systemColorScheme.backgroundColor
        
        buttonColorChangeReceivers.forEach {
            $0.colorChanged(systemColorScheme.buttonColor)
        }
        updateWindowLockButtonColor()
    }
}

extension ModularPlayerWindowController: NSWindowDelegate {

    func windowWillMove(_ notification: Notification) {
        guard let window = notification.object as? SnappingWindow, window.isMovable,
              NSEvent.pressedMouseButtons & 1 != 0 else { return }
        let event = NSApp.currentEvent
        let isMouseDrag = event?.window === window
            && (event?.type == .leftMouseDown || event?.type == .leftMouseDragged)
        guard windowLayoutsManager.canHandleWindowEvents, window.userMovingWindow || isMouseDrag else { return }
        window.beginTrackingWindowDrag()
    }

    func windowDidMove(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        windowLayoutsManager.playerWindowMoved(window)
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        windowLayoutsManager.reconcileModuleAttachments()
    }

    func windowDidResize(_ notification: Notification) {
        playerViewController.windowResized()
    }
}
