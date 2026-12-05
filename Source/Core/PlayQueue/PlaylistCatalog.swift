import Foundation
import OrderedCollections

final class PlaylistCatalog: TrackInitComponent {
    struct LastTrack: Codable {
        let playlistID: UUID
        let file: URL
    }

    static let playQueueID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))

    private let startupPlaylists: [PlaylistPersistentState]
    private let startupLastTrack: LastTrack?
    private let lastTrackLock = NSLock()
    private var lastTrack: LastTrack?
    private lazy var messenger = Messenger(for: self)

    lazy var favoritesPlaylist = PlayQueue(persistentState: nil, id: UUID(), name: "Favorites", kind: .favorites)
    lazy var bookmarksPlaylist = PlayQueue(persistentState: nil, id: UUID(), name: "Bookmarks", kind: .bookmarks)
    private(set) var playlists: [PlayQueue]
    private(set) var selected: PlayQueue
    var cutTracks: [Track] = [] { didSet { pendingSpecialCut = nil } }
    private var pendingSpecialCut: UUID?
    var canInsertCutTracks: Bool { pendingSpecialCut == nil && !cutTracks.isEmpty }

    var visiblePinnedPlaylists: [PlayQueue] {
        var pinned = [playlists[0]]
        if preferences.viewPreferences.showFavoritesPlaylist { pinned.append(favoritesPlaylist) }
        if preferences.viewPreferences.showBookmarksPlaylist { pinned.append(bookmarksPlaylist) }
        return pinned
    }

    var sidebarPlaylists: [PlayQueue] { visiblePinnedPlaylists + playlists.dropFirst() }
    var sidebarSelection: PlayQueue { selected.kind == .favoriteFolder ? favoritesPlaylist : selected }

    init(persistentState: PlaylistsPersistentState?, defaultQueue: PlayQueue) {
        let saved = persistentState?.playlists ?? []
        startupPlaylists = saved
        startupLastTrack = persistentState?.lastTrack
        lastTrack = startupLastTrack

        var ids: Set<UUID> = [defaultQueue.playlistID]
        let others = saved.map { state in
            let id = state.id ?? UUID()
            let uniqueID = ids.insert(id).inserted ? id : UUID()
            ids.insert(uniqueID)
            return PlayQueue(persistentState: nil, id: uniqueID, name: state.name ?? "New playlist")
        }
        playlists = [defaultQueue] + others
        let restoreSelection = preferences.playQueuePreferences.playQueueOnStartup == .rememberFromLastAppLaunch
        let selectedID = restoreSelection ? (persistentState?.lastTrack?.playlistID ?? persistentState?.selectedPlaylistID) : defaultQueue.playlistID
        selected = playlists.first { $0.playlistID == selectedID } ?? defaultQueue
        for notification in [Notification.Name.Favorites.itemAdded, .Favorites.itemsRemoved,
                             .Bookmarks.added, .Bookmarks.removed, .Bookmarks.renamed] {
            messenger.subscribeAsync(to: notification) { [weak self] in
                self?.specialPlaylistsChanged()
            }
        }
    }

    func contains(_ playlist: PlayQueue) -> Bool {
        if playlist === selected || playlist === playbackQueue { return true }
        switch playlist.kind {
        case .favorites: return playlist === favoritesPlaylist
        case .bookmarks: return playlist === bookmarksPlaylist
        case .regular: return playlists.contains { $0 === playlist }
        case .favoriteFolder: return false
        }
    }

    var hasSearchableTracks: Bool {
        let settings = preferences.playQueuePreferences
        return selected.isNonEmpty || playlists.contains { $0.isNonEmpty }
            || (settings.searchInFavorites && favorites.numberOfFavoriteTracks > 0)
            || (settings.searchInBookmarks && bookmarks.count > 0)
    }

    func playlistsForSearch(in scope: SearchPlaylistScope, includeFavorites: Bool, includeBookmarks: Bool) -> [PlayQueue] {
        guard scope == .everywhere else { return [selected] }

        var candidates = [playlists[0]]
        if includeFavorites {
            refreshSpecialPlaylist(favoritesPlaylist)
            candidates.append(favoritesPlaylist)
            if selected.kind == .favoriteFolder { candidates.append(selected) }
        }
        if includeBookmarks {
            refreshSpecialPlaylist(bookmarksPlaylist)
            candidates.append(bookmarksPlaylist)
        }
        candidates.append(contentsOf: playlists.dropFirst())
        return candidates
    }

    func select(_ playlist: PlayQueue) {
        selected = playlist
        refreshSpecialPlaylist(playlist)
    }

    func refreshSpecialPlaylist(_ playlist: PlayQueue) {
        switch playlist.kind {
        case .favorites:
            playlist.replaceFavorites(favorites.playlistFavorites.compactMap { ($0 as? FavoriteTrack)?.track })
        case .bookmarks:
            playlist.replaceBookmarks(Array(bookmarks.allBookmarks.reversed()))
        default:
            break
        }
    }

    func playFavorite(_ favorite: Favorite, params: PlaybackParams = .defaultParams) {
        if let favorite = favorite as? FavoriteTrack {
            let playlist = favoritesPlaylist
            openSpecialPlaylist(playlist)
            guard let index = playlist.indexOfTrack(favorite.track) else { return }
            playbackOrch.playTrack(atIndex: index, in: playlist, params: params)
        } else if let favorite = favorite as? FavoriteFolder {
            let playlist = PlayQueue(persistentState: nil, id: UUID(), name: "Favorites", kind: .favoriteFolder)
            playlist.favoriteFolder = favorite
            openSpecialPlaylist(playlist)
            playlist.onFavoriteFolderLoaded = { [weak self, weak playlist] in
                guard let self, let playlist, self.selected === playlist else { return }
                Messenger.publish(.PlayQueue.specialPlaylistChanged)
                if playlist.isNonEmpty {
                    playbackOrch.playTrack(atIndex: 0, in: playlist, params: params)
                }
            }
            playlist.loadFavoriteFolder(favorite)
        }
    }

    func playBookmark(_ bookmark: Bookmark) {
        let playlist = bookmarksPlaylist
        openSpecialPlaylist(playlist)
        guard let index = playlist.indexOfSequenceKey(bookmark.queueKey) else { return }
        playbackOrch.playTrack(atIndex: index, in: playlist)
    }

    func openSpecialPlaylist(_ playlist: PlayQueue) {
        select(playlist)
        switch appModeManager.currentMode {
        case .modular:
            windowLayoutsManager.showWindow(withId: .playQueue)
            appDelegate.playQueueMenuRootItem.enable()
        case .unified, .compact:
            Messenger.publish(.View.togglePlayQueue)
        default:
            break
        }
        Messenger.publish(.PlayQueue.specialPlaylistOpened)
    }

    func create(named name: String = "New playlist") -> PlayQueue {
        let playlist = PlayQueue(persistentState: nil, id: UUID(), name: name)
        playlists.append(playlist)
        return playlist
    }

    @discardableResult
    func movePlaylist(_ id: UUID, before row: Int) -> Bool {
        guard id != Self.playQueueID, (1...playlists.count).contains(row),
              let source = playlists.firstIndex(where: { $0.playlistID == id }) else { return false }
        let destination = row > source ? row - 1 : row
        guard source != destination else { return false }
        playlists.removeAndInsertItem(source, destination)
        return true
    }

    func delete(_ playlist: PlayQueue) {
        guard playlist.playlistID != Self.playQueueID, !playlist.isSpecial, !playlist.isBeingModified else { return }
        if playlist === playbackQueue {
            _ = playbackOrch.stop()
            player.sourceQueue = playlists[0]
            player.sourceQueue.setRepeatAndShuffleModes(repeatMode: playlist.repeatMode, shuffleMode: playlist.shuffleMode)
        }
        playlists.removeAll { $0 === playlist }
        if selected === playlist {
            selected = playlists[0]
        }
        lastTrackLock.lock()
        if lastTrack?.playlistID == playlist.playlistID {
            lastTrack = nil
        }
        lastTrackLock.unlock()
    }

    @discardableResult
    func transfer(_ tracks: [Track], from source: PlayQueue, to destination: PlayQueue, move: Bool) -> Bool {
        guard source !== destination, !source.isSpecial, !destination.isSpecial,
              !source.isBeingModified, !destination.isBeingModified,
              !player.isInGaplessPlaybackMode else { return false }

        let existingTracks = tracks.filter { source.hasTrack($0) }
        guard !existingTracks.isEmpty else { return false }

        destination.addTracks(existingTracks)
        if move {
            let moved = existingTracks.filter { destination.hasTrack($0) }
            let indices = IndexSet(moved.compactMap { source.indexOfTrack($0) })
            _ = source.removeTracks(at: indices)

            lastTrackLock.lock()
            if let lastTrack, lastTrack.playlistID == source.playlistID,
               moved.contains(where: { $0.file == lastTrack.file }) {
                self.lastTrack = LastTrack(playlistID: destination.playlistID, file: lastTrack.file)
            }
            lastTrackLock.unlock()
        }
        return true
    }

    func recordPlayback(of track: Track, in playlist: PlayQueue) {
        guard !playlist.isSpecial else { return }
        lastTrackLock.lock()
        lastTrack = LastTrack(playlistID: playlist.playlistID, file: track.file)
        lastTrackLock.unlock()
    }

    var startupSelection: Int? {
        guard let lastTrack = startupLastTrack,
              selected.playlistID == lastTrack.playlistID else { return nil }
        return selected.indexOfTrack(forFile: lastTrack.file.resolvedURL)
    }

    var persistentState: PlaylistsPersistentState {
        lastTrackLock.lock()
        let savedLastTrack = lastTrack
        lastTrackLock.unlock()
        return PlaylistsPersistentState(
            playlists: playlists.dropFirst().map { playlist in
                let state = playlist.persistentState
                return PlaylistPersistentState(name: playlist.playlistName, tracks: state.tracks, dateCreated: nil,
                                               id: playlist.playlistID, cueSheetMetadata: state.cueSheetMetadata)
            },
            selectedPlaylistID: selected.playlistID, lastTrack: savedLastTrack)
    }

    var urlsForTrackInit: [URL] {
        startupPlaylists.flatMap { $0.tracks ?? [] }
    }

    func preInitialize() {}

    func initialize(withTracks tracks: OrderedDictionary<URL, Track>) {
        for (playlist, state) in zip(playlists.dropFirst(), startupPlaylists) {
            let orderedTracks = (state.tracks ?? []).compactMap { file -> Track? in
                guard let track = tracks[file.resolvedURL] else { return nil }
                if track.cueSheetMetadata == nil, let metadata = state.cueSheetMetadata?[file] {
                    track.metadata.cueSheetMetadata = metadata
                }
                return track
            }
            playlist.doAddTracks(orderedTracks)
        }
    }
}

