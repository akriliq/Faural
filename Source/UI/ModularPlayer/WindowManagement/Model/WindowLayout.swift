//
//  WindowLayout.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//
import Cocoa

enum WindowLayoutType: String, Codable {
    
    // Computed preset
    case computed
    
    // Auto-saved on app exit
    case autoSaved
    
    // User-defined, custom
    case custom
}

class WindowLayout {
    
    var name: String
    var type: WindowLayoutType
    
    var mainWindow: LayoutWindow
    var auxiliaryWindows: [LayoutWindow]
    
    var mainWindowFrame: NSRect? {
        mainWindow.frame
    }
    
    // Keep the saved arrangement on each display in that display's own coordinate system.
    func framesForPresentation(on screens: [NSScreen], fallback: NSScreen,
                               lockedOffsets: [WindowID: NSSize]?) -> [WindowID: NSRect] {
        var result: [WindowID: NSRect] = [:]
        let groups = Dictionary(grouping: [mainWindow] + auxiliaryWindows, by: \.savedScreen)
        for (savedScreen, windows) in groups {
            var localFrames: [WindowID: NSRect] = [:]
            for window in windows {
                var offset = window.screenOffset
                if savedScreen == mainWindow.savedScreen, window.id != .main,
                   let relative = lockedOffsets?[window.id] ?? window.offsetFromMainWindow {
                    offset = NSSize(width: mainWindow.screenOffset.width + relative.width,
                                    height: mainWindow.screenOffset.height + relative.height)
                }
                localFrames[window.id] = NSRect(origin: NSPoint(x: offset.width, y: offset.height), size: window.size)
            }
            let bounds = localFrames.values.reduce(NSRect.null) { $0.union($1) }
            let savedDisplay = savedScreen.connectedScreen(in: screens)
            let destination = savedDisplay ?? ([fallback] + screens).first {
                $0.visibleFrame.width >= bounds.width && $0.visibleFrame.height >= bounds.height
            } ?? fallback
            let visible = destination.visibleFrame
            let anchor = localFrames[.main] ?? localFrames[windows[0].id]!

            // If a smaller display cannot fit the whole group, keep its anchor reachable.
            func translation(minimum: CGFloat, length: CGFloat, anchorMin: CGFloat, anchorLength: CGFloat,
                             screenMin: CGFloat, available: CGFloat) -> CGFloat {
                let ideal = savedDisplay == nil ? screenMin + (available - length) / 2 - minimum : screenMin
                let start = length <= available ? minimum : anchorMin
                let extent = length <= available ? length : min(anchorLength, available)
                return max(screenMin - start, min(ideal, screenMin + available - extent - start))
            }
            let dx = translation(minimum: bounds.minX, length: bounds.width, anchorMin: anchor.minX,
                                 anchorLength: anchor.width, screenMin: visible.minX, available: visible.width)
            let dy = translation(minimum: bounds.minY, length: bounds.height, anchorMin: anchor.minY,
                                 anchorLength: anchor.height, screenMin: visible.minY, available: visible.height)
            for (id, frame) in localFrames {
                result[id] = frame.offsetBy(dx: dx, dy: dy)
            }
        }
        return result
    }

    var effectsWindowFrame: NSRect? {
        
        if let effectsWindow = auxiliaryWindows.first(where: {$0.id == .effects}) {
           return effectsWindow.frame
        }
        
        return nil
    }
    
    var playQueueWindowFrame: NSRect? {
        
        if let playQueueWindow = auxiliaryWindows.first(where: {$0.id == .playQueue}) {
            return playQueueWindow.frame
        }
        
        return nil
    }
    
    init(name: String, type: WindowLayoutType, mainWindow: LayoutWindow, auxiliaryWindows: [LayoutWindow]) {
        
        self.name = name
        self.type = type
        self.mainWindow = mainWindow
        self.auxiliaryWindows = auxiliaryWindows
    }
    
    // Custom layouts
    init?(persistentState: WindowLayoutPersistentState) {
        
        guard let name = persistentState.name,
        let mainWindowState = persistentState.mainWindow,
        let mainWindow = LayoutWindow(persistentState: mainWindowState),
        mainWindow.id == .main else {return nil}
        
        self.name = name
        self.type = persistentState.type ?? .custom
        
        self.mainWindow = mainWindow
        self.auxiliaryWindows = persistentState.auxiliaryWindows?.compactMap {LayoutWindow(persistentState: $0)} ?? []
    }
    
    // Auto-saved layout
    init?(autoSavedLayoutFrom persistentState: WindowLayoutsPersistentState?) {

        guard let systemLayout = persistentState?.systemLayout,
              let mainWindowState = systemLayout.mainWindow,
              let mainWindow = LayoutWindow(persistentState: mainWindowState),
              mainWindow.id == .main else {return nil}

        self.name = "_autoSaved_"
        self.type = .autoSaved

        self.mainWindow = mainWindow
        self.auxiliaryWindows = systemLayout.auxiliaryWindows?.compactMap {LayoutWindow(persistentState: $0)} ?? []
    }
}

extension WindowLayout: UserManagedObject {
    
    var key: String {
        
        get {name}
        set {name = newValue}
    }
    
    var userDefined: Bool {type == .custom}
}

struct LayoutWindow {
    let id: WindowID
    let savedScreen: ScreenPersistentState
    let screenOffset: NSSize
    let offsetFromMainWindow: NSSize?
    let size: NSSize

    var frame: NSRect? {
        guard let origin = (savedScreen.connectedScreen(in: NSScreen.screens)?.visibleFrame ?? savedScreen.frame)?.origin
        else { return nil }
        return NSRect(origin: origin.translating(screenOffset.width, screenOffset.height), size: size)
    }

    init(id: WindowID, screen: NSScreen, screenOffset: NSSize, offsetFromMainWindow: NSSize, size: NSSize) {
        self.id = id
        self.savedScreen = ScreenPersistentState(screen: screen)
        self.screenOffset = screenOffset
        self.offsetFromMainWindow = offsetFromMainWindow
        self.size = size
    }

    init?(persistentState: LayoutWindowPersistentState) {
        
        guard let id = persistentState.id,
              let screen = persistentState.screen,
              let screenOffset = persistentState.screenOffset,
              let size = persistentState.size else {return nil}
        
        self.id = id
        self.savedScreen = screen
        self.screenOffset = screenOffset
        self.offsetFromMainWindow = persistentState.offsetFromMainWindow
        self.size = size
    }
}
