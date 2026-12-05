import Cocoa

/// A status-item panel with a theme-owned surface, avoiding NSMenu's system-colored gutters.
class MenuBarAppModeController: NSObject, AppModeController, ColorSchemeObserver {
    var mode: AppMode { .menuBar }
    var windowMagnetism = false
    var mainWindow: NSWindow? { panel }
    var isShowingPlayer: Bool { panel?.isVisible == true }
    var isShowingPlayQueue: Bool { menuBarPlayerUIState.showPlayQueue }
    var isShowingLyrics: Bool { true }
    var isShowingEffects: Bool { true }
    var isShowingChaptersList: Bool { true }
    var isShowingVisualizer: Bool { false }
    var isShowingWaveform: Bool { false }
    var isShowingTrackInfo: Bool { true }

    private var statusItem: NSStatusItem?
    private var panel: MenuBarSurfacePanel?
    private let surface = MenuBarSurface()
    private let scroll = NSScrollView()
    private let stack = NSStackView()
    private let playerViewController = MenuBarPlayerViewController()
    private let queueController = MenuBarPlayQueueViewController()
    private let searchController = CompactPlayQueueSearchViewController()
    private let settingsController = MenuBarSettingsViewController()
    private var showSettings = false
    private var showSearch = false
    private var heights: [ObjectIdentifier: CGFloat] = [:]
    private var outsideMonitor: Any?
    private var deactivateObserver: NSObjectProtocol?
    private lazy var messenger = Messenger(for: self)