enum SpecialPlaylistItem {
    enum ID: Hashable {
        case track(URL), folder(URL), bookmark(URL)
    }

    case favorite(FavoriteTrack)
    case folder(FavoriteFolder)
    case bookmark(Bookmark)
    case track(Track)

    var id: ID {
        switch self {
        case .favorite(let favorite): return .track(favorite.track.file)
        case .folder(let folder): return .folder(folder.folder)
        case .bookmark(let bookmark): return .bookmark(bookmark.queueKey)
        case .track(let track): return .track(track.file)
        }
    }

    var track: Track? {
        switch self {
        case .favorite(let favorite): return favorite.track
        case .folder: return nil
        case .bookmark(let bookmark): return bookmark.track
        case .track(let track): return track
        }
    }

    var favorite: Favorite? {
        switch self {
        case .favorite(let favorite): return favorite
        case .folder(let folder): return folder
        default: return nil
        }
    }

    var sequenceKey: URL? {
        if case .bookmark(let bookmark) = self { return bookmark.queueKey }
        return track?.file
    }
}

extension PlaylistCatalog {
    func specialPlaylistItems(in playlist: PlayQueue) -> [SpecialPlaylistItem] {
        switch playlist.kind {
        case .favorites:
            return favorites.playlistFavorites.compactMap {
                if let track = $0 as? FavoriteTrack { return .favorite(track) }
                if let folder = $0 as? FavoriteFolder { return .folder(folder) }
                return nil
            }
        case .bookmarks:
            return bookmarks.allBookmarks.reversed().map(SpecialPlaylistItem.bookmark)
        case .favoriteFolder:
            return playlist.tracks.map(SpecialPlaylistItem.track)
        case .regular:
            return []
        }
    }

