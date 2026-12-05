import Cocoa

final class ModularWindowShadows: NSObject, ColorSchemeObserver {
    private let canUpdate: () -> Bool
    private var windows: (() -> [NSWindow])?
    private var notifications: [(NotificationCenter, NSObjectProtocol)] = []
    private var groupShadows: [Set<ObjectIdentifier>: ModularGroupShadowWindow] = [:]
    private var suppressedShadows: Set<NSWindow> = []
    private var miniaturizing = Set<NSWindow>()
    private var updateScheduled = false
    var holdsPlayerGroup = false {
        didSet {
            if !holdsPlayerGroup { scheduleUpdate() }
        }
    }
    private lazy var messenger = Messenger(for: self)

    init(canUpdate: @escaping () -> Bool) {
        self.canUpdate = canUpdate
        super.init()
    }

    func start(windows: @escaping () -> [NSWindow]) {
        self.windows = windows
        let center = NotificationCenter.default
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification,
                     NSWindow.didChangeScreenNotification, NSWindow.willCloseNotification,
                     NSWindow.willMiniaturizeNotification, NSWindow.didMiniaturizeNotification,
                     NSWindow.didDeminiaturizeNotification, NSWindow.didChangeOcclusionStateNotification] {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                guard let self, let window = notification.object as? NSWindow,
                      self.windows?().contains(window) == true else { return }
                switch notification.name {
                case NSWindow.willMiniaturizeNotification:
                    self.miniaturizing.insert(window)
                    self.dismissGroupShadows()
                case NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification, NSWindow.willCloseNotification:
                    self.miniaturizing.remove(window)
                    self.scheduleUpdate()
                case NSWindow.didChangeOcclusionStateNotification:
                    // An incoming stage may cover the modules one at a time. Coverage
                    // does not change the shape or the membership of a joined group.
                    if window.occlusionState.contains(.visible) { self.scheduleUpdate() }
                default:
                    self.scheduleUpdate()
                }
            }
            notifications.append((center, token))
        }
        let workspace = NSWorkspace.shared.notificationCenter
        let token = workspace.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification,
                                          object: nil, queue: .main) { [weak self] _ in
            self?.scheduleUpdate()
        }
        notifications.append((workspace, token))
        messenger.subscribe(to: .View.changeWindowCornerRadius) { [weak self] (_: CGFloat) in
            self?.scheduleUpdate()
        }
        colorSchemesManager.registerSchemeObserver(self)
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.backgroundColor) { [weak self] _ in
            self?.scheduleUpdate()
        }
    }

    func stop() {
        windows = nil
        holdsPlayerGroup = false
        for (center, token) in notifications { center.removeObserver(token) }
        notifications.removeAll()
        messenger.unsubscribeFromAll()
        miniaturizing.removeAll()
        dismissGroupShadows()
    }

    private func dismissGroupShadows() {
        groupShadows.values.forEach { $0.dismiss() }
        groupShadows.removeAll()
        restoreNativeShadows()
    }

    private func restoreNativeShadows() {
        suppressedShadows.forEach { $0.hasShadow = true }
        suppressedShadows.removeAll()
    }

    func colorSchemeChanged() { scheduleUpdate() }

    func scheduleUpdate() {
        guard canUpdate(), windows != nil, !updateScheduled else { return }
        updateScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.updateScheduled = false
            self.update()
        }
    }

    private func update() {
        guard canUpdate(), !holdsPlayerGroup, let windows else { return }
        func isMinimized(_ window: NSWindow) -> Bool {
            window.isMiniaturized || miniaturizing.contains(window)
        }
        let visible = windows().filter {
            $0.isVisible && !isMinimized($0) && $0.parent.map(isMinimized) != true &&
                $0.isOnActiveSpace
        }
        let displayFrames = NSScreen.screens.map(\.frame)
        let frames = visible.map(\.frame)
        let groups = ModularWindowJoins.groups(for: frames) {
            WindowLayoutsManager.shareDisplay($0, $1, displayFrames: displayFrames)
        }

        var nextShadows: [Set<ObjectIdentifier>: ModularGroupShadowWindow] = [:]
        var groupedWindows: Set<NSWindow> = []
        for group in groups {
            let members = group.map { visible[$0.index] }
            let groupID = Set(members.map(ObjectIdentifier.init))
            let existing = groupShadows.removeValue(forKey: groupID)
            if !members.contains(where: { $0.occlusionState.contains(.visible) }) {
                // AppKit controls the visibility of the attached panel during a stage switch.
                nextShadows[groupID] = existing
                if existing != nil { groupedWindows.formUnion(members) }
                continue
            }
            let shadow = existing ?? ModularGroupShadowWindow()
            let shapes = zip(group, members).map { join, window in
                let visualizer = window.windowController as? VisualizerWindowController
                let radius = visualizer?.containerBox.cornerRadius ?? playerUIState.cornerRadius
                let color = visualizer?.containerBox.fillColor ?? systemColorScheme.backgroundColor
                return ModularWindowShadowShape(frame: window.frame, radius: radius,
                                                squareCorners: join.squareCorners, color: color)
            }
            shadow.present(shapes, below: members[0])
            nextShadows[groupID] = shadow
            groupedWindows.formUnion(members)
        }
        groupShadows.values.forEach { $0.dismiss() }
        groupShadows = nextShadows

        for window in suppressedShadows.subtracting(groupedWindows) { window.hasShadow = true }
        suppressedShadows.formIntersection(groupedWindows)
        for window in groupedWindows where window.hasShadow {
            window.hasShadow = false
            suppressedShadows.insert(window)
        }
    }
}

