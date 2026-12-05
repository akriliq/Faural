//
//  PlayQueueContainer.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//  

import Cocoa

class PlayQueueContainer: NSView, ColorSchemeObserver {
    
    @IBOutlet weak var lblTracksSummary: NSTextField!
    @IBOutlet weak var lblDurationSummary: NSTextField!
    
    @IBOutlet weak var btnImportTracks: NSButton!
    
    @IBOutlet weak var btnRemoveTracks: NSButton!
    @IBOutlet weak var btnCropTracks: NSButton!
    @IBOutlet weak var btnRemoveAllTracks: NSButton!
    
    @IBOutlet weak var btnMoveTracksUp: NSButton!
    @IBOutlet weak var btnMoveTracksDown: NSButton!
    @IBOutlet weak var btnMoveTracksToTop: NSButton!
    @IBOutlet weak var btnMoveTracksToBottom: NSButton!
    
    @IBOutlet weak var btnClearSelection: NSButton!
    @IBOutlet weak var btnInvertSelection: NSButton!
    
    @IBOutlet weak var btnSearch: NSButton!
    @IBOutlet weak var btnSortPopup: NSPopUpButton!
    
    @IBOutlet weak var btnExport: NSButton!
    
    @IBOutlet weak var btnPageUp: NSButton!
    @IBOutlet weak var btnPageDown: NSButton!
    @IBOutlet weak var btnScrollToTop: NSButton!
    @IBOutlet weak var btnScrollToBottom: NSButton!
    
    var allButtons: [ColorSchemePropertyChangeReceiver] = []
    var viewsToShowOnMouseOver: [NSView] = []
    var viewsToHideOnMouseOver: [NSView] = []
    private var showsPlaylistControls = false
    private var displaysSpecialPlaylist = false
    private var commandFooter: PlaylistHoverFooter?

    func updateControls(for playlist: PlayQueue, specialView: SpecialPlaylistView) {
        let wasSpecial = displaysSpecialPlaylist
        displaysSpecialPlaylist = playlist.isSpecial
        if showsPlaylistControls { btnImportTracks.isHidden = displaysSpecialPlaylist }
        commandFooter?.omittedCommand = displaysSpecialPlaylist ? btnImportTracks : nil
        commandFooter?.needsLayout = true
        guard displaysSpecialPlaylist || wasSpecial else { return }

        let editable = specialView.canEdit
        let hasRows = specialView.rowCount > 0
        let hasSelection = specialView.selectedCount > 0
        btnRemoveTracks.isEnabled = !displaysSpecialPlaylist || (editable && hasSelection)
        btnCropTracks.isEnabled = btnRemoveTracks.isEnabled
        btnRemoveAllTracks.isEnabled = !displaysSpecialPlaylist || (editable && hasRows)
        [btnMoveTracksUp, btnMoveTracksDown, btnMoveTracksToTop, btnMoveTracksToBottom].forEach {
            $0?.isEnabled = !displaysSpecialPlaylist || specialView.canMoveSelection
        }
        btnSortPopup?.isEnabled = !displaysSpecialPlaylist || (editable && specialView.rowCount > 1)
        btnClearSelection?.isEnabled = !displaysSpecialPlaylist || hasSelection
        btnInvertSelection?.isEnabled = !displaysSpecialPlaylist || hasRows
        btnExport?.isEnabled = !displaysSpecialPlaylist || hasSelection
    }
    