    func presentMode(transitioningFromMode previousMode: AppMode?) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.activate(ignoringOtherApps: true)
        let panel = MenuBarSurfacePanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 180),
                                        styleMask: [.borderless], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = true
        panel.collectionBehavior = [.transient, .moveToActiveSpace, .fullScreenAuxiliary]
        panel.level = .floating
        panel.contentView = surface
        self.panel = panel
        panel.onCancel = { [weak self] in self?.closePanel() }
        surface.wantsLayer = true
        surface.layer?.cornerRadius = playerUIState.cornerRadius
        surface.layer?.masksToBounds = true
        surface.addSubview(scroll)
        scroll.anchorToSuperview()
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.contentView.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        let scroller = PrettyVerticalScroller(frame: NSRect(x: 0, y: 0, width: 15, height: 100))
        scroller.scrollView = scroll
        scroller.clipView = scroll.contentView
        scroller.contentView = stack
        scroller.registerColorSchemeObserver()
        scroll.verticalScroller = scroller
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        scroll.documentView = stack
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let icon = NSImage.fauralAppIcon?.copy() as? NSImage
        icon?.size = NSSize(width: 18, height: 18)
        icon?.isTemplate = false
        statusItem?.button?.image = icon
        statusItem?.button?.toolTip = "Faural v\(NSApp.appVersion)"
        statusItem?.button?.target = self
        statusItem?.button?.action = #selector(togglePanel)
        messenger.subscribe(to: .MenuBarPlayer.togglePlayQueue, handler: updatePanelContent)
        messenger.subscribe(to: .View.changeWindowCornerRadius) { [weak self] (radius: CGFloat) in
            self?.surface.layer?.cornerRadius = radius
        }
        messenger.subscribe(to: .MenuBarPlayer.toggleSettingsMenu) { [weak self] in
            guard let self else { return }
            self.showSettings.toggle()
            if self.showSettings { self.settingsController.prepareToShow() }
            self.updatePanelContent()
        }
        messenger.subscribe(to: .PlayQueue.search) { [weak self] in
            guard let self, menuBarPlayerUIState.showPlayQueue else { return }
            self.showSearch = true
            self.updatePanelContent()
            self.searchController.prepareForSearch()
        }
        messenger.subscribe(to: .PlayQueue.goToPlayingTrack) { [weak self] in self?.queueController.goToPlayingTrack() }
        messenger.subscribe(to: .PlayQueue.specialPlaylistOpened) { [weak self] in
            self?.showSearch = false
            self?.updatePanelContent()
        }
        _ = searchController.view
        _ = settingsController.view
        searchController.onDone = { [weak self] in self?.showSearch = false; self?.updatePanelContent() }
        searchController.resultsTable.onRevealResult = { [weak self] playlist, track in
            guard let self, let index = playlist.indexOfTrack(track) else { return }
            playlistCatalog.select(playlist)
            self.queueController.playlistSelectionChanged()
            self.queueController.revealPlaylistRow(index)
            self.showSearch = false
            self.updatePanelContent()
        }
        outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.closePanel() }
        deactivateObserver = NotificationCenter.default.addObserver(forName: NSApplication.willResignActiveNotification,
                                                                    object: NSApp, queue: .main) { [weak self] _ in self?.closePanel() }
        colorSchemesManager.registerSchemeObserver(self)
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.backgroundColor) { [weak self] _ in self?.colorSchemeChanged() }
        updatePanelContent()
    }

    @objc private func togglePanel() {
        guard let panel else { return }
        if panel.isVisible { closePanel(); return }
        NSApp.activate(ignoringOtherApps: true)
        updatePanelContent()
        panel.makeKeyAndOrderFront(nil)
        messenger.publish(.MenuBarPlayer.menuWillOpen)
    }

    private func closePanel() {
        guard let panel else { return }
        panel.orderOut(nil)
        messenger.publish(.MenuBarPlayer.menuDidClose)
    }

    private func updatePanelContent() {
        guard let panel else { return }
        for view in stack.arrangedSubviews { stack.removeArrangedSubview(view); view.removeFromSuperview() }
        var views: [NSView] = [playerViewController.view]
        if menuBarPlayerUIState.showPlayQueue { views.append(showSearch ? searchController.view : queueController.view) }
        if showSettings { views.append(settingsController.view) }
        for view in views {
            let key = ObjectIdentifier(view)
            if heights[key] == nil { heights[key] = view.frame.height }
            NSLayoutConstraint.deactivate(view.constraints.filter { $0.identifier == "menuBar.panel.width" || $0.identifier == "menuBar.panel.height" })
            stack.addArrangedSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
            let width = view.widthAnchor.constraint(equalToConstant: 300)
            width.identifier = "menuBar.panel.width"
            let height = view.heightAnchor.constraint(equalToConstant: heights[key]!)
            height.identifier = "menuBar.panel.height"
            NSLayoutConstraint.activate([width, height])
        }
        let height: CGFloat = views.reduce(CGFloat(0)) { $0 + heights[ObjectIdentifier($1)]! }
        stack.frame = NSRect(x: 0, y: 0, width: 300, height: height)
        let buttonFrame = statusItem?.button.flatMap { button in button.window?.convertToScreen(button.convert(button.bounds, to: nil)) }
        let screen = NSScreen.screens.first { $0.frame.contains(buttonFrame?.origin ?? .zero) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 800, height: 600)
        let h = min(height, visible.height - 8)
        let x = min(max((buttonFrame?.midX ?? visible.midX) - 150, visible.minX), visible.maxX - 300)
        let top = buttonFrame?.minY ?? visible.maxY
        panel.setFrame(NSRect(x: x, y: max(visible.minY + 4, top - h), width: 300, height: h), display: true)
        surface.needsDisplay = true
        stack.layoutSubtreeIfNeeded()
        scroll.contentView.scroll(to: NSPoint(x: 0, y: stack.isFlipped ? 0 : max(0, height - h)))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    func colorSchemeChanged() { surface.needsDisplay = true; scroll.verticalScroller?.needsDisplay = true }

    func dismissMode() {
        closePanel()
        if let outsideMonitor { NSEvent.removeMonitor(outsideMonitor) }
        outsideMonitor = nil
        if let deactivateObserver { NotificationCenter.default.removeObserver(deactivateObserver) }
        deactivateObserver = nil
        messenger.unsubscribeFromAll()
        [playerViewController, queueController, searchController, settingsController].forEach { $0.destroy() }
        panel?.close()
        panel = nil
        if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
        statusItem = nil
    }
}

private final class MenuBarSurfacePanel: NSPanel {
    var onCancel: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

private final class MenuBarSurface: NSView {
    override func draw(_ dirtyRect: NSRect) {
        systemColorScheme.backgroundColor.setFill()
        bounds.fill()
    }
}
