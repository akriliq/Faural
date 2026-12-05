//
//  WindowLayoutsManager.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//
import Cocoa

class WindowLayoutsManager: UserManagedObjects<WindowLayout>, Destroyable, Restorable {
    
    private var windowLoaders: [WindowLoader] = []
    private lazy var windowShadows = ModularWindowShadows(canUpdate: { [weak self] in
        self?.canHandleWindowEvents == true
    })
    private var activationObservers: [NSObjectProtocol] = []
    private var lockedDragMonitor: Any?
    private var acceptsWindowEvents = false
    var canHandleWindowEvents: Bool { acceptsWindowEvents && NSApp.isActive && !NSApp.isHidden }
    private var pendingPlaybackUpdates: [WindowID: () -> Void] = [:]
    
    private func loader(withID id: WindowID) -> WindowLoader {
        windowLoaders.first(where: {$0.windowID == id})!
    }
    
    private var savedLayout: WindowLayout? = nil
    private var lockedWindowOffsets: [WindowID: NSSize]?
    private var isApplyingLayout = false
    private var playerDragOffsets: [WindowID: NSSize]?
    var areWindowsLocked: Bool {lockedWindowOffsets != nil}
    
    var mainWindow: NSWindow {loader(withID: .main).window}
    
    private var windowGap: CGFloat {
        CGFloat(preferences.viewPreferences.windowGap)
    }

    init(persistentState: WindowLayoutsPersistentState?, viewPreferences: ViewPreferences) {
        
        let userDefinedLayouts: [WindowLayout] = persistentState?.userLayouts?.compactMap
        {WindowLayout(persistentState: $0)} ?? []
        
        let mainWindowLoader = WindowLoader(windowID: .main, windowControllerType: ModularPlayerWindowController.self)
        windowLoaders.append(mainWindowLoader)
        
        for windowID in WindowID.allCases {
            
            switch windowID {
                
            case .playQueue:
                
                windowLoaders.append(WindowLoader(windowID: .playQueue, windowControllerType: PlayQueueWindowController.self,
                                                  closeButton: { $0.btnClose }))

            case .lyrics:

                windowLoaders.append(WindowLoader(windowID: .lyrics, windowControllerType: LyricsWindowController.self,
                                                  closeButton: { $0.btnClose }))

            case .effects:
                
                windowLoaders.append(WindowLoader(windowID: .effects, windowControllerType: EffectsWindowController.self,
                                                  closeButton: { $0.btnClose }))
                
//            case .library:
//                
//                windowLoaders.append(WindowLoader(windowID: .library, windowControllerType: LibraryWindowController.self))
                
//            case .playlists:
//
//                windowLoaders.append(WindowLoader(windowID: .playlists, windowControllerType: PlaylistsWindowController.self))
                
            case .trackInfo:
                
                windowLoaders.append(WindowLoader(windowID: .trackInfo, windowControllerType: TrackInfoWindowController.self,
                                                  closeButton: { $0.btnClose }))
                
            case .chaptersList:
                
                windowLoaders.append(WindowLoader(windowID: .chaptersList, windowControllerType: ChaptersListWindowController.self,
                                                  closeButton: { $0.btnClose }))
                
            case .visualizer:
                
                windowLoaders.append(WindowLoader(windowID: .visualizer, windowControllerType: VisualizerWindowController.self))
                
            case .waveform:
                
                windowLoaders.append(WindowLoader(windowID: .waveform, windowControllerType: WaveformWindowController.self,
                                                  closeButton: { $0.btnClose }))
                
                
            default:
                
                continue
            }
        }
        
        super.init(systemDefinedObjects: [], userDefinedObjects: userDefinedLayouts)
        self.savedLayout = WindowLayout(autoSavedLayoutFrom: persistentState)
        self.lockedWindowOffsets = persistentState?.lockedWindowOffsets
    }
    
    var defaultScreen: NSScreen {
        .main ?? .screens[0]
    }
    
    var defaultLayout: WindowLayout {
        getSystemLayout(forPreset: .defaultLayout)
    }
    
    private var moduleLoaders: [WindowLoader] {
        windowLoaders.filter {$0.windowID != .main}
    }
    
