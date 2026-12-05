//
//  WindowLayoutPersistentState.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//
import AppKit
import ColorSync

///
/// Encapsulates all persistent state for application window layouts.
///
/// - SeeAlso: `WindowLayoutsManager`
///
struct WindowLayoutsPersistentState: Codable {
    
    let systemLayout: WindowLayoutPersistentState?
    let userLayouts: [WindowLayoutPersistentState]?
    // Present only while locked. Includes modules hidden through the View menu.
    let lockedWindowOffsets: [WindowID: NSSize]?
}

///
/// Persistent state for a single window layout.
///
/// - SeeAlso: `WindowLayout`
///
struct WindowLayoutPersistentState: Codable {
    
    let name: String?
    let type: WindowLayoutType?
    
    let mainWindow: LayoutWindowPersistentState?
    let auxiliaryWindows: [LayoutWindowPersistentState]?
    
    init(layout: WindowLayout) {
        
        self.name = layout.name
        self.type = layout.type
        
        self.mainWindow = LayoutWindowPersistentState(window: layout.mainWindow)
        self.auxiliaryWindows = layout.auxiliaryWindows.map {LayoutWindowPersistentState(window: $0)}
    }
}

struct LayoutWindowPersistentState: Codable {
    
    let id: WindowID?
    let screen: ScreenPersistentState?
    
    let screenOffset: NSSize?
    let offsetFromMainWindow: NSSize?
    let size: NSSize?

    init(window: LayoutWindow) {
        
        self.id = window.id
        self.screen = window.savedScreen
        
        self.offsetFromMainWindow = window.offsetFromMainWindow
        
        self.size = window.size
        
        self.screenOffset = window.screenOffset
    }
}

struct ScreenPersistentState: Codable, Hashable {
    let uuid: String?
    let name: String?
    let frame: NSRect?

    init(screen: NSScreen) {
        name = screen.localizedName
        frame = screen.frame
        uuid = Self.uuid(of: screen)
    }

    private static func uuid(of screen: NSScreen) -> String? {
        guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(id.uint32Value)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }

    func connectedScreen(in screens: [NSScreen]) -> NSScreen? {
        if let uuid {
            let matching = screens.filter { Self.uuid(of: $0) == uuid }
            return matching.first { $0.frame == frame } ?? matching.first
        }
        // Older layouts identified displays by name. Identical monitors can share a name.
        let named = screens.filter { $0.localizedName == name }
        return named.first { $0.frame == frame } ?? (named.count == 1 ? named.first : nil)
    }
}
