import AppKit

final class PlaylistSidebarViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate,
                                          NSTextFieldDelegate, ColorSchemeObserver, FontSchemeObserver {
    static let minimumWidth: CGFloat = 126

    static func savedWidth(for mode: String) -> CGFloat {
        let value = userDefaults.double(forKey: "playlists.sidebar.width.\(mode)")
        return value.isFinite && value >= Double(minimumWidth) ? CGFloat(value) : minimumWidth
    }

    static func saveWidth(_ width: CGFloat, for mode: String) {
        guard width.isFinite, width >= minimumWidth else { return }
        userDefaults.set(Double(width), forKey: "playlists.sidebar.width.\(mode)")
    }

    private let table = PlaylistSidebarTable()
    private let scrollView = PlaylistSidebarScrollView()
    private var editingPlaylist: PlayQueue?
    private var restoreFieldEditorAppearance: (() -> Void)?
    private var refreshingSelection = false
    private lazy var messenger = Messenger(for: self)

    var onSelection: (() -> Void)?
    var onChapters: (() -> Void)?

    private lazy var chaptersButton = NSButton(title: "Chapters", target: self, action: #selector(showChapters))

    override func loadView() {
        let column = NSTableColumn(identifier: .init("PlaylistName"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.style = .plain
        table.intercellSpacing = .zero
        table.rowHeight = 29
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.allowsEmptySelection = true
        table.delegate = self
        table.dataSource = self
        table.target = self
        table.action = #selector(playlistClicked)
        table.doubleAction = #selector(renamePlaylist)
        table.registerForDraggedTypes([.data, .fileURL, .playlistSidebarRow])
        table.setDraggingSourceOperationMask(.move, forLocal: true)
        table.playlistMenu = { [weak self] row in self?.makeMenu(forRow: row) }
        scrollView.emptyAreaMenu = { [weak self] in self?.makeMenu(forRow: -1) }
        scrollView.registerForDraggedTypes([.fileURL])
        scrollView.importPlaylists = { [weak self] files in self?.importDroppedPlaylists(files) ?? false }

        scrollView.documentView = table
        scrollView.scrollerStyle = .legacy
        let scroller = PrettyVerticalScroller(frame: NSRect(x: 0, y: 0, width: 15, height: 100))
        scroller.scrollView = scrollView
        scroller.clipView = scrollView.contentView
        scroller.contentView = table
        scrollView.verticalScroller = scroller
        scroller.scrollerStyle = .overlay
        scroller.registerColorSchemeObserver()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        chaptersButton.isHidden = true
        chaptersButton.bezelStyle = .inline
        let stack = NSStackView(views: [scrollView, chaptersButton])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        stack.detachesHiddenViews = true
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 0, bottom: 4, right: 4)
        scrollView.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -4).isActive = true
        view = stack
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        colorSchemesManager.registerSchemeObserver(self)
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.backgroundColor) { [weak self] _ in
            self?.updateBackground()
        }
        colorSchemesManager.registerPropertyObserver(self, forProperty: \.activeControlColor) { [weak self] _ in
            guard let table = self?.table, table.selectedRow >= 0 else { return }
            table.rowView(atRow: table.selectedRow, makeIfNecessary: false)?.needsDisplay = true
        }
        fontSchemesManager.registerObserver(self)
        messenger.subscribe(to: .PlayQueue.specialPlaylistChanged, handler: reloadPlaylists)
        messenger.subscribe(to: .PlayQueue.specialPlaylistOpened, handler: reloadPlaylists)
        colorSchemeChanged()
    }

    func showChaptersButton(_ shown: Bool) {
        _ = view
        chaptersButton.isHidden = !shown
    }

    @objc private func showChapters() {
        onChapters?()
    }

    func reloadPlaylists() {
        _ = view
        refreshingSelection = true
        table.reloadData()
        if let row = playlistCatalog.sidebarPlaylists.firstIndex(where: { $0 === playlistCatalog.sidebarSelection }) {
            table.selectRow(row)
            table.scrollRowToVisible(row)
        } else {
            table.deselectAll(nil)
        }
        refreshingSelection = false
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        playlistCatalog.sidebarPlaylists.count
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        PlaylistSidebarRowView()
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let playlist = playlist(at: row) else { return nil }
        let field = NSTextField(labelWithString: playlist.playlistName)
        field.font = systemFontScheme.normalFont
        field.textColor = systemColorScheme.primaryTextColor
        field.lineBreakMode = .byTruncatingTail
        field.toolTip = playlist.playlistName
        field.delegate = self
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let iconName: String
        switch playlist.kind {
        case .favorites: iconName = "heart"
        case .bookmarks: iconName = "bookmark"
        default: iconName = playlist.playlistID == PlaylistCatalog.playQueueID ? "pin" : "list.bullet"
        }
        let icon = NSImageView(image: NSImage(systemSymbolName: iconName, accessibilityDescription: nil) ?? NSImage())
        icon.contentTintColor = systemColorScheme.secondaryTextColor
        icon.imageScaling = .scaleProportionallyDown

        let cell = NSTableCellView()
        cell.addSubview(icon)
        cell.addSubview(field)
        cell.textField = field
        field.translatesAutoresizingMaskIntoConstraints = false
        icon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
            icon.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 13),
            icon.heightAnchor.constraint(equalToConstant: 13),
            field.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 7),
            field.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            field.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !refreshingSelection, let playlist = playlist(at: table.selectedRow),
              playlist !== playlistCatalog.selected else { return }
        playlistCatalog.select(playlist)
        onSelection?()
    }

    @objc private func playlistClicked() {
        if let playlist = playlist(at: table.clickedRow), playlist === playlistCatalog.sidebarSelection {
            if playlist !== playlistCatalog.selected { playlistCatalog.select(playlist) }
            onSelection?()
        }
    }

    @objc private func renamePlaylist() {
        let row = table.clickedRow
        guard row > 0, let playlist = playlist(at: row), !playlist.isSpecial,
              let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? NSTableCellView,
              let field = cell.textField else { return }

        editingPlaylist = playlist
        field.backgroundColor = systemColorScheme.backgroundColor
        field.drawsBackground = true
        field.isEditable = true
        field.selectText(nil)

        if let editor = field.currentEditor() as? NSTextView {
            let selection = editor.selectedTextAttributes
            let insertionPoint = editor.insertionPointColor
            let background = editor.backgroundColor
            let drawsBackground = editor.drawsBackground
            restoreFieldEditorAppearance = { [weak editor] in
                editor?.selectedTextAttributes = selection
                editor?.insertionPointColor = insertionPoint
                editor?.backgroundColor = background
                editor?.drawsBackground = drawsBackground
            }
            editor.backgroundColor = systemColorScheme.backgroundColor
            editor.drawsBackground = true
            editor.selectedTextAttributes = [
                .backgroundColor: systemColorScheme.textSelectionColor,
                .foregroundColor: systemColorScheme.primarySelectedTextColor
            ]
            editor.insertionPointColor = systemColorScheme.primaryTextColor
        }
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        guard let field = notification.object as? NSTextField, let playlist = editingPlaylist else { return }
        restoreFieldEditorAppearance?()
        restoreFieldEditorAppearance = nil
        editingPlaylist = nil
        let movement = notification.userInfo?["NSTextMovement"] as? Int
        let newName = field.stringValue
        if movement != NSTextMovement.cancel.rawValue, !newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            playlist.playlistName = newName
        }
        field.stringValue = playlist.playlistName
        field.toolTip = playlist.playlistName
        field.isEditable = false
        field.drawsBackground = false
        DispatchQueue.main.async { [weak self] in
            guard let self, playlist === playlistCatalog.selected else { return }
            self.onSelection?()
        }
    }

    private func playlist(at row: Int) -> PlayQueue? {
        let playlists = playlistCatalog.sidebarPlaylists
        return playlists.indices.contains(row) ? playlists[row] : nil
    }

    private func updateBackground() {
        let color = systemColorScheme.backgroundColor
        table.setBackgroundColor(color)
        scrollView.backgroundColor = color
        scrollView.contentView.backgroundColor = color
        view.wantsLayer = true
        view.layer?.backgroundColor = color.cgColor
    }

    func colorSchemeChanged() {
        updateBackground()
        reloadPlaylists()
    }

    func fontSchemeChanged() {
        reloadPlaylists()
    }

    override func destroy() {
        messenger.unsubscribeFromAll()
        super.destroy()
    }

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> (any NSPasteboardWriting)? {
        guard row > 0, let playlist = playlist(at: row), !playlist.isSpecial else { return nil }
        let item = NSPasteboardItem()
        item.setString(playlist.playlistID.uuidString, forType: .playlistSidebarRow)
        return item
    }

    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo,
                   proposedRow row: Int, proposedDropOperation operation: NSTableView.DropOperation) -> NSDragOperation {
        if let id = draggedPlaylistID(info) {
            let pinnedCount = playlistCatalog.visiblePinnedPlaylists.count
            let insertion = max(pinnedCount, row)
            guard let source = playlistCatalog.sidebarPlaylists.firstIndex(where: { $0.playlistID == id }),
                  source >= pinnedCount, insertion != source, insertion != source + 1 else { return [] }
            tableView.setDropRow(insertion, dropOperation: .above)
            return .move
        }
        if let destination = playlist(at: row) {
            let operation = SpecialPlaylistDragDrop.operation(info, to: destination)
            if !operation.isEmpty {
                tableView.setDropRow(row, dropOperation: .on)
                return operation
            }
            if destination.kind == .favorites, info.draggingSource as? NSTableView == nil,
               (info.urls ?? []).contains(where: { $0.isDirectory || $0.isSupportedAudioFile }) {
                tableView.setDropRow(row, dropOperation: .on)
                return .copy
            }
            if destination.isSpecial { return [] }
        }
        if !info.playlistImportURLs.isEmpty {
            tableView.setDropRow(playlistCatalog.sidebarPlaylists.count, dropOperation: .above)
            return .copy
        }
        guard let target = dropTarget(info, row: row) else { return [] }
        tableView.setDropRow(row, dropOperation: .on)
        return target.move ? .move : .copy
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo,
                   row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
        if let id = draggedPlaylistID(info) {
            let regularRow = row - playlistCatalog.visiblePinnedPlaylists.count + 1
            guard playlistCatalog.movePlaylist(id, before: regularRow) else { return false }
            reloadPlaylists()
            return true
        }
        if let destination = playlist(at: row) {
            if SpecialPlaylistDragDrop.accept(info, to: destination) {
                TableDragDropContext.reset()
                return true
            }
            if destination.kind == .favorites, info.draggingSource as? NSTableView == nil,
               let urls = info.urls, urls.contains(where: { $0.isDirectory || $0.isSupportedAudioFile }) {
                playlistCatalog.addFavoriteFiles(urls)
                return true
            }
            if destination.isSpecial { return false }
        }
        let files = info.playlistImportURLs
        if !files.isEmpty { return importDroppedPlaylists(files) }

        defer { TableDragDropContext.reset() }
        guard let target = dropTarget(info, row: row) else { return false }
        let result = playlistCatalog.transfer(target.tracks, from: target.source, to: target.destination, move: target.move)
        if result && target.move {
            Messenger.publish(.PlayQueue.refresh, payload: PlayQueueView.allCases)
            Messenger.publish(.PlayQueue.updateSummary)
        }
        return result
    }

    private func draggedPlaylistID(_ info: NSDraggingInfo) -> UUID? {
        guard let source = info.draggingSource as? NSTableView, source === table,
              let value = info.draggingPasteboard.string(forType: .playlistSidebarRow) else { return nil }
        return UUID(uuidString: value)
    }

    private func importDroppedPlaylists(_ files: [URL]) -> Bool {
        let imports = files.map { file in
            let name = file.isDirectory ? file.lastPathComponent : file.nameWithoutExtension
            return (playlistCatalog.create(named: name), file)
        }
        guard let last = imports.last else { return false }
        selectNewPlaylist(last.0)
        for (playlist, file) in imports {
            playlist.loadTracks(from: [file], params: .defaultParams)
        }
        return true
    }

    private func dropTarget(_ info: NSDraggingInfo, row: Int)
        -> (source: PlayQueue, destination: PlayQueue, tracks: [Track], move: Bool)? {
        guard let source = TableDragDropContext.sourcePlaylist, source === playlistCatalog.selected,
              let sourceTable = info.draggingSource as? NSTableView, sourceTable === TableDragDropContext.sourceTable,
              let destination = playlist(at: row), destination !== source, !destination.isSpecial, !source.isSpecial,
              let tracks = TableDragDropContext.data as? [Track], !tracks.isEmpty,
              !source.isBeingModified, !destination.isBeingModified, !player.isInGaplessPlaybackMode else { return nil }
        return (source, destination, tracks, NSEvent.modifierFlags.contains(.command))
    }
}

