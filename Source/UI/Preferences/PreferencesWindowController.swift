//
//  PreferencesWindowController.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//
import Cocoa

/*
    Window controller for the preferences dialog
 */
class PreferencesWindowController: NSWindowController, ModalDialogDelegate, NSToolbarDelegate, NSWindowDelegate {
    
    override var windowNibName: NSNib.Name? {"Preferences"}
    
    @IBOutlet weak var tabView: NSTabView!
    @IBOutlet weak var toolbar: NSToolbar!
    
    // Sub views
    
    private let playQueuePrefsView: PreferencesViewProtocol = PlayQueuePreferencesViewController()
    private let playbackPrefsView: PreferencesViewProtocol = PlaybackPreferencesViewController()
    private let soundPrefsView: PreferencesViewProtocol = SoundPreferencesViewController()
    private let viewPrefsView: PreferencesViewProtocol = ViewPreferencesViewController()
    private let historyPrefsView: PreferencesViewProtocol = HistoryPreferencesViewController()
    private let controlsPrefsView: PreferencesViewProtocol = ControlsPreferencesViewController()
    private let metadataPrefsView: PreferencesViewProtocol = MetadataPreferencesViewController()
    
    private let debugPrefsView = DebugPreferencesViewController()
    private static let debugToolbarID = NSToolbarItem.Identifier("Debug")
    private var debugShortcutMonitor: Any?
    private var isDebugRevealed = false
    private var subViews: [PreferencesViewProtocol] = []
    
    private var modalDialogResponse: ModalDialogResponse = .ok
    
    private static let key_lastDisplayedTab: String = "preferencesWindow.lastDisplayedTab"
    
    override func windowDidLoad() {
        
        super.windowDidLoad()
        
        subViews = [playQueuePrefsView, playbackPrefsView, soundPrefsView, viewPrefsView, historyPrefsView, controlsPrefsView, metadataPrefsView, debugPrefsView]
        
        let debugTab = NSTabViewItem(identifier: "Debug")
        debugTab.label = "Debug"
        debugTab.view = NSView(frame: tabView.bounds)
        tabView.addTabViewItem(debugTab)
        toolbar.delegate = self
        window?.delegate = self
        for (index, viewController) in subViews.enumerated() {
            tabView.tabViewItem(at: index).view?.addSubview(viewController.preferencesView)
        }
    }
    
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbar.items.map(\.itemIdentifier) + [Self.debugToolbarID]
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarAllowedItemIdentifiers(toolbar)
    }

    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarAllowedItemIdentifiers(toolbar).filter { $0 != .flexibleSpace }
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard id == Self.debugToolbarID else { return nil }
        let item = NSToolbarItem(itemIdentifier: id)
        item.label = "Debug"
        item.paletteLabel = "Debug"
        item.image = NSImage(systemSymbolName: "ladybug", accessibilityDescription: "Debug")
        item.tag = 7
        item.target = self
        item.action = #selector(switchToTabAction(_:))
        return item
    }

    func windowWillClose(_ notification: Notification) {
        debugPrefsView.cancelPreview()
        if let debugShortcutMonitor { NSEvent.removeMonitor(debugShortcutMonitor) }
        debugShortcutMonitor = nil
        if let index = toolbar.items.firstIndex(where: { $0.itemIdentifier == Self.debugToolbarID }) {
            toolbar.removeItem(at: index)
        }
        isDebugRevealed = false
    }

    private func startDebugShortcutMonitor() {
        guard debugShortcutMonitor == nil else { return }
        debugShortcutMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.window, self.window?.isKeyWindow == true,
                  event.modifierFlags.intersection([.option, .command, .control, .shift]) == .option,
                  event.keyCode == 2 else { return event }
            if !self.isDebugRevealed {
                self.toolbar.insertItem(withItemIdentifier: Self.debugToolbarID, at: self.toolbar.items.count - 1)
                self.isDebugRevealed = true
            }
            self.tabView.selectTabViewItem(at: self.subViews.count - 1)
            self.toolbar.selectedItemIdentifier = Self.debugToolbarID
            return nil
        }
    }

    override func showWindow(_ sender: Any?) {
        
        let tabIndex = (userDefaults[Self.key_lastDisplayedTab] as? Int ?? 0).clampedTo(minValue: 0, maxValue: subViews.count - 2)
        toolbar.selectedItemIdentifier = toolbar.items[tabIndex].itemIdentifier
        
        super.showWindow(self)
        startDebugShortcutMonitor()
    }
    
    var isModal: Bool {
        return self.window?.isVisible ?? false
    }
    
    func showDialog() -> ModalDialogResponse {
     
        forceLoadingOfWindow()
        resetPreferencesFields()
        
        // Select the play queue prefs tab
        let tabIndex = (userDefaults[Self.key_lastDisplayedTab] as? Int ?? 0).clampedTo(minValue: 0, maxValue: subViews.count - 2)
        tabView.selectTabViewItem(at: tabIndex)
        toolbar.selectedItemIdentifier = toolbar.items[tabIndex].itemIdentifier
        
        theWindow.center()
        showWindow(self)
        
        return modalDialogResponse
    }
    
    private func resetPreferencesFields() {
        subViews.forEach {$0.resetFields()}
    }
    
    // --------------------------------------------------------------------------------
    
    // MARK: Actions
    
    @IBAction func switchToTabAction(_ sender: NSToolbarItem) {
        
        tabView.selectTabViewItem(at: sender.tag)
        if sender.itemIdentifier != Self.debugToolbarID {
            userDefaults[Self.key_lastDisplayedTab] = sender.tag
        }
    }
    
    @IBAction func resetToDefaultsAction(_ sender: Any) {
        let keys = preferences.preferencesWindowKeys
        let previous = Dictionary(uniqueKeysWithValues: keys.compactMap { key in
            preferences.defaults.object(forKey: key).map { (key, $0) }
        })
        keys.forEach { preferences.defaults.removeObject(forKey: $0) }
        resetPreferencesFields()
        // Restore the old model values before saving the default fields, so the
        // existing save handlers detect changes and update their runtime services.
        for (key, value) in previous { preferences.defaults.set(value, forKey: key) }
        guard saveAllPreferences() else { return }
        keys.forEach { preferences.defaults.removeObject(forKey: $0) }
        resetPreferencesFields()
        NotificationCenter.default.post(name: ViewPreferences.effectsGlassChanged, object: nil)
        userDefaults.synchronize()
    }

    private func saveAllPreferences() -> Bool {
        for (index, view) in subViews.enumerated() {
            do {
                try view.save()
            } catch {
                tabView.selectTabViewItem(at: index)
                return false
            }
        }
        return true
    }

    @IBAction func savePreferencesAction(_ sender: Any) {
        guard saveAllPreferences() else { return }
        userDefaults.synchronize()
        modalDialogResponse = .ok
        theWindow.close()
    }

    @IBAction func cancelPreferencesAction(_ sender: Any) {
        
        modalDialogResponse = .cancel
        theWindow.close()
    }
}

