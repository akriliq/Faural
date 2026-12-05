//
//  WindowLoader.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//
import Cocoa

class WindowLoader: DestroyableAndRestorable {
    
    let windowID: WindowID
    
    private let controllerFactory: () -> NSWindowController
    private let closeButton: (NSWindowController) -> NSButton?
    
    private var controller: NSWindowController!
    private var canResizeWhenUnlocked = false
    var window: NSWindow!
    
    var isWindowLoaded: Bool = false
    
    var isWindowVisible: Bool {
        isWindowLoaded && window.isVisible
    }
    
    init<T: NSWindowController>(windowID: WindowID, windowControllerType: T.Type,
                                closeButton: @escaping (T) -> NSButton? = {_ in nil}) {
        
        self.windowID = windowID
        self.controllerFactory = {
            T.init()
        }
        self.closeButton = {($0 as? T).flatMap(closeButton)}
    }

    func setPositionLocked(_ isLocked: Bool) {
        window.isMovable = !isLocked
        if canResizeWhenUnlocked {
            if isLocked {
                window.styleMask.remove(.resizable)
            } else {
                window.styleMask.insert(.resizable)
            }
        }

        if let visualizer = controller as? VisualizerWindowController {
            visualizer.containerBox.updateCloseButtonVisibility()
        } else {
            closeButton(controller)?.isHidden = isLocked
        }
    }
    
    func showWindow() {
        controller.showWindow(self)
    }
    
    func close() {
        controller.close()
    }
    
    func destroy() {
        
        guard isWindowLoaded else {return}
        
        controller.destroy()
        controller = nil
        window = nil
        isWindowLoaded = false
    }
    
    func restore() {
        
        guard !isWindowLoaded else {return}
        
        controller = controllerFactory()
        let isModular = appModeManager.currentMode == .modular
        if isModular { controller.shouldCascadeWindows = false }
        window = controller.window
        if isModular, windowID == .main, #available(macOS 13.0, *) {
            window.collectionBehavior.insert(.primary)
        }
        canResizeWhenUnlocked = window.styleMask.contains(.resizable)
        isWindowLoaded = true
    }

}

// Used for Playlist search / sort dialogs ... see if this class can be eliminated.
class LazyWindowLoader<T>: Destroyable where T: NSWindowController {
    
    lazy var controller: T = {
        
        isWindowLoaded = true
        
        let theController = T.init()
        controllerInitFunction(theController)
        
        return theController
    }()
    
    var controllerInitFunction: (T) -> Void = {_ in}
    
    lazy var window: NSWindow = controller.window!
    
    var isWindowLoaded: Bool = false
    
    func showWindow() {
        controller.showWindow(self)
    }
    
    func close() {
        
        if isWindowLoaded {
            controller.close()
        }
    }
    
    func destroy() {
        
        if isWindowLoaded {
            
            controller.close()
            controller.destroy()
        }
    }
}
