//
//  PlayQueueWindowController+GestureHandling.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//

import AppKit

extension PlayQueueWindowController {
    
    private var gesturesPreferences: GesturesControlsPreferences {preferences.controlsPreferences.gestures}
    
    // Registers handlers for keyboard events and trackpad/mouse gestures (NSEvent).
    func setUpEventHandling() {
        
        eventMonitor.registerHandler(forEventType: .swipe, self.handleSwipe(_:))
        eventMonitor.registerHandler(forEventType: .leftMouseDown, self.handleQueueClick(_:))
        eventMonitor.startMonitoring()
    }
    
    private func handleQueueClick(_ event: NSEvent) -> NSEvent? {
        guard windowLayoutsManager.canHandleWindowEvents, !NSApp.isShowingModalComponent,
              let window = event.window as? SnappingWindow, window === self.window,
              let contentView = window.contentView else {return event}

        let point = contentView.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
        var hitView = contentView.hitTest(point)
        if window.isMovable, !playQueueUIState.isShowingSearch, isQueueDragArea(at: event.locationInWindow),
           let hitView, !(hitView is NSControl && !(hitView is BottomTextLabel)) {
            window.makeKeyAndOrderFront(self)
            window.performSnappingDrag(with: event)
            return nil
        }

        guard !window.isKeyWindow else {return event}
        while let view = hitView {
            if let table = view as? NSTableView,
               table is AuralTableView || table is PlaylistSidebarTable,
               table.row(at: table.convert(event.locationInWindow, from: nil)) >= 0 {
                // Dispatch the original click with the queue already focused so AppKit selects the row.
                window.makeKeyAndOrderFront(self)
                window.makeFirstResponder(table)
                break
            }
            hitView = view.superview
        }

        return event
    }

    // Handles a single swipe event.
    private func handleSwipe(_ event: NSEvent) -> NSEvent? {
        
        // If a modal dialog is open, don't do anything
        // Also, ignore any swipe events that weren't performed over the playlist window
        // (they trigger other functions if performed over the main window)
        
        if !playQueueUIState.isShowingSearch,
           !NSApp.isShowingModalComponent,
           let eventWindow = event.window, eventWindow == theWindow,
           let swipeDirection = event.gestureDirection {
            
            swipeDirection.isHorizontal ? GestureHandler.handlePageUpDown(swipeDirection) : GestureHandler.handleScrollTopBottom(swipeDirection)
        }
        
        return event
    }
}
