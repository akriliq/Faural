//
//  SnappingWindowDelegate.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//  
import Cocoa

class SnappingWindowDelegate: NSObject, NSWindowDelegate {
    
    private unowned var window: SnappingWindow!
    private lazy var viewPreferences: ViewPreferences = preferences.viewPreferences
    
    init(window: SnappingWindow) {
        
        self.window = window
        super.init()
        
        self.window.delegate = self
    }
    
    func windowWillMove(_ notification: Notification) {
        if window.isMovable, window.userMovingWindow { window.beginTrackingWindowDrag() }
    }

    func windowDidMove(_ notification: Notification) {
        
        // Only respond if movement was user-initiated (flag on window).
        guard window.isMovable, window.userMovingWindow else {return}

        window.beginTrackingWindowDrag()
        window.snapped = false
        window.snapLocation = nil

        // Main window cannot be snapped to other windows because all other windows move with the main window.
        if !window.isTheMainWindow, checkForSnapToWindows() {
            return
        }
        
        // If window doesn't need to be snapped to another window, check if it needs to be snapped to the visible frame
        checkForSnapToScreen()
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        guard appModeManager.currentMode == .modular, windowLayoutsManager.canHandleWindowEvents else { return }
        if !window.isMovable {
            windowLayoutsManager.restoreLockedPosition(of: window)
        } else {
            windowLayoutsManager.moduleGeometryChanged(window)
        }
    }
    
    private func checkForSnapToWindows() -> Bool {
        
        guard viewPreferences.snapToWindows else {return false}

        // This window can be snapped to all visible windows except itself.
        let snapCandidates = NSApp.windows.compactMap {$0 as? SnappingWindow}.filter {$0.isVisible && $0.identifier != self.window.identifier}

        // Check if window can be snapped to another app window
        return snapCandidates.contains(where: {window.checkForSnap(to: $0)})
    }
    
    private func checkForSnapToScreen() {
        
        if viewPreferences.snapToScreen {
            window.checkForSnapToVisibleFrame()
        }
    }
}