    var windowMagnetismEnabled: Bool {
        preferences.viewPreferences.windowMagnetism
    }
    
    // MARK - Core functionality ----------------------------------------------------
    
    func restore() {

        loader(withID: .main).restore()
        observeWindowManagementEvents()
        lockedDragMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            guard let self else { return event }
            return self.handleLockedModuleDrag(event)
        }
        windowShadows.start { [weak self] in self?.windowLoaders.compactMap(\.window) ?? [] }
        let preset = appSetup.setupCompleted ? appSetup.windowLayoutPreset : .defaultLayout
        presentLayout(savedLayout ?? preset.layout(on: defaultScreen, withGap: windowGap))
        windowShadows.scheduleUpdate()
    }

    private func observeWindowManagementEvents() {
        let center = NotificationCenter.default
        acceptsWindowEvents = NSApp.isActive
        activationObservers.append(center.addObserver(forName: NSApplication.willResignActiveNotification,
                                                      object: NSApp, queue: .main) { [weak self] _ in
            self?.acceptsWindowEvents = false
        })
        let refreshEvents: [(Notification.Name, AnyObject)] = [
            (NSApplication.didBecomeActiveNotification, NSApp),
            (NSApplication.didChangeScreenParametersNotification, NSApp),
            (NSWindow.didDeminiaturizeNotification, mainWindow)
        ]
        for (name, sender) in refreshEvents {
            let token = center.addObserver(forName: name, object: sender, queue: .main) { [weak self] notification in
                guard let self else { return }
                if notification.name == NSApplication.didBecomeActiveNotification { self.acceptsWindowEvents = true }
                DispatchQueue.main.async { [weak self] in self?.refreshActiveWindows() }
            }
            activationObservers.append(token)
        }
    }

    private func refreshActiveWindows() {
        guard canHandleWindowEvents, let player = loader(withID: .main).window as? SnappingWindow,
              !player.isMiniaturized else { return }
        if player.isOnActiveSpace, !player.isTrackingWindowDrag { finishPlayerDrag(player) }
        windowShadows.scheduleUpdate()
        let updates = pendingPlaybackUpdates
        pendingPlaybackUpdates.removeAll()
        for (id, update) in updates { updatePlaybackWindow(id, update) }
    }

    // Playback continues while another application owns the stage. Only the latest
    // request per module should be applied when the user returns.
    func updatePlaybackWindow(_ id: WindowID, _ update: @escaping () -> Void) {
        if canHandleWindowEvents, !mainWindow.isMiniaturized {
            pendingPlaybackUpdates.removeValue(forKey: id)
            update()
        } else {
            pendingPlaybackUpdates[id] = update
        }
    }

    func destroy() {
        
        // Save the current layout for future re-use.
        savedLayout = currentWindowLayout
        acceptsWindowEvents = false
        if let lockedDragMonitor { NSEvent.removeMonitor(lockedDragMonitor) }
        lockedDragMonitor = nil
        activationObservers.forEach(NotificationCenter.default.removeObserver)
        activationObservers.removeAll()
        pendingPlaybackUpdates.removeAll()
        playerDragOffsets = nil
        windowShadows.stop()
        
        // Hide and release all windows.
        mainWindow.childWindows?.forEach {
            
            mainWindow.removeChildWindow($0)
            $0.close()
        }
        
        windowLoaders.forEach {$0.destroy()}
    }
    
    private func getWindow(forId id: WindowID) -> NSWindow {
        
        let loader = (windowLoaders.first(where: {$0.windowID == id}))!
        loader.restore()
        return loader.window
    }
    
    private func getSystemLayout(forPreset preset: WindowLayoutPresets) -> WindowLayout {
        
        if loader(withID: .main).isWindowLoaded {
            
            return preset.layout(on: self.mainWindow.screen ?? defaultScreen,
                                 withGap: windowGap)
        } else {
            
            return preset.layout(on: defaultScreen,
                                 withGap: windowGap)
        }
    }
    
    func applyLayout(named name: String) {
        
        if let systemLayout = WindowLayoutPresets.allCases.first(where: {$0.name == name}) {
            applyLayout(getSystemLayout(forPreset: systemLayout))
            
        } else if let userLayout = object(named: name) {
            applyLayout(userLayout)
        }
    }
    
    func applyLayout(_ layout: WindowLayout) {
        guard !areWindowsLocked else {return}
        presentLayout(layout)
    }

    private func presentLayout(_ layout: WindowLayout) {
        let frames = layout.framesForPresentation(on: NSScreen.screens, fallback: defaultScreen,
                                                  lockedOffsets: lockedWindowOffsets)
        guard let playerFrame = frames[.main] else { return }
        isApplyingLayout = true
        defer { isApplyingLayout = false }

        moduleLoaders.filter(\.isWindowVisible).forEach { hideWindow(withId: $0.windowID) }

        // Give every window its final frame before ordering any of them into a Space.
        mainWindow.setFrame(playerFrame, display: false)
        let modules = moduleLoaders.filter { frames[$0.windowID] != nil }
        for loader in modules {
            let module = getWindow(forId: loader.windowID)
            if areWindowsLocked { loader.setPositionLocked(true) }
            module.setFrame(frames[loader.windowID]!, display: false)
        }

        mainWindow.makeKeyAndOrderFront(self)
        if mainWindow.frame != playerFrame { mainWindow.setFrame(playerFrame, display: true) }
        for loader in modules {
            let module = loader.window!
            let frame = frames[loader.windowID]!
            updateModuleAttachment(module)
            loader.showWindow()
            if module.frame != frame { module.setFrame(frame, display: true) }
            // A detached module's display may have moved relative to the player's display.
            lockedWindowOffsets?[loader.windowID] = module.origin.distanceFrom(mainWindow.origin)
        }
        mainWindow.makeKeyAndOrderFront(self)
        appDelegate.playQueueMenuRootItem.enableIf(isShowingPlayQueue)
        windowShadows.scheduleUpdate()
    }

    var currentWindowLayout: WindowLayout {
        let player = mainWindow
        let screens = NSScreen.screens
        let displayFrames = screens.map(\.frame)
        func display(of window: NSWindow) -> NSScreen? {
            Self.displayIndex(for: window.frame, displayFrames: displayFrames).map { screens[$0] } ?? window.screen
        }
        let screen = display(of: player) ?? defaultScreen
        let playerHidden = player.isMiniaturized || !player.isVisible || NSApp.isHidden
        let windows = moduleLoaders.compactMap { loader -> LayoutWindow? in
            guard let child = loader.window,
                  child.isVisible || child.isMiniaturized || (playerHidden && child.parent === player) else { return nil }

            // During a cross-display drag, the child may still report the previous Space.
            let followsPlayer = NSScreen.screensHaveSeparateSpaces && child.parent === player
            let childScreen = followsPlayer ? screen : (display(of: child) ?? screen)
            let relative = playerDragOffsets?[loader.windowID] ?? child.origin.distanceFrom(player.origin)
            let origin = player.origin.translating(relative.width, relative.height)
            return LayoutWindow(id: loader.windowID, screen: childScreen,
                                screenOffset: origin.distanceFrom(childScreen.visibleFrame.origin),
                                offsetFromMainWindow: relative, size: child.size)
        }

        return WindowLayout(name: "_autoSaved_", type: .autoSaved,
                            mainWindow: LayoutWindow(id: .main, screen: screen,
                                                     screenOffset: player.origin.distanceFrom(screen.visibleFrame.origin),
                                                     offsetFromMainWindow: .zero, size: player.size),
                            auxiliaryWindows: windows)
    }

