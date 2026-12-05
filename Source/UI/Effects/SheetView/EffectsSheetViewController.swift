//
//  EffectsSheetViewController.swift
//  Aural
//
//  Copyright © 2025 Kartik Venugopal. All rights reserved.
//
//  This software is licensed under the MIT software license.
//  See the file "LICENSE" in the project root directory for license terms.
//  

import AppKit
import CoreImage

class EffectsSheetViewController: NSViewController {
    
    static let panelSize = NSSize(width: 440, height: 200)

    override var nibName: NSNib.Name? {"EffectsSheetView"}
    
    @IBOutlet weak var btnClose: TintedImageButton!
    @IBOutlet weak var effectsViewController: EffectsContainerViewController!

    var initialTab: EffectsUnitType = .master
    private(set) var isGlassPresented = false
    private var glassPresentation: EffectsGlassPresentation?

    func presentGlass(from presenter: NSViewController, separatePanel: Bool = false) {
        isGlassPresented = true
        _ = view
        let presentation = EffectsGlassPresentation(separatePanel: separatePanel)
        glassPresentation = presentation
        presenter.present(self, animator: presentation)
    }

    
    override func viewDidLoad() {
        
        super.viewDidLoad()
        view.addSubview(effectsViewController.view)
        
        btnClose.bringToFront()
        
        colorSchemesManager.registerSchemeObserver(self)
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.buttonColor, changeReceiver: btnClose)
    }
    
    override func viewWillAppear() {
        
        super.viewWillAppear()
        effectsViewController.showTab(initialTab)
        initialTab = .master
    }
    
    override func viewDidAppear() {
        
        super.viewDidAppear()
        
        guard !isGlassPresented else { return }
        // Disable resizing of the view
        let contentSize = effectsViewController.view.frame.size
        view.window?.minSize = contentSize
        view.window?.maxSize = contentSize
    }
    
    @IBAction func closeAction(_ sender: NSButton) {
        endSheet()
    }
    
    func endSheet() {
        
        dismiss(self)
        isGlassPresented = false
        glassPresentation = nil
        Messenger.publish(.Effects.sheetDismissed)
    }
    
    override func destroy() {
        if isGlassPresented { endSheet() }
        effectsViewController?.destroy()
    }
}

extension EffectsSheetViewController: ColorSchemeObserver {
    
    func colorSchemeChanged() {
        btnClose.contentTintColor = systemColorScheme.buttonColor
    }
}

private final class EffectsGlassPresentation: NSObject, NSViewControllerPresentationAnimator {
    private var overlay: EffectsGlassOverlay?
    private var escapeMonitor: Any?
    private weak var previousResponder: NSResponder?
    private let separatePanel: Bool
    private var panel: EffectsGlassPanel?

    init(separatePanel: Bool) { self.separatePanel = separatePanel }


    func animatePresentation(of controller: NSViewController, from presenter: NSViewController) {
        guard let host = presenter.view.window?.contentView,
              let effects = controller as? EffectsSheetViewController else { return }
        previousResponder = host.window?.firstResponder
        let overlay = EffectsGlassOverlay(frame: host.bounds, content: controller.view, separatePanel: separatePanel)
        overlay.autoresizingMask = [.width, .height]
        overlay.onClose = { [weak effects] in effects?.endSheet() }
        host.addSubview(overlay)
        self.overlay = overlay
        overlay.start()
        if separatePanel, let parent = host.window {
            let surface = overlay.panelSurface
            let size = surface.frame.size
            let frame = NSRect(x: parent.frame.midX - size.width / 2,
                               y: parent.frame.midY - size.height / 2,
                               width: size.width, height: size.height)
            let panel = EffectsGlassPanel(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
            panel.isReleasedWhenClosed = false
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = true
            panel.contentView = surface
            parent.addChildWindow(panel, ordered: .above)
            panel.makeKeyAndOrderFront(nil)
            self.panel = panel
        }
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak overlay] event in
            guard let overlay, event.keyCode == 53,
                  event.window === overlay.window || event.window === self?.panel else { return event }
            overlay.onClose?()
            return nil
        }
    }

    func animateDismissal(of controller: NSViewController, from presenter: NSViewController) {
        if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor) }
        escapeMonitor = nil
        let window = overlay?.window
        if let panel {
            window?.removeChildWindow(panel)
            panel.orderOut(nil)
            panel.contentView = nil
            self.panel = nil
        }
        overlay?.stop()
        controller.view.removeFromSuperview()
        overlay?.removeFromSuperview()
        overlay = nil
        window?.makeFirstResponder(previousResponder)
    }
}

