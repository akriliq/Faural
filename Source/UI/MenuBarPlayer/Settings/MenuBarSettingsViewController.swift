//
//  MenuBarSettingsViewController.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//  

import AppKit

class MenuBarSettingsViewController: NSViewController, ColorSchemeObserver, FontSchemeObserver {
    
    override var nibName: NSNib.Name? {"MenuBarSettings"}
    
    @IBOutlet weak var tabView: NSTabView!
    @IBOutlet weak var themingTabView: NSTabView!
    
    @IBOutlet weak var btnShowArt: CheckBox!
    @IBOutlet weak var btnShowArtist: CheckBox!
    @IBOutlet weak var btnShowAlbum: CheckBox!
    @IBOutlet weak var btnShowChapterTitle: CheckBox!
    
    @IBOutlet weak var btnTimeElapsed: RadioButton!
    @IBOutlet weak var btnTimeRemaining: RadioButton!
    @IBOutlet weak var btnDuration: RadioButton!
    
    @IBOutlet weak var btnShowPlayQueue: CheckBox!
    
    private var themedTabs: [(tabs: NSTabView, buttons: [NSButton])] = []

    private lazy var messenger = Messenger(for: self)
    
    override func viewDidLoad() {
        
        super.viewDidLoad()
        installThemedTabs(tabView)
        installThemedTabs(themingTabView)
        colorSchemesManager.registerSchemeObserver(self)
        fontSchemesManager.registerObserver(self)
        colorSchemesManager.registerPropertyObserver(self, forProperties: [
            \.backgroundColor, \.primaryTextColor, \.secondaryTextColor, \.captionTextColor,
            \.activeControlColor, \.inactiveControlColor, \.buttonColor, \.primarySelectedTextColor
        ]) { [weak self] _ in self?.applySettingsTheme() }
        applySettingsTheme()

        // Update check box state if/when the PQ close button is clicked.
        messenger.subscribe(to: .MenuBarPlayer.togglePlayQueue, handler: {[weak self] in
            self?.btnShowPlayQueue.onIf(menuBarPlayerUIState.showPlayQueue)
        })
    }
    
    func prepareToShow() {
        
        tabView.selectTabViewItem(at: 0)
        themingTabView.selectTabViewItem(at: 0)
        
        btnShowArt.onIf(menuBarPlayerUIState.showAlbumArt)
        btnShowAlbum.onIf(menuBarPlayerUIState.showAlbum)
        btnShowArtist.onIf(menuBarPlayerUIState.showArtist)
        btnShowChapterTitle.onIf(menuBarPlayerUIState.showCurrentChapter)
        
        btnTimeElapsed.onIf(playerUIState.playbackPositionDisplayType == .elapsed)
        btnTimeRemaining.onIf(playerUIState.playbackPositionDisplayType == .remaining)
        btnDuration.onIf(playerUIState.playbackPositionDisplayType == .duration)

        btnShowPlayQueue.onIf(menuBarPlayerUIState.showPlayQueue)
        updateTabButtons()
    }
    
    private func installThemedTabs(_ tabs: NSTabView) {
        guard let parent = tabs.superview else { return }
        let frame = tabs.frame
        tabs.tabViewType = .noTabsNoBorder
        tabs.drawsBackground = false
        tabs.translatesAutoresizingMaskIntoConstraints = true
        tabs.frame = NSRect(x: frame.minX, y: frame.minY, width: frame.width, height: max(0, frame.height - 26))
        let buttons = tabs.tabViewItems.enumerated().map { index, item in
            let button = NSButton(title: item.label, target: self, action: #selector(selectSettingsTab(_:)))
            button.tag = index
            button.setButtonType(.toggle)
            button.alignment = .center
            button.heightAnchor.constraint(equalToConstant: 22).isActive = true
            return button
        }
        let header = NSStackView(views: buttons)
        header.spacing = 2
        header.distribution = .fillEqually
        parent.addSubview(header)
        header.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: tabs.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: tabs.trailingAnchor),
            header.bottomAnchor.constraint(equalTo: tabs.topAnchor, constant: -4),
            header.heightAnchor.constraint(equalToConstant: 22)
        ])
        themedTabs.append((tabs, buttons))
    }

    @objc private func selectSettingsTab(_ sender: NSButton) {
        guard let group = themedTabs.first(where: { $0.buttons.contains { $0 === sender } }) else { return }
        group.tabs.selectTabViewItem(at: sender.tag)
        applySettingsTheme()
    }

    private func updateTabButtons() {
        for group in themedTabs {
            let index = group.tabs.indexOfTabViewItem(group.tabs.selectedTabViewItem!)
            for button in group.buttons {
                SearchPresentationStyle.applyChoice(button, selected: button.tag == index)
            }
        }
    }

    private func applySettingsTheme() {
        MenuBarSettingsTheme.apply(to: view)
        updateTabButtons()
    }

    func colorSchemeChanged() { applySettingsTheme() }
    func fontSchemeChanged() { applySettingsTheme() }

    @IBAction func showOrHideAlbumArtAction(_ sender: CheckBox) {
        
        menuBarPlayerUIState.showAlbumArt.toggle()
        messenger.publish(.Player.showOrHideAlbumArt)
    }
    
    @IBAction func showOrHideArtistAction(_ sender: CheckBox) {
        
        menuBarPlayerUIState.showArtist.toggle()
        messenger.publish(.Player.showOrHideArtist)
    }
    
    @IBAction func showOrHideAlbumAction(_ sender: CheckBox) {
        
        menuBarPlayerUIState.showAlbum.toggle()
        messenger.publish(.Player.showOrHideAlbum)
    }
    
    @IBAction func showOrHideChapterTitleAction(_ sender: CheckBox) {
        
        menuBarPlayerUIState.showCurrentChapter.toggle()
        messenger.publish(.Player.showOrHideCurrentChapter)
    }
    
    // Shows/hides the Play Queue view
    @IBAction func showPlayQueueAction(_ sender: CheckBox) {
        
        menuBarPlayerUIState.showPlayQueue = sender.isOn
        messenger.publish(.MenuBarPlayer.togglePlayQueue)
    }
    
    @IBAction func playbackPositionDisplayTypeAction(_ sender: RadioButton) {
        
        let displayType: PlaybackPositionDisplayType
        
        switch sender.tag {
            
        case 0:
            displayType = .elapsed
            
        case 1:
            displayType = .remaining
            
        case 2:
            displayType = .duration
            
        default:
            return
        }
        
        playerUIState.playbackPositionDisplayType = displayType
        messenger.publish(.Player.setPlaybackPositionDisplayType, payload: displayType)
    }
    
    @IBAction func closeAction(_ sender: NSButton) {
        messenger.publish(.MenuBarPlayer.toggleSettingsMenu)
    }
}