extension PlaylistSidebarViewController {
    private func makeMenu(forRow row: Int) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        if let playlist = playlist(at: row) {
            let hasItems: Bool
            if playlist.isSpecial {
                addItem("Hide", #selector(hideSpecialPlaylist(_:)), to: menu, playlist: playlist)
                hasItems = !playlistCatalog.specialPlaylistItems(in: playlist).isEmpty
            } else {
                addItem("Delete playlist", #selector(deletePlaylist(_:)), to: menu, playlist: playlist,
                        enabled: row > 0 && !playlist.isBeingModified)
                hasItems = playlist.isNonEmpty
            }
            addItem("Export playlist to file", #selector(exportPlaylist(_:)), to: menu, playlist: playlist,
                    enabled: !playlist.isBeingModified)
            addItem("Export audiofiles to folder", #selector(exportAudio(_:)), to: menu, playlist: playlist,
                    enabled: hasItems && !playlist.isBeingModified)
        } else {
            addItem("New playlist", #selector(createPlaylist), to: menu)
            addItem("Playlist from file or folder", #selector(importPlaylist), to: menu)
        }
        return menu
    }

    private func addItem(_ title: String, _ action: Selector, to menu: NSMenu,
                         playlist: PlayQueue? = nil, enabled: Bool = true) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = playlist
        item.isEnabled = enabled
        menu.addItem(item)
    }

    @objc private func createPlaylist() {
        selectNewPlaylist(playlistCatalog.create())
    }

    @objc private func importPlaylist() {
        let dialog = DialogsAndAlerts.openFilesAndFoldersDialog
        guard dialog.runModal() == .OK, let first = dialog.urls.first else { return }
        let name = dialog.urls.count == 1
            ? (first.isDirectory ? first : first.deletingPathExtension()).lastPathComponent
            : "New playlist"
        let playlist = playlistCatalog.create(named: name)
        selectNewPlaylist(playlist)
        playlist.loadTracks(from: dialog.urls, params: .defaultParams)
    }

    private func selectNewPlaylist(_ playlist: PlayQueue) {
        playlistCatalog.select(playlist)
        reloadPlaylists()
        onSelection?()
    }

    @objc private func deletePlaylist(_ sender: NSMenuItem) {
        guard let playlist = sender.representedObject as? PlayQueue else { return }
        playlistCatalog.delete(playlist)
        reloadPlaylists()
        onSelection?()
    }

    @objc private func hideSpecialPlaylist(_ sender: NSMenuItem) {
        guard let playlist = sender.representedObject as? PlayQueue else { return }
        switch playlist.kind {
        case .favorites: preferences.viewPreferences.showFavoritesPlaylist = false
        case .bookmarks: preferences.viewPreferences.showBookmarksPlaylist = false
        default: return
        }
        Messenger.publish(.PlayQueue.specialPlaylistChanged)
    }

    @objc private func exportPlaylist(_ sender: NSMenuItem) {
        guard let playlist = sender.representedObject as? PlayQueue else { return }
        let dialog = DialogsAndAlerts.savePlaylistDialog
        dialog.nameFieldStringValue = playlist.playlistName
        guard dialog.runModal() == .OK, let file = dialog.url else { return }
        if playlist.isSpecial {
            let items = playlistCatalog.specialPlaylistItems(in: playlist)
            playlistCatalog.tracksForExport(in: items) { tracks in
                DispatchQueue.global(qos: .userInitiated).async {
                    PlaylistIO.savePlaylist(tracks: tracks, toFile: file)
                }
            }
        } else {
            playlist.exportToFile(file)
        }
    }

    @objc private func exportAudio(_ sender: NSMenuItem) {
        guard let playlist = sender.representedObject as? PlayQueue else { return }
        let dialog = NSOpenPanel()
        dialog.canChooseDirectories = true
        dialog.canChooseFiles = false
        dialog.canCreateDirectories = true
        dialog.prompt = "Export"
        guard dialog.runModal() == .OK, let folder = dialog.url else { return }

        if playlist.isSpecial {
            let items = playlistCatalog.specialPlaylistItems(in: playlist)
            playlistCatalog.tracksForExport(in: items) { tracks in
                var exported: Set<URL> = []
                Self.copyAudioFiles(tracks.map(\.file).filter { exported.insert($0).inserted }, to: folder)
            }
        } else {
            Self.copyAudioFiles(playlist.tracks.map(\.file), to: folder)
        }
    }

    private static func copyAudioFiles(_ files: [URL], to folder: URL) {
        DispatchQueue.global(qos: .userInitiated).async {
            let manager = FileManager.default
            var failures: [String] = []
            for file in files {
                let base = file.deletingPathExtension().lastPathComponent
                var destination = folder.appendingPathComponent(file.lastPathComponent)
                var suffix = 2
                while manager.fileExists(atPath: destination.path) {
                    destination = folder.appendingPathComponent("\(base) \(suffix)")
                    if !file.pathExtension.isEmpty {
                        destination.appendPathExtension(file.pathExtension)
                    }
                    suffix += 1
                }
                do {
                    try manager.copyItem(at: file, to: destination)
                } catch {
                    failures.append("\(file.lastPathComponent) — \(error.localizedDescription)")
                }
            }
            if !failures.isEmpty {
                let details = failures.joined(separator: "\n")
                DispatchQueue.main.async {
                    NSAlert.showError(withTitle: "Some audio files could not be exported", andText: details)
                }
            }
        }
    }
}


private final class PlaylistSidebarRowView: NSTableRowView {
    override var interiorBackgroundStyle: NSView.BackgroundStyle { .normal }