struct ModularWindowJoins {
    struct Corners: OptionSet {
        let rawValue: Int
        static let bottomLeft = Self(rawValue: 1 << 0)
        static let bottomRight = Self(rawValue: 1 << 1)
        static let topRight = Self(rawValue: 1 << 2)
        static let topLeft = Self(rawValue: 1 << 3)
    }

    struct Member {
        let index: Int
        let squareCorners: Corners
    }

    // Windows that meet on an edge form a group, even if they are only connected through another window.
    static func groups(for frames: [NSRect], shareDisplay: (NSRect, NSRect) -> Bool) -> [[Member]] {
        var neighbors = Array(repeating: [Int](), count: frames.count)
        var corners = Array(repeating: Corners(), count: frames.count)
        for i in frames.indices {
            for j in frames.indices.dropFirst(i + 1) {
                guard let join = joinedCorners(frames[i], frames[j]), shareDisplay(frames[i], frames[j]) else { continue }
                neighbors[i].append(j)
                neighbors[j].append(i)
                corners[i].formUnion(join.0)
                corners[j].formUnion(join.1)
            }
        }
        var visited = Set<Int>()
        return frames.indices.compactMap { index in
            guard !neighbors[index].isEmpty, visited.insert(index).inserted else { return nil }
            var group = [index]
            var cursor = 0
            while cursor < group.count {
                for neighbor in neighbors[group[cursor]] where visited.insert(neighbor).inserted {
                    group.append(neighbor)
                }
                cursor += 1
            }
            return group.sorted().map { Member(index: $0, squareCorners: corners[$0]) }
        }
    }

    private static func joinedCorners(_ first: NSRect, _ second: NSRect) -> (Corners, Corners)? {
        // Allow coordinate rounding, while preserving every visible gap between windows.
        let tolerance: CGFloat = 0.01
        func corners(at start: CGFloat, _ end: CGFloat, within lower: CGFloat, _ upper: CGFloat,
                     leading: Corners, trailing: Corners) -> Corners {
            var result: Corners = []
            if start >= lower - tolerance { result.insert(leading) }
            if end <= upper + tolerance { result.insert(trailing) }
            return result
        }

        let bottom = max(first.minY, second.minY), top = min(first.maxY, second.maxY)
        if top - bottom > tolerance {
            if abs(first.maxX - second.minX) <= tolerance {
                return (corners(at: first.minY, first.maxY, within: bottom, top, leading: .bottomRight, trailing: .topRight),
                        corners(at: second.minY, second.maxY, within: bottom, top, leading: .bottomLeft, trailing: .topLeft))
            }
            if abs(first.minX - second.maxX) <= tolerance {
                return (corners(at: first.minY, first.maxY, within: bottom, top, leading: .bottomLeft, trailing: .topLeft),
                        corners(at: second.minY, second.maxY, within: bottom, top, leading: .bottomRight, trailing: .topRight))
            }
        }

        let left = max(first.minX, second.minX), right = min(first.maxX, second.maxX)
        if right - left > tolerance {
            if abs(first.maxY - second.minY) <= tolerance {
                return (corners(at: first.minX, first.maxX, within: left, right, leading: .topLeft, trailing: .topRight),
                        corners(at: second.minX, second.maxX, within: left, right, leading: .bottomLeft, trailing: .bottomRight))
            }
            if abs(first.minY - second.maxY) <= tolerance {
                return (corners(at: first.minX, first.maxX, within: left, right, leading: .bottomLeft, trailing: .bottomRight),
                        corners(at: second.minX, second.maxX, within: left, right, leading: .topLeft, trailing: .topRight))
            }
        }
        return nil
    }
}