//    var isShowingEffects: Bool {
//        return effectsWindowLoaded && _effectsWindow.isVisible
//    }
//
//    // NOTE - Boolean short-circuiting is important here. Otherwise, the chapters list window will be unnecessarily loaded.
//    var isShowingChaptersList: Bool {
//        return chaptersListWindowLoader.isWindowLoaded && _chaptersListWindow.isVisible
//    }
//
//    // NOTE - Boolean short-circuiting is important here. Otherwise, the chapters list window will be unnecessarily loaded.
//    var isChaptersListWindowKey: Bool {
//        return isShowingChaptersList && _chaptersListWindow == NSApp.keyWindow
//    }
//
//    var isShowingVisualizer: Bool {
//        return visualizerWindowLoader.isWindowLoaded && _visualizerWindow.isVisible
//    }
    
    var mainWindowFrame: NSRect {
        mainWindow.frame
    }
    
    // MARK: View toggling code ----------------------------------------------------
    
    func toggleWindow(withId id: WindowID) {
        pendingPlaybackUpdates.removeValue(forKey: id)

        if isShowingWindow(withId: id) {
            hideWindow(withId: id)
        } else {
            presentModule(withId: id, usingController: true)
        }
    }
    
    func showWindow(withId id: WindowID) {
        presentModule(withId: id, usingController: false)
    }

    func revealTrackInfo() {
        let window = getWindow(forId: .trackInfo)
        if window.isMiniaturized { window.deminiaturize(self) }
        presentModule(withId: .trackInfo, usingController: true)
        if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(window.frame) }) {
            let frame = (mainWindow.screen ?? defaultScreen).visibleFrame
            window.setFrameOrigin(NSPoint(x: frame.midX - window.frame.width / 2,
                                          y: frame.midY - window.frame.height / 2))
            if areWindowsLocked { lockedWindowOffsets?[.trackInfo] = window.origin.distanceFrom(mainWindow.origin) }
        }
        // Keep a docked inspector in front even when it overlaps the player.
        if window.parent === mainWindow {
            mainWindow.removeChildWindow(window)
            mainWindow.addChildWindow(window, ordered: .above)
        }
        window.makeKeyAndOrderFront(self)
    }

    private func presentModule(withId id: WindowID, usingController: Bool) {
        let window = getWindow(forId: id)
        guard !window.isVisible else {return}

        let loader = loader(withID: id)
        if areWindowsLocked {
            if lockedWindowOffsets?[id] == nil {
                // Place a module that has not yet appeared in the locked layout.
                let screen = mainWindow.screen ?? defaultScreen
                let visibleFrame = screen.visibleFrame
                window.setFrameOrigin(NSPoint(x: visibleFrame.midX - window.width / 2,
                                              y: visibleFrame.midY - window.height / 2))
                lockedWindowOffsets?[id] = window.origin.distanceFrom(mainWindow.origin)
            }
            restoreLockedPosition(of: window)
            loader.setPositionLocked(true)
        }

        updateModuleAttachment(window)

        if usingController {
            loader.showWindow()
            window.orderFront(self)
        } else {
            window.show()
        }
        windowShadows.scheduleUpdate()
    }
    
    func hideWindow(withId id: WindowID) {
        
        if isShowingWindow(withId: id) {
            let window = loader(withID: id).window!
            playerDragOffsets?.removeValue(forKey: id)
            if window.parent === mainWindow {
                mainWindow.removeChildWindow(window)
            }
            window.hide()
            windowShadows.scheduleUpdate()
        }
    }
    
    func isShowingWindow(withId id: WindowID) -> Bool {
        loader(withID: id).isWindowVisible
    }
    
    func isWindowLoaded(withId id: WindowID) -> Bool {
        loader(withID: id).isWindowLoaded
    }
    
    var isShowingPlayQueue: Bool {
        isShowingWindow(withId: .playQueue)
    }
    
    var isShowingEffects: Bool {
        isShowingWindow(withId: .effects)
    }
    