    func specialPlaylistsChanged() {
        refreshSpecialPlaylist(selected)
        if playbackQueue !== selected { refreshSpecialPlaylist(playbackQueue) }
        Messenger.publish(.PlayQueue.specialPlaylistChanged)
    }

    func reorderSpecialPlaylist(_ playlist: PlayQueue, items: [SpecialPlaylistItem]) {
        switch playlist.kind {
        case .favorites:
            favorites.setPlaylistOrder(items.compactMap(\.favorite))
        case .bookmarks:
            bookmarks.setPlaylistOrder(items.compactMap {
                if case .bookmark(let bookmark) = $0 { return bookmark }
                return nil
            })
        default:
            return
        }
        specialPlaylistsChanged()
    }

    func removeSpecialItems(_ items: [SpecialPlaylistItem], from playlist: PlayQueue) {
        guard !player.isInGaplessPlaybackMode else { return }

        let ids = Set(items.map(\.id))
        let current = playlist.currentTrackIndex.flatMap(playlist.sequenceKey(at:))
        if playlist === playbackQueue, let current, items.contains(where: { $0.sequenceKey == current }) {
            _ = playbackOrch.stop()
        }

        switch playlist.kind {
        case .favorites:
            favorites.removePlaylistFavorites(items.compactMap(\.favorite))
        case .bookmarks:
            let indices = bookmarks.allBookmarks.enumerated().compactMap { index, bookmark in
                ids.contains(.bookmark(bookmark.queueKey)) ? index : nil
            }
            if !indices.isEmpty { bookmarks.deleteBookmarks(atIndices: IndexSet(indices)) }
        default:
            return
        }
        specialPlaylistsChanged()
    }