private final class EffectsGlassOverlay: NSView {
    var onClose: (() -> Void)?
    private let surface: EffectsPanelSurface
    var panelSurface: NSView { surface }
    private let separatePanel: Bool
    private let panelSize: NSSize
    private var timer: Timer?
    private var settingsObserver: NSObjectProtocol?
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var isCapturing = false
    private var backdrop: NSImage?
    private var backdropOpacity: CGFloat = 0.99
    private var originalViews: [(view: NSView, alpha: CGFloat)] = []
    private var originalWindowAppearance: (background: NSColor, opaque: Bool)?

    init(frame: NSRect, content: NSView? = nil, separatePanel: Bool = true) {
        self.separatePanel = separatePanel
        panelSize = content?.frame.size ?? .zero
        surface = EffectsPanelSurface(frame: NSRect(origin: .zero, size: panelSize))
        super.init(frame: frame)
        wantsLayer = true
        surface.wantsLayer = true
        surface.layer?.cornerRadius = 8
        surface.layer?.masksToBounds = true
        if let content {
            surface.addSubview(content)
            content.frame = surface.bounds
        }
        if !separatePanel { addSubview(surface) }
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = 16
        shadow.shadowOffset = NSSize(width: 0, height: -4)
        surface.shadow = shadow
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        guard !separatePanel else { return }
        surface.setFrameOrigin(NSPoint(x: (bounds.width - panelSize.width) / 2,
                                       y: (bounds.height - panelSize.height) / 2))
    }

    override func draw(_ dirtyRect: NSRect) {
        backdrop?.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: backdropOpacity)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if separatePanel || !surface.frame.contains(point) { onClose?() }
    }

    func start() {
        guard let host = superview, let window else { return }
        originalViews = host.subviews.filter { $0 !== self }.map { ($0, $0.alphaValue) }
        originalWindowAppearance = (window.backgroundColor, window.isOpaque)
        window.isOpaque = false
        window.backgroundColor = .clear
        originalViews.forEach { $0.view.alphaValue = 0 }
        needsLayout = true
        layoutSubtreeIfNeeded()
        refreshBackdrop()
        settingsObserver = NotificationCenter.default.addObserver(forName: ViewPreferences.effectsGlassChanged,
                                                                  object: nil, queue: .main) { [weak self] _ in
            self?.refreshBackdrop()
        }
        let timer = Timer(timeInterval: 0.12, repeats: true) { [weak self] _ in self?.refreshBackdrop() }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        RunLoop.main.add(timer, forMode: .modalPanel)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let settingsObserver { NotificationCenter.default.removeObserver(settingsObserver) }
        settingsObserver = nil
        originalViews.forEach { $0.view.alphaValue = $0.alpha }
        originalViews.removeAll()
        if let originalWindowAppearance {
            window?.backgroundColor = originalWindowAppearance.background
            window?.isOpaque = originalWindowAppearance.opaque
        }
        originalWindowAppearance = nil
        superview?.needsDisplay = true
        onClose = nil
    }

    private func refreshBackdrop() {
        guard !isCapturing, let host = superview, let window,
              !window.isMiniaturized, window.occlusionState.contains(.visible) else { return }
        isCapturing = true
        defer { isCapturing = false }
        let prefs = preferences.viewPreferences
        let transparency = prefs.effectsGlassTransparency
        let blur = prefs.effectsGlassBlur
        backdropOpacity = CGFloat((transparency.isFinite ? transparency : 99).clamped(to: 0...100) / 100)
        needsDisplay = true
        surface.needsDisplay = true
        let radius = (blur.isFinite ? blur : 20).clamped(to: 0...40)
        let captureRect = convert(bounds, to: host)
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: captureRect) else { return }
        // Render the original controls offscreen. The main window displays only
        // this snapshot, allowing its opacity to vary independently of the panel.
        alphaValue = 0
        originalViews.forEach { $0.view.alphaValue = $0.alpha }
        host.cacheDisplay(in: captureRect, to: bitmap)
        originalViews.forEach { $0.view.alphaValue = 0 }
        alphaValue = 1
        guard let image = bitmap.cgImage else { return }
        let input = CIImage(cgImage: image)
        let scale = CGFloat(bitmap.pixelsWide) / max(captureRect.width, 1)
        let output = input.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius * Double(scale)])
            .cropped(to: input.extent)
        guard let rendered = context.createCGImage(output, from: input.extent) else { return }
        backdrop = NSImage(cgImage: rendered, size: bounds.size)
        needsDisplay = true
    }
}