struct ModularWindowShadowShape: Equatable {
    var frame: NSRect
    let radius: CGFloat
    let squareCorners: ModularWindowJoins.Corners
    let color: NSColor
}

final class ModularGroupShadowWindow: NSPanel {
    private let shadowView = ModularGroupShadowView()

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        ignoresMouseEvents = true
        isExcludedFromWindowsMenu = true
        isReleasedWhenClosed = false
        level = .normal
        // The group keeps its outer shadow when the app loses focus. AppKit
        // moves this attached panel together with its parent during stage changes.
        hidesOnDeactivate = false
        animationBehavior = .none
        collectionBehavior = [.transient, .ignoresCycle, .fullScreenNone]
        if #available(macOS 13.0, *) { collectionBehavior.insert(.auxiliary) }
        contentView = shadowView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func present(_ shapes: [ModularWindowShadowShape], below anchor: NSWindow) {
        let bounds = shapes.reduce(NSRect.null) { $0.union($1.frame) }.insetBy(dx: -32, dy: -32)
        if frame != bounds { setFrame(bounds, display: false) }
        shadowView.shapes = shapes.map { shape in
            var localShape = shape
            localShape.frame = shape.frame.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
            return localShape
        }

        if parent !== anchor {
            parent?.removeChildWindow(self)
            anchor.addChildWindow(self, ordered: .below)
        }
    }

    func dismiss() {
        orderOut(nil)
        parent?.removeChildWindow(self)
        close()
    }
}

private final class ModularGroupShadowView: NSView {
    var shapes: [ModularWindowShadowShape] = [] {
        didSet {
            if shapes != oldValue { needsDisplay = true }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(dirtyRect)
        Self.drawGroup(shapes, in: context)
    }

    static func drawGroup(_ shapes: [ModularWindowShadowShape], in context: CGContext) {
        let outlines = shapes.map { shape -> CGPath in
            let radius = min(max(shape.radius, 0), min(shape.frame.width, shape.frame.height) / 2)
            return CGPath(roundedRect: shape.frame, cornerWidth: radius, cornerHeight: radius, transform: nil)
        }
        let corners = shapes.map(cornerRects)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -4), blur: 12,
                          color: CGColor(gray: 0, alpha: 0.32))
        // Shadow the union as a single image, so no window can cast a shadow across a join.
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        for (outline, rects) in zip(outlines, corners) {
            context.addPath(outline)
            context.fillPath()
            context.fill(rects)
        }
        context.endTransparencyLayer()
        context.restoreGState()

        // Clear the inner area. Only the outer shadow and the small fills at joined corners are visible.
        context.saveGState()
        context.setBlendMode(.clear)
        for (outline, rects) in zip(outlines, corners) {
            context.addPath(outline)
            context.fillPath()
            context.fill(rects)
        }
        context.restoreGState()

        for (index, rects) in corners.enumerated() {
            for rect in rects {
                context.saveGState()
                context.clip(to: rect)
                context.addRect(rect)
                context.addPath(outlines[index])
                context.clip(using: .evenOdd)
                context.setFillColor(shapes[index].color.cgColor)
                context.fill(rect)
                context.restoreGState()
            }
        }
    }

    private static func cornerRects(_ shape: ModularWindowShadowShape) -> [NSRect] {
        let frame = shape.frame
        let radius = min(max(shape.radius, 0), min(frame.width, frame.height) / 2)
        guard radius > 0 else { return [] }
        let origins: [(ModularWindowJoins.Corners, CGPoint)] = [
            (.bottomLeft, CGPoint(x: frame.minX, y: frame.minY)),
            (.bottomRight, CGPoint(x: frame.maxX - radius, y: frame.minY)),
            (.topRight, CGPoint(x: frame.maxX - radius, y: frame.maxY - radius)),
            (.topLeft, CGPoint(x: frame.minX, y: frame.maxY - radius))
        ]
        return origins.compactMap { corner, origin in
            shape.squareCorners.contains(corner)
                ? NSRect(origin: origin, size: NSSize(width: radius, height: radius)) : nil
        }
    }
}