    func copySpecialItems(_ items: [SpecialPlaylistItem], from source: PlayQueue, to destination: PlayQueue, move: Bool, atPosition: Int? = nil) {
        guard !destination.isSpecial, !destination.isBeingModified, !player.isInGaplessPlaybackMode else { return }
        resolveTracks(in: items, includeSubdirectories: !preferences.playQueuePreferences.playParentFolder) { [weak self] resolved in
            guard let self, self.playlists.contains(where: { $0 === destination }),
                  !destination.isBeingModified, !player.isInGaplessPlaybackMode else { return }

            let entries = move ? self.currentEntries(in: resolved, from: source) : resolved
            let added = destination.addTracks(self.uniqueTracks(entries.flatMap(\.tracks)))
            if let atPosition, !added.isEmpty {
                _ = destination.moveTracks(from: added, to: min(max(0, atPosition), destination.size))
            }
            if move {
                let moved = entries.filter { !$0.tracks.isEmpty && $0.tracks.allSatisfy { destination.hasTrack($0) } }
                if !moved.isEmpty { self.removeSpecialItems(moved.map(\.item), from: source) }
            }
        }
    }

    func cutSpecialItems(_ items: [SpecialPlaylistItem], from playlist: PlayQueue) {
        guard playlist.kind != .favoriteFolder, !player.isInGaplessPlaybackMode else { return }
        let cut = UUID()
        pendingSpecialCut = cut
        resolveTracks(in: items, includeSubdirectories: !preferences.playQueuePreferences.playParentFolder) { [weak self] resolved in
            guard let self, self.pendingSpecialCut == cut else { return }
            self.pendingSpecialCut = nil
            guard !player.isInGaplessPlaybackMode else { return }
            let entries = self.currentEntries(in: resolved, from: playlist).filter { !$0.tracks.isEmpty }
            guard !entries.isEmpty else { return }
            self.cutTracks = self.uniqueTracks(entries.flatMap(\.tracks))
            self.removeSpecialItems(entries.map(\.item), from: playlist)
        }
    }