protocol PreferencesViewProtocol {
    
    var preferencesView: NSView {get}
    
    func resetFields()
    
    // Throws an exception if the input provided is invalid
    func save() throws
}


private final class DebugPreferencesViewController: NSViewController, PreferencesViewProtocol {
    private let transparency = NSSlider(value: 99, minValue: 0, maxValue: 100, target: nil, action: nil)
    private let blur = NSSlider(value: 20, minValue: 0, maxValue: 40, target: nil, action: nil)
    private let transparencyValue = NSTextField(labelWithString: "")
    private let blurValue = NSTextField(labelWithString: "")
    private var originalValues: (Double, Double)?
    var preferencesView: NSView { view }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 707, height: 480))
        let heading = NSTextField(labelWithString: "Unified effects — background blur")
        heading.font = .systemFont(ofSize: 13, weight: .semibold)
        heading.frame = NSRect(x: 25, y: 425, width: 600, height: 22)
        view.addSubview(heading)
        addRow("Transparency", slider: transparency, value: transparencyValue, y: 360)
        addRow("Blur", slider: blur, value: blurValue, y: 305)
        transparency.toolTip = "0% — fully transparent main window; 100% — fully opaque main window"
        let note = NSTextField(wrappingLabelWithString: "Main window opacity is 0% for fully transparent and 100% for fully opaque. Blur affects the main window. The effects panel stays sharp and opaque. Save keeps the settings. Cancel restores the previous values.")
        note.textColor = .secondaryLabelColor
        note.font = .systemFont(ofSize: 12)
        note.frame = NSRect(x: 25, y: 235, width: 600, height: 45)
        view.addSubview(note)
    }

    private func addRow(_ title: String, slider: NSSlider, value: NSTextField, y: CGFloat) {
        let label = NSTextField(labelWithString: title)
        label.frame = NSRect(x: 25, y: y, width: 125, height: 22)
        slider.frame = NSRect(x: 160, y: y, width: 360, height: 24)
        slider.target = self
        slider.action = #selector(sliderChanged(_:))
        slider.isContinuous = true
        slider.setAccessibilityLabel(title)
        value.frame = NSRect(x: 540, y: y, width: 85, height: 22)
        value.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        [label, slider, value].forEach(view.addSubview)
    }

    func resetFields() {
        let prefs = preferences.viewPreferences
        originalValues = (prefs.effectsGlassTransparency, prefs.effectsGlassBlur)
        transparency.doubleValue = prefs.effectsGlassTransparency
        blur.doubleValue = prefs.effectsGlassBlur
        updateValues()
    }

    @objc private func sliderChanged(_ sender: NSSlider) {
        let prefs = preferences.viewPreferences
        prefs.effectsGlassTransparency = transparency.doubleValue
        prefs.effectsGlassBlur = blur.doubleValue
        updateValues()
        NotificationCenter.default.post(name: ViewPreferences.effectsGlassChanged, object: nil)
    }

    private func updateValues() {
        transparencyValue.stringValue = String(format: "%.0f %%", transparency.doubleValue)
        blurValue.stringValue = String(format: "%.1f px", blur.doubleValue)
    }

    func save() throws {
        preferences.viewPreferences.effectsGlassTransparency = transparency.doubleValue
        preferences.viewPreferences.effectsGlassBlur = blur.doubleValue
        originalValues = nil
        NotificationCenter.default.post(name: ViewPreferences.effectsGlassChanged, object: nil)
    }

    func cancelPreview() {
        guard let originalValues else { return }
        preferences.viewPreferences.effectsGlassTransparency = originalValues.0
        preferences.viewPreferences.effectsGlassBlur = originalValues.1
        self.originalValues = nil
        NotificationCenter.default.post(name: ViewPreferences.effectsGlassChanged, object: nil)
    }
}