//    var isShowingLibrary: Bool {
//        isShowingWindow(withId: .library)
//    }
    
    // MARK: Miscellaneous functions ------------------------------------

    private func handleLockedModuleDrag(_ event: NSEvent) -> NSEvent? {
        guard appModeManager.currentMode == .modular, canHandleWindowEvents, areWindowsLocked,
              !NSApp.isShowingModalComponent, let window = event.window as? SnappingWindow,
              window !== mainWindow, moduleLoaders.contains(where: { $0.window === window && $0.isWindowVisible }),
              let content = window.contentView else { return event }
        let point = content.convert(event.locationInWindow, from: nil)
        let fromTop = content.isFlipped ? point.y - content.bounds.minY : content.bounds.maxY - point.y
        guard content.bounds.contains(point), (4..<32).contains(fromTop) else { return event }
        let hitPoint = content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
        var hit = content.hitTest(hitPoint)
        while let view = hit {
            if let field = view as? NSTextField {
                if field.isEditable || field.isSelectable { return event }
            } else if view is NSControl || view is NSTableView { return event }
            hit = view.superview
        }
        let windows = [mainWindow] + moduleLoaders.filter(\.isWindowVisible).map { $0.window! }
        let frames = windows.map(\.frame)
        let start = NSEvent.mouseLocation
        isApplyingLayout = true
        windowShadows.holdsPlayerGroup = true
        for module in windows.dropFirst() where module.parent === mainWindow { mainWindow.removeChildWindow(module) }
        defer {
            isApplyingLayout = false
            reconcileModuleAttachments()
            windowShadows.holdsPlayerGroup = false
            windowShadows.scheduleUpdate()
        }
        while let next = NSApp.nextEvent(matching: [.leftMouseDragged, .leftMouseUp, .keyDown],
                                        until: .distantFuture, inMode: .eventTracking, dequeue: true) {
            if next.type == .keyDown {
                if next.keyCode == 53 {
                    for (member, frame) in zip(windows, frames) { member.setFrameOrigin(frame.origin) }
                    break
                }
                continue
            }
            let mouse = NSEvent.mouseLocation
            let delta = NSSize(width: mouse.x - start.x, height: mouse.y - start.y)
            for (member, frame) in zip(windows, frames) {
                member.setFrameOrigin(frame.origin.translating(delta.width, delta.height))
            }
            if next.type == .leftMouseUp { break }
        }
        return nil
    }

    func toggleWindowLock() {
        let loadedModules = moduleLoaders.filter(\.isWindowLoaded)

        if areWindowsLocked {
            lockedWindowOffsets = nil
            for loader in loadedModules {
                loader.setPositionLocked(false)
                if loader.isWindowVisible { updateModuleAttachment(loader.window) }
            }
        } else {
            let visibleModules = loadedModules.filter(\.isWindowVisible)
            lockedWindowOffsets = Dictionary(uniqueKeysWithValues: visibleModules.map {
                ($0.windowID, $0.window.origin.distanceFrom(mainWindow.origin))
            })
            for loader in visibleModules {
                loader.setPositionLocked(true)
                updateModuleAttachment(loader.window)
            }
        }
    }

    func restoreLockedPosition(of window: NSWindow) {
        guard let id = moduleLoaders.first(where: { $0.window === window })?.windowID,
              let offset = lockedWindowOffsets?[id] else {return}

        let origin = mainWindow.origin.translating(offset.width, offset.height)
        if window.origin != origin {
            window.setFrameOrigin(origin)
        }
    }

    func windowDragStarted(_ window: SnappingWindow) {
        guard canHandleWindowEvents, NSScreen.screensHaveSeparateSpaces, NSScreen.screens.count > 1,
              let player = loader(withID: .main).window else { return }

        if window === player {
            guard playerDragOffsets == nil else { return }
            let attached = moduleLoaders.filter { $0.isWindowVisible && $0.window.parent === player }
            guard !attached.isEmpty else { return }
            playerDragOffsets = Dictionary(uniqueKeysWithValues: attached.map {
                ($0.windowID, $0.window.origin.distanceFrom(player.origin))
            })
            windowShadows.holdsPlayerGroup = true
        } else if let module = moduleLoaders.first(where: { $0.window === window }) {
            playerDragOffsets?.removeValue(forKey: module.windowID)
            // Release an individually dragged module before it moves into another display's Space.
            if window.parent === player { player.removeChildWindow(window) }
        }
    }

    func windowDragEnded(_ window: SnappingWindow) {
        guard window === loader(withID: .main).window else {
            moduleGeometryChanged(window)
            return
        }

        // Let AppKit finish positioning the main window and its children after the drag.
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, let window, !window.isTrackingWindowDrag else { return }
            self.finishPlayerDrag(window)
        }
    }

    private func finishPlayerDrag(_ player: SnappingWindow) {
        guard canHandleWindowEvents, player === loader(withID: .main).window else { return }
        let offsets = playerDragOffsets ?? [:]
        for module in moduleLoaders {
            guard let offset = offsets[module.windowID], let window = module.window else { continue }
            let origin = player.origin.translating(offset.width, offset.height)
            if window.origin != origin { window.setFrameOrigin(origin) }
        }

        playerDragOffsets = nil
        reconcileModuleAttachments()
        windowShadows.holdsPlayerGroup = false
    }

    func moduleGeometryChanged(_ window: NSWindow) {
        guard canHandleWindowEvents, !isApplyingLayout, window.isVisible, window.isOnActiveSpace,
              moduleLoaders.contains(where: { $0.window === window }) else { return }
        updateModuleAttachment(window)
    }

    func playerWindowMoved(_ window: NSWindow) {
        guard canHandleWindowEvents, !isApplyingLayout, loader(withID: .main).window === window,
              window.inLiveResize || (window as? SnappingWindow)?.isTrackingWindowDrag == true,
              NSScreen.screensHaveSeparateSpaces, areWindowsLocked else { return }
        for loader in moduleLoaders where loader.isWindowVisible && loader.window.parent !== mainWindow {
            if playerDragOffsets?[loader.windowID] == nil { restoreLockedPosition(of: loader.window) }
        }
    }

    func reconcileModuleAttachments() {
        guard canHandleWindowEvents, !isApplyingLayout else { return }
        for loader in moduleLoaders where loader.isWindowVisible && loader.window.isOnActiveSpace {
            updateModuleAttachment(loader.window)
        }
    }

    private func updateModuleAttachment(_ window: NSWindow) {
        // The player and its children can cross the display boundary on different events.
        guard playerDragOffsets == nil else { return }
        let sameDisplay = !NSScreen.screensHaveSeparateSpaces
            || Self.shareDisplay(window.frame, mainWindow.frame, displayFrames: NSScreen.screens.map(\.frame))
        let isDraggingBetweenSpaces = NSScreen.screensHaveSeparateSpaces && NSScreen.screens.count > 1
            && (window as? SnappingWindow)?.isTrackingWindowDrag == true
        let shouldAttach = (windowMagnetismEnabled || areWindowsLocked) && sameDisplay && !isDraggingBetweenSpaces

        if #available(macOS 13.0, *) {
            // An independent module is a normal Stage Manager window in its own Space.
            let role: NSWindow.CollectionBehavior = shouldAttach ? .auxiliary : .primary
            if !window.collectionBehavior.contains(role) {
                window.collectionBehavior = window.collectionBehavior.subtracting([.primary, .auxiliary]).union(role)
            }
        }
        if shouldAttach {
            if window.parent !== mainWindow { mainWindow.addChildWindow(window, ordered: .below) }
        } else if window.parent === mainWindow {
            mainWindow.removeChildWindow(window)
        }
    }

    static func shareDisplay(_ firstFrame: NSRect, _ secondFrame: NSRect, displayFrames: [NSRect]) -> Bool {
        guard let display = displayIndex(for: firstFrame, displayFrames: displayFrames) else { return false }
        return display == displayIndex(for: secondFrame, displayFrames: displayFrames)
    }

    private static func displayIndex(for frame: NSRect, displayFrames: [NSRect]) -> Int? {
        var bestIndex: Int?
        var bestArea: CGFloat = 0
        for (index, display) in displayFrames.enumerated() {
            let intersection = frame.intersection(display)
            guard !intersection.isEmpty else { continue }
            let area = intersection.width * intersection.height
            if area > bestArea {
                bestArea = area
                bestIndex = index
            }
        }
        return bestIndex
    }

    var persistentState: WindowLayoutsPersistentState {
        
        let userLayoutsState = userDefinedObjects.map {WindowLayoutPersistentState(layout: $0)}
        
        let systemLayout = appModeManager.currentMode == .modular ? currentWindowLayout : (savedLayout ?? defaultLayout)
        let systemLayoutState = WindowLayoutPersistentState(layout: systemLayout)
        
        return WindowLayoutsPersistentState(systemLayout: systemLayoutState, userLayouts: userLayoutsState,
                                            lockedWindowOffsets: lockedWindowOffsets)
    }
}

extension NSRect: @retroactive Hashable {
    
    public func hash(into hasher: inout Hasher) {
        
        hasher.combine(minX)
        hasher.combine(minY)
        
        hasher.combine(width)
        hasher.combine(height)
    }
}