    override func drawSelection(in dirtyRect: NSRect) {
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 4, yRadius: 4)
        outline.lineWidth = 1
        systemColorScheme.activeControlColor.setStroke()
        outline.stroke()
    }
}

final class PlaylistSidebarTable: NSTableView {
    var playlistMenu: ((Int) -> NSMenu?)?

    override func menu(for event: NSEvent) -> NSMenu? {
        playlistMenu?(row(at: convert(event.locationInWindow, from: nil)))
    }
}

private final class PlaylistSidebarScrollView: NSScrollView {
    var emptyAreaMenu: (() -> NSMenu?)?
    var importPlaylists: (([URL]) -> Bool)?

    override func menu(for event: NSEvent) -> NSMenu? {
        emptyAreaMenu?()
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        sender.playlistImportURLs.isEmpty ? [] : .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        draggingEntered(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        importPlaylists?(sender.playlistImportURLs) ?? false
    }
}

private extension NSPasteboard.PasteboardType {
    static let playlistSidebarRow = Self("com.faural.playlist-sidebar-row")
}

private extension NSDraggingInfo {
    var playlistImportURLs: [URL] {
        guard draggingSource == nil else { return [] }
        return (urls ?? []).filter { file in
            file.isFileURL && (file.resolvedURL.isDirectory || ["m3u", "m3u8"].contains(file.lowerCasedExtension))
        }
    }
}