/// Styles every tab, including controls in tabs that are currently hidden.
enum MenuBarSettingsTheme {
    static func apply(to root: NSView) {
        let colors = systemColorScheme
        if type(of: root) == NSView.self {
            root.wantsLayer = true
            root.layer?.backgroundColor = colors.backgroundColor.cgColor
        }
        if let tabs = root as? NSTabView {
            tabs.drawsBackground = false
            tabs.tabViewItems.compactMap(\.view).forEach { apply(to: $0) }
            return
        }
        if let box = root as? NSBox, box.boxType == .custom {
            box.fillColor = colors.backgroundColor
            box.borderColor = colors.inactiveControlColor
        }
        if let field = root as? NSTextField {
            field.font = field.stringValue == "Settings" ? systemFontScheme.captionFont : systemFontScheme.smallFont
            field.textColor = field.stringValue == "Settings" ? colors.captionTextColor : colors.primaryTextColor
            field.drawsBackground = false
        }
        if let button = root as? NSButton {
            button.font = systemFontScheme.smallFont
            button.contentTintColor = colors.buttonColor
            let title = NSAttributedString(string: button.title, attributes: [
                .font: systemFontScheme.smallFont, .foregroundColor: colors.primaryTextColor
            ])
            button.attributedTitle = title
            button.attributedAlternateTitle = title
            button.focusRingType = .none
            button.needsDisplay = true
        }
        if let scroll = root as? NSScrollView {
            scroll.borderType = .noBorder
            scroll.drawsBackground = false
            scroll.backgroundColor = colors.backgroundColor
            scroll.contentView.drawsBackground = false
            if !(scroll.verticalScroller is PrettyVerticalScroller) {
                let scroller = PrettyVerticalScroller(frame: NSRect(x: 0, y: 0, width: 15, height: 100))
                scroller.scrollView = scroll
                scroller.clipView = scroll.contentView
                scroller.contentView = scroll.documentView
                scroller.registerColorSchemeObserver()
                scroll.verticalScroller = scroller
            }
        }
        if let table = root as? NSTableView {
            table.backgroundColor = colors.backgroundColor
            table.reloadData()
            return
        }
        root.subviews.forEach { apply(to: $0) }
    }
}

class MenuBarSchemeCell: NSTableCellView {
    override var backgroundStyle: NSView.BackgroundStyle { didSet { applyTheme() } }

    func applyTheme() {
        textField?.font = systemFontScheme.smallFont
        textField?.textColor = backgroundStyle == .emphasized
            ? systemColorScheme.primarySelectedTextColor : systemColorScheme.primaryTextColor
    }
}

/// Preserve native switch/radio behavior and accessibility while drawing theme colors.
class MenuBarSettingsOptionCell: NSButtonCell {
    var isRadio: Bool { false }
    override func draw(withFrame frame: NSRect, in controlView: NSView) {
        let colors = systemColorScheme
        let glyph = NSRect(x: frame.minX, y: frame.midY - 6, width: 12, height: 12)
        let selected = state == .on
        let shape = isRadio ? NSBezierPath(ovalIn: glyph)
            : NSBezierPath(roundedRect: glyph, xRadius: 2, yRadius: 2)
        (selected ? colors.activeControlColor : colors.backgroundColor).setFill()
        shape.fill()
        (selected ? colors.activeControlColor : colors.inactiveControlColor).setStroke()
        shape.lineWidth = 1
        shape.stroke()
        if selected {
            colors.backgroundColor.setFill()
            if isRadio {
                NSBezierPath(ovalIn: glyph.insetBy(dx: 4, dy: 4)).fill()
            } else {
                // Keep the checkmark upright in either view coordinate system.
                let bottom = controlView.isFlipped ? glyph.maxY - 3 : glyph.minY + 3
                let top = controlView.isFlipped ? glyph.minY + 3 : glyph.maxY - 3
                let tick = NSBezierPath()
                tick.move(to: NSPoint(x: glyph.minX + 2.5, y: glyph.midY))
                tick.line(to: NSPoint(x: glyph.minX + 5, y: bottom))
                tick.line(to: NSPoint(x: glyph.maxX - 2, y: top))
                tick.lineWidth = 1.5
                colors.backgroundColor.setStroke()
                tick.stroke()
            }
        }
        let text = NSAttributedString(string: title, attributes: [
            .font: systemFontScheme.smallFont, .foregroundColor: colors.primaryTextColor
        ])
        text.draw(at: NSPoint(x: glyph.maxX + 5, y: frame.midY - text.size().height / 2))
    }
}

class MenuBarSettingsRadioCell: MenuBarSettingsOptionCell {
    override var isRadio: Bool { true }
}