private final class EffectsPanelSurface: NSView {
    override func draw(_ dirtyRect: NSRect) {
        systemColorScheme.backgroundColor.setFill()
        bounds.fill()
    }
}

private final class EffectsGlassPanel: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// One confirmation path for toolbar, context-menu and main-menu clearing.
/// The model is captured before entering the modal loop, then checked again on Yes.
final class PlaylistClearConfirmation {
    private static var isPresenting = false

    @discardableResult
    static func clear(_ playlist: PlayQueue, in window: NSWindow?) -> Bool {
        guard playlist.kind != .favoriteFolder, !playlist.isBeingModified,
              !player.isInGaplessPlaybackMode, playlistCatalog.contains(playlist),
              confirm(in: window), !playlist.isBeingModified,
              !player.isInGaplessPlaybackMode, playlistCatalog.contains(playlist) else { return false }
        if playlist.isSpecial {
            playlistCatalog.removeSpecialItems(playlistCatalog.specialPlaylistItems(in: playlist), from: playlist)
        } else {
            playlist.removeAllTracks()
        }
        Messenger.publish(.PlayQueue.refresh, payload: PlayQueueView.allCases)
        Messenger.publish(.PlayQueue.updateSummary)
        return true
    }

    static func confirm(in sourceWindow: NSWindow?) -> Bool {
        guard !isPresenting else { return false }
        isPresenting = true
        defer { isPresenting = false }

        let anchor = sourceWindow ?? NSApp.keyWindow ?? NSApp.mainWindow
        let panel = PlaylistClearPanel(contentRect: NSRect(origin: .zero, size: EffectsSheetViewController.panelSize),
                                       styleMask: [.borderless], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.level = max(.modalPanel, anchor?.level ?? .normal)
        panel.hidesOnDeactivate = true
        panel.setAccessibilityLabel("Remove all tracks confirmation")
        let content = EffectsPanelSurface(frame: NSRect(origin: .zero, size: EffectsSheetViewController.panelSize))
        content.wantsLayer = true
        content.layer?.cornerRadius = 8
        content.layer?.masksToBounds = true
        panel.contentView = content

        let question = NSTextField(wrappingLabelWithString: "Remove all tracks from plylist?")
        question.font = systemFontScheme.normalFont
        question.textColor = systemColorScheme.primaryTextColor
        question.alignment = .center
        let yes = PlaylistClearChoiceButton(title: "Yes", target: panel, action: #selector(PlaylistClearPanel.accept(_:)))
        let no = PlaylistClearChoiceButton(title: "No", target: panel, action: #selector(PlaylistClearPanel.cancelOperation(_:)))
        yes.bezelStyle = .rounded
        no.bezelStyle = .rounded
        yes.isBordered = false
        no.isBordered = false
        yes.focusRingType = .none
        no.focusRingType = .none
        no.nextKeyView = yes
        yes.nextKeyView = no
        panel.choices = [no, yes]
        panel.choose(no)
        let buttons = NSStackView(views: [no, yes])
        buttons.spacing = 16
        for view in [question, buttons] {
            content.addSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        NSLayoutConstraint.activate([
            question.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            question.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            question.centerYAnchor.constraint(equalTo: content.centerYAnchor, constant: -22),
            buttons.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            buttons.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -34),
            yes.widthAnchor.constraint(equalToConstant: 80), no.widthAnchor.constraint(equalToConstant: 80),
            yes.heightAnchor.constraint(equalToConstant: 28), no.heightAnchor.constraint(equalToConstant: 28)
        ])
        let screen = anchor?.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 800, height: 600)
        let center = anchor?.frame ?? visible
        panel.setFrameOrigin(NSPoint(x: min(max(center.midX - panel.frame.width / 2, visible.minX), visible.maxX - panel.frame.width),
                                     y: min(max(center.midY - panel.frame.height / 2, visible.minY), visible.maxY - panel.frame.height)))

        // Include independent modules on every display, including non-key
        // visualizers. Shadow/helper panels retain their normal rendering.
        let windows = NSApp.windows.filter {
            $0.isVisible && !$0.isMiniaturized && $0 !== panel &&
                ($0 === anchor || $0 is SnappingWindow || $0.canBecomeKey || $0.canBecomeMain) && $0.contentView != nil
        }
        var backdrops: [EffectsGlassOverlay] = []
        for window in windows {
            guard let host = window.contentView else { continue }
            let overlay = EffectsGlassOverlay(frame: host.bounds)
            overlay.autoresizingMask = [.width, .height]
            host.addSubview(overlay)
            overlay.start()
            backdrops.append(overlay)
        }
        let previousResponder = anchor?.firstResponder
        defer {
            panel.orderOut(nil)
            for overlay in backdrops.reversed() {
                overlay.stop()
                overlay.removeFromSuperview()
            }
            anchor?.makeFirstResponder(previousResponder)
        }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(no)
        return NSApp.runModal(for: panel) == .OK
    }
}

private final class PlaylistClearPanel: NSPanel {
    var choices: [PlaylistClearChoiceButton] = []
    private weak var chosen: PlaylistClearChoiceButton?

    func choose(_ button: PlaylistClearChoiceButton) {
        chosen = button
        choices.forEach { $0.isChosen = $0 === button }
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76: chosen?.performClick(nil)
        case 53: cancelOperation(nil)
        case 123, 124:
            if let other = choices.first(where: { $0 !== chosen }) { makeFirstResponder(other) }
        default: super.keyDown(with: event)
        }
    }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    @objc func accept(_ sender: Any?) { NSApp.stopModal(withCode: .OK) }
    override func cancelOperation(_ sender: Any?) { NSApp.stopModal(withCode: .cancel) }
    override func performClose(_ sender: Any?) { cancelOperation(sender) }
}

private final class PlaylistClearChoiceButton: NSButton {
    var isChosen = false { didSet { needsDisplay = true } }
    override var acceptsFirstResponder: Bool { true }

    override func becomeFirstResponder() -> Bool {
        (window as? PlaylistClearPanel)?.choose(self)
        return true
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        super.mouseDown(with: event)
    }

    override func draw(_ dirtyRect: NSRect) {
        SearchPresentationStyle.choiceFill(selected: isChosen).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 3, yRadius: 3).fill()
        let text = SearchPresentationStyle.choiceTitle(title)
        let size = text.size()
        text.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2))
    }
}
