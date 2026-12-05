//
//  VisualizerWindowController.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//
import Cocoa

class VisualizerWindowController: NSWindowController {
    
    override var windowNibName: NSNib.Name? {"Visualizer"}
    
    @IBOutlet weak var containerBox: VisualizerContainer!
    @IBOutlet weak var tabView: NSTabView!
    
    @IBOutlet weak var spectrogram: Spectrogram!
    @IBOutlet weak var supernova: Supernova!
    @IBOutlet weak var discoBall: DiscoBall!
    
    @IBOutlet weak var typeMenuButton: NSPopUpButton!
    @IBOutlet weak var typeMenu: NSMenu!
    @IBOutlet weak var spectrogramMenuItem: NSMenuItem!
    @IBOutlet weak var supernovaMenuItem: NSMenuItem!
    @IBOutlet weak var discoBallMenuItem: NSMenuItem!

    @IBOutlet weak var optionsBox: NSBox!
    
    @IBOutlet weak var startColorPicker: NSColorWell!
    @IBOutlet weak var endColorPicker: NSColorWell!
    
    var currentView: VisualizerViewProtocol!
    var allViews: [VisualizerViewProtocol] = []
    
    private var isDestroyed = false
    private let fft = FFT()
    private lazy var visualizer = Visualizer(fft: fft) { [weak self] formatChanged in
        guard let self, let view = self.currentView else {return}
        if formatChanged {
            view.setUp(with: self.fft)
        }
        view.update(with: self.fft)
    }
    
    private(set) lazy var messenger = Messenger(for: self)
    
    override func windowDidLoad() {
        
        super.windowDidLoad()
        
        theWindow.isMovableByWindowBackground = true
        NotificationCenter.default.addObserver(self, selector: #selector(windowVisibilityChanged(_:)),
                                               name: NSWindow.didChangeOcclusionStateNotification, object: theWindow)
        NotificationCenter.default.addObserver(self, selector: #selector(windowWillClose(_:)),
                                               name: NSWindow.willCloseNotification, object: theWindow)
        messenger.subscribeAsync(to: .AudioGraph.outputDeviceChanged, handler: audioOutputDeviceChanged)
        messenger.subscribeAsync(to: .Player.playbackStateChanged, handler: playbackStateChanged)
    }
    
    override func awakeFromNib() {
        
        window?.aspectRatio = NSSize(width: 3.0, height: 2.0)
        
        [spectrogram, supernova, discoBall].forEach {$0?.anchorToSuperview()}
        
        spectrogramMenuItem.representedObject = VisualizationType.spectrogram
        supernovaMenuItem.representedObject = VisualizationType.supernova
        discoBallMenuItem.representedObject = VisualizationType.discoBall
        
        allViews = [spectrogram, supernova, discoBall]
    }
    
    override func destroy() {
        guard !isDestroyed else { return }
        isDestroyed = true

        super.destroy()
        
        close()
        visualizer.stopAnalysis()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: window)
        NotificationCenter.default.removeObserver(self, name: NSWindow.willCloseNotification, object: window)
        messenger.unsubscribeFromAll()
    }
    
    override func showWindow(_ sender: Any?) {
        
        super.showWindow(sender)
        
        containerBox.startTracking()
        
        initUI(type: visualizerUIState.type, lowAmplitudeColor: visualizerUIState.options.lowAmplitudeColor,
               highAmplitudeColor: visualizerUIState.options.highAmplitudeColor)
        
        window?.orderFront(self)
        playbackStateChanged()
    }
    
    private func initUI(type: VisualizationType, lowAmplitudeColor: NSColor, highAmplitudeColor: NSColor) {
        
        startColorPicker.color = lowAmplitudeColor
        endColorPicker.color = highAmplitudeColor
        
        if let vizTypeItem = typeMenu.items.first(where: {type == ($0.representedObject as? VisualizationType)}) {
            typeMenuButton.select(vizTypeItem)
        }
        
        changeType(type)
        updateViewColors()
    }
    
    @IBAction func changeTypeAction(_ sender: NSPopUpButton) {
        
        if let vizType = sender.selectedItem?.representedObject as? VisualizationType {
            changeType(vizType)
        }
    }
    
    private func changeType(_ type: VisualizationType) {
        
        currentView?.dismissView()
        currentView = nil
        
        visualizerUIState.type = type
        
        switch type {

        case .spectrogram:      spectrogram.presentView(with: fft)
                                currentView = spectrogram
                                tabView.selectTabViewItem(at: 0)

        case .supernova:        supernova.presentView(with: fft)
                                currentView = supernova
                                tabView.selectTabViewItem(at: 1)

        case .discoBall:        discoBall.presentView(with: fft)
                                currentView = discoBall
                                tabView.selectTabViewItem(at: 2)
        }
    }
    
    @IBAction func setColorsAction(_ sender: NSColorWell) {
        
        updateViewColors()
        
        visualizerUIState.options.setColors(lowAmplitudeColor: startColorPicker.color,
                                  highAmplitudeColor: endColorPicker.color)
    }
    
    private func updateViewColors() {
        
        currentView.setColors(startColor: startColorPicker.color, endColor: endColorPicker.color)
        
        DispatchQueue.main.async {
            
            // Do this for all views not equal to the current view.
            self.allViews.filter {$0.type != self.currentView?.type}.forEach {
                
                $0.setColors(startColor: self.startColorPicker.color,
                             endColor: self.endColorPicker.color)
            }
        }
    }
    
    private func audioOutputDeviceChanged() {
        visualizer.stopAnalysis()
        playbackStateChanged()
    }

    private func playbackStateChanged() {
        guard currentView != nil, window?.occlusionState.contains(.visible) == true else {
            visualizer.stopAnalysis()
            return
        }

        if player.state == .playing {
            visualizer.startAnalysis()
        } else {
            visualizer.stopAnalysis()
            if player.state == .stopped {
                allViews.forEach {$0.reset()}
            }
        }
    }

    @objc private func windowVisibilityChanged(_ notification: Notification) {
        playbackStateChanged()
    }

    @IBAction func closeWindowAction(_ sender: Any) {
        close()
    }

    @objc private func windowWillClose(_ notification: Notification) {
        currentView = nil
        visualizer.stopAnalysis()
        containerBox.stopTracking()
        optionsBox.hide()
        allViews.forEach {$0.dismissView()}
    }
}