    override func awakeFromNib() {
        
        super.awakeFromNib()
        
        // OS-specific images
        btnMoveTracksToTop.image = .imgMoveToTop
        btnMoveTracksToBottom.image = .imgMoveToBottom
        
        setUpSubviewsForAutoHide()
        installHoverFooter()
        applyHoverState()
        
        colorSchemesManager.registerSchemeObserver(self)
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.buttonColor, changeReceivers: allButtons)
    }
    
    func setUpSubviewsForAutoHide() {
        
        viewsToShowOnMouseOver = [btnImportTracks,
                                  btnRemoveTracks, btnCropTracks, btnRemoveAllTracks,
                                  btnMoveTracksUp, btnMoveTracksDown, btnMoveTracksToTop, btnMoveTracksToBottom,
                                  btnClearSelection, btnInvertSelection,
                                  btnSearch, btnSortPopup,
                                  btnExport,
                                  btnPageUp, btnPageDown, btnScrollToTop, btnScrollToBottom]
        
        viewsToHideOnMouseOver = [lblTracksSummary, lblDurationSummary]
        
        allButtons = [btnImportTracks, btnRemoveTracks, btnCropTracks, btnRemoveAllTracks, btnMoveTracksUp, btnMoveTracksDown, btnMoveTracksToTop, btnMoveTracksToBottom, btnClearSelection, btnInvertSelection, btnSearch, btnSortPopup, btnExport, btnPageUp, btnPageDown, btnScrollToTop, btnScrollToBottom]
    }
    
    private func installHoverFooter() {
        let buttons = viewsToShowOnMouseOver.filter { $0 !== btnSearch } + (btnSearch.map { [$0] } ?? [])
        let summaries = [lblTracksSummary!, lblDurationSummary!]
        let moving = buttons + summaries
        let body = subviews.filter { ($0 is NSScrollView || $0 is NSTabView) && $0.frame.height > 100 }
        let baseHeight = max(24, (body.first?.frame.minY ?? 36) - 4)
        NSLayoutConstraint.deactivate(constraints.filter { c in moving.contains { c.firstItem === $0 || c.secondItem === $0 } })
        for item in moving {
            NSLayoutConstraint.deactivate(item.constraints.filter { $0.firstAttribute == .width || $0.firstAttribute == .height })
            item.removeFromSuperview()
        }
        let summary = NSStackView(views: [summaries[0], NSView(), summaries[1]])
        summary.alignment = .centerY
        summary.spacing = 4
        summaries[0].setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let footer = PlaylistHoverFooter(buttons: buttons, searchButton: btnSearch, baseHeight: baseHeight)
        commandFooter = footer
        addSubview(footer)
        footer.translatesAutoresizingMaskIntoConstraints = false
        footer.addSubview(summary)
        summary.translatesAutoresizingMaskIntoConstraints = false
        let height = footer.heightAnchor.constraint(equalToConstant: baseHeight)
        footer.heightConstraint = height
        NSLayoutConstraint.activate([
            footer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            footer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            footer.bottomAnchor.constraint(equalTo: bottomAnchor), height,
            summary.leadingAnchor.constraint(equalTo: footer.leadingAnchor),
            summary.trailingAnchor.constraint(equalTo: footer.trailingAnchor),
            summary.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            summary.heightAnchor.constraint(equalToConstant: 20)
        ])
        for pane in body {
            let frame = pane.frame
            NSLayoutConstraint.deactivate(constraints.filter { $0.firstItem === pane || $0.secondItem === pane })
            NSLayoutConstraint.deactivate(pane.constraints.filter { $0.firstAttribute == .width || $0.firstAttribute == .height })
            pane.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                pane.leadingAnchor.constraint(equalTo: leadingAnchor, constant: frame.minX),
                pane.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -(bounds.maxX - frame.maxX)),
                pane.topAnchor.constraint(equalTo: topAnchor, constant: bounds.maxY - frame.maxY),
                pane.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -4)
            ])
        }
    }

    private func applyHoverState() {
        for command in viewsToShowOnMouseOver {
            command.isHidden = !showsPlaylistControls || (command === btnImportTracks && displaysSpecialPlaylist)
        }
        viewsToHideOnMouseOver.forEach { $0.isHidden = showsPlaylistControls }
    }

    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        updateTrackingAreas()
    }

    func startTracking() { updateTrackingAreas() }
    func stopTracking() { removeAllTrackingAreas() }

    override func updateTrackingAreas() {
        removeAllTrackingAreas()
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect],
                                      owner: self, userInfo: nil))
        super.updateTrackingAreas()
    }

    override func mouseEntered(with event: NSEvent) {
        showsPlaylistControls = true
        applyHoverState()
    }

    override func mouseExited(with event: NSEvent) {
        showsPlaylistControls = false
        applyHoverState()
    }

    func colorSchemeChanged() {
        allButtons.forEach { $0.colorChanged(systemColorScheme.buttonColor) }
    }
}

/// Commands occupy the same area as the summary, and are centered within each row.
private final class PlaylistHoverFooter: NSView {
    var heightConstraint: NSLayoutConstraint?
    weak var omittedCommand: NSView?
    private let buttons: [NSView]
    private let buttonSizes: [NSSize]
    private weak var searchButton: NSView?
    private let baseHeight: CGFloat

    init(buttons: [NSView], searchButton: NSView?, baseHeight: CGFloat) {
        self.buttons = buttons
        self.buttonSizes = buttons.map { button in
            // The sort popup's XIB height is smaller than an ordinary button's drawing area.
            let height = button is NSPopUpButton ? min(20, max(8, button.frame.height)) : 20
            return NSSize(width: max(12, min(22, button.frame.width)), height: height)
        }
        self.searchButton = searchButton
        self.baseHeight = baseHeight
        super.init(frame: .zero)
        for button in buttons {
            addSubview(button)
            button.translatesAutoresizingMaskIntoConstraints = true
            button.autoresizingMask = []
            (button as? NSPopUpButton)?.imageScaling = .scaleProportionallyDown
        }
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        var rows: [[(NSView, CGFloat, NSSize)]] = [[]]
        var totals: [CGFloat] = [0]
        for (button, size) in zip(buttons, buttonSizes) where button !== omittedCommand {
            let width = size.width
            var row = rows.count - 1
            var gap: CGFloat = totals[row] == 0 ? 0 : (button === searchButton ? 16 : 5)
            if totals[row] + gap + width > bounds.width, !rows[row].isEmpty {
                rows.append([]); totals.append(0); row += 1; gap = 0
            }
            let x = totals[row] + gap
            rows[row].append((button, x, size))
            totals[row] = x + width
        }
        let height = baseHeight + CGFloat(rows.count - 1) * 24
        if heightConstraint?.constant != height { heightConstraint?.constant = height }
        let blockHeight = CGFloat(rows.count) * 24
        let top = (bounds.height + blockHeight) / 2
        for (index, row) in rows.enumerated() {
            let offset = max(0, (bounds.width - totals[index]) / 2)
            for (button, x, size) in row {
                let centerY = top - CGFloat(index * 24) - 12
                button.frame = NSRect(x: offset + x, y: centerY - size.height / 2,
                                      width: size.width, height: size.height)
            }
        }
    }
}