    func tracksForExport(in items: [SpecialPlaylistItem], completion: @escaping ([Track]) -> Void) {
        resolveTracks(in: items) { completion($0.flatMap(\.tracks)) }
    }

    func addFavoriteTracks(_ tracks: [Track], at position: Int? = nil) {
        let previous = specialPlaylistItems(in: favoritesPlaylist)
        let known = Set(previous.map(\.id))
        for track in tracks where !known.contains(.track(track.file)) { favorites.addFavorite(track: track) }
        finishFavoriteImport(previous: previous, at: position)
    }

    func addFavoriteFiles(_ files: [URL], at position: Int? = nil) {
        let previous = specialPlaylistItems(in: favoritesPlaylist)
        for folder in files where folder.isDirectory { favorites.addFavorite(folder: folder) }
        let audioFiles = files.filter { !$0.isDirectory && $0.isSupportedAudioFile }
        guard !audioFiles.isEmpty else {
            finishFavoriteImport(previous: previous, at: position)
            return
        }
        let loader = FavoriteFolderTrackCollector { [weak self] tracks in
            guard let self else { return }
            for track in tracks { favorites.addFavorite(track: track) }
            self.finishFavoriteImport(previous: previous, at: position)
        }
        loader.loadTracks(from: audioFiles, atPosition: nil)
    }

    private func finishFavoriteImport(previous: [SpecialPlaylistItem], at position: Int?) {
        let current = specialPlaylistItems(in: favoritesPlaylist)
        let known = Set(previous.map(\.id))
        let added = current.filter { !known.contains($0.id) }
        var ordered = current.filter { known.contains($0.id) }
        ordered.insert(contentsOf: added, at: min(max(0, position ?? ordered.count), ordered.count))
        reorderSpecialPlaylist(favoritesPlaylist, items: ordered)
    }

    private typealias ResolvedItem = (item: SpecialPlaylistItem, tracks: [Track])

    private func currentEntries(in resolved: [ResolvedItem], from playlist: PlayQueue) -> [ResolvedItem] {
        let current = Dictionary(uniqueKeysWithValues: specialPlaylistItems(in: playlist).map { ($0.id, $0) })
        return resolved.filter { entry in
            guard let item = current[entry.item.id] else { return false }
            if let favorite = entry.item.favorite { return item.favorite === favorite }
            return true
        }
    }

    private func uniqueTracks(_ tracks: [Track]) -> [Track] {
        var seen: Set<URL> = []
        return tracks.filter { seen.insert($0.file).inserted }
    }

    private func resolveTracks(in items: [SpecialPlaylistItem], includeSubdirectories: Bool = true, completion: @escaping ([ResolvedItem]) -> Void) {
        var resolved: [ResolvedItem] = items.map { ($0, $0.track.map { [$0] } ?? []) }
        let folders = items.enumerated().compactMap { index, item -> (Int, URL)? in
            if case .folder(let folder) = item { return (index, folder.folder) }
            return nil
        }
        func loadFolder(_ offset: Int) {
            guard folders.indices.contains(offset) else {
                completion(resolved)
                return
            }
            let (index, url) = folders[offset]
            let loader = FavoriteFolderTrackCollector { tracks in
                resolved[index].tracks = tracks
                loadFolder(offset + 1)
            }
            let files = includeSubdirectories ? [url]
                : (url.children ?? []).filter { !$0.isDirectory && $0.isSupportedAudioFile }.sorted { $0.path < $1.path }
            if files.isEmpty {
                loadFolder(offset + 1)
            } else {
                loader.loadTracks(from: files, atPosition: nil)
            }
        }
        loadFolder(0)
    }
}

private final class FavoriteFolderTrackCollector: TrackList {
    private let completion: ([Track]) -> Void

    init(completion: @escaping ([Track]) -> Void) {
        self.completion = completion
        super.init()
    }

    override func postTrackLoad() {
        let tracks = tracks
        DispatchQueue.main.async { self.completion(tracks) }
    }
}
