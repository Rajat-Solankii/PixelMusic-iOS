import Foundation
import Combine

enum LocalDirectories {
    enum Folder {
        case music
        case artwork
        case downloads
        case state
    }

    static func url(for folder: Folder) -> URL {
        let fm = FileManager.default
        let base: URL
        switch folder {
        case .music:
            base = fm.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Music", isDirectory: true)
        case .artwork:
            base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Artwork", isDirectory: true)
        case .downloads:
            base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Downloads", isDirectory: true)
        case .state:
            base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("State", isDirectory: true)
        }
        if !fm.fileExists(atPath: base.path) {
            try? fm.createDirectory(at: base, withIntermediateDirectories: true)
        }
        return base
    }

    static func fileURL(in folder: Folder, fileName: String) -> URL? {
        guard !fileName.isEmpty, fileName != ".", fileName != "..", !fileName.contains("/") else { return nil }
        return url(for: folder).appendingPathComponent(fileName)
    }

    static func safeDownloadName(forTrackId id: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = id.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        return String(cleaned) + ".m4a"
    }

    static func downloadedURL(forTrackId id: String) -> URL? {
        fileURL(in: .downloads, fileName: safeDownloadName(forTrackId: id))
    }

    static func folderSizeBytes(_ folder: Folder) -> Int64 {
        let fm = FileManager.default
        let root = url(for: folder)
        guard let items = fm.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]) else {
            return 0
        }
        var total: Int64 = 0
        for case let fileURL as URL in items {
            if let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey]),
               let size = values.fileSize {
                total += Int64(size)
            }
        }
        return total
    }
}

private struct PersistedAppState: Codable {
    var libraryTracks: [Track] = []
    var playlists: [Playlist] = []
    var favoriteIds: [String] = []
    var listeningEvents: [ListeningEvent] = []
    var queueHistory: [QueueHistoryEntry] = []
    var preferences: UserPreferences = UserPreferences()
    var cachedAnnouncements: [AppAnnouncement] = []
}

@MainActor
final class LocalStore: ObservableObject {
    @Published var libraryTracks: [Track] = []
    @Published var playlists: [Playlist] = []
    @Published var favoriteIds: Set<String> = []
    @Published var listeningEvents: [ListeningEvent] = []
    @Published var queueHistory: [QueueHistoryEntry] = []
    @Published var preferences: UserPreferences = UserPreferences()
    @Published var announcements: [AppAnnouncement] = []

    private let ioQueue = DispatchQueue(label: "com.unshoo.pixelmusic.ios.store", qos: .utility)
    private let stateURL: URL
    private var saveWorkItem: DispatchWorkItem?

    init() {
        self.stateURL = LocalDirectories.url(for: .state).appendingPathComponent("pixelmusic_state.json")
        load()
    }

    var hasUnreadAnnouncements: Bool {
        guard let newest = announcements.map(\.publishedAt).max() else { return false }
        return newest > preferences.lastReadAnnouncementAt
    }

    var albumGroups: [AlbumGroup] {
        let grouped = Dictionary(grouping: libraryTracks) { "\($0.displayAlbum.lowercased())|\($0.displayArtist.lowercased())" }
        return grouped.values.compactMap { tracks -> AlbumGroup? in
            guard let first = tracks.first else { return nil }
            return AlbumGroup(
                title: first.displayAlbum,
                artist: first.displayArtist,
                artworkURL: first.resolvedArtworkURL(),
                tracks: tracks.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            )
        }.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    var artistGroups: [ArtistGroup] {
        let prefs = UserDefaults.standard
        if prefs.bool(forKey: "splitArtists") {
            var artists: [String: [Track]] = [:]
            var labels: [String: String] = [:]
            for track in libraryTracks {
                let names = ArtistRules.names(track.displayArtist, punctuation: prefs.string(forKey: "punctuation") ?? ",;&",
                    words: prefs.string(forKey: "artistWords") ?? "feat.\nft.", excluded: prefs.string(forKey: "ignoredArtists") ?? "")
                for name in names {
                    labels[name.lowercased()] = name
                    artists[name.lowercased(), default: []].append(track)
                }
            }
            return artists.keys.sorted().map { key in
                let songs = artists[key] ?? []
                return ArtistGroup(name: labels[key] ?? key, artworkURL: songs.first?.resolvedArtworkURL(), tracks: songs)
            }
        }
        let grouped = Dictionary(grouping: libraryTracks) { $0.displayArtist.lowercased() }
        return grouped.values.compactMap { tracks -> ArtistGroup? in
            guard let first = tracks.first else { return nil }
            return ArtistGroup(
                name: first.displayArtist,
                artworkURL: tracks.compactMap { $0.resolvedArtworkURL() }.first,
                tracks: tracks.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            )
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var favoriteTracks: [Track] {
        libraryTracks.filter { favoriteIds.contains($0.id) }
    }

    var recentlyPlayedTracks: [Track] {
        var seen = Set<String>()
        var result: [Track] = []
        let byId = Dictionary(uniqueKeysWithValues: libraryTracks.map { ($0.id, $0) })
        for event in listeningEvents.sorted(by: { $0.playedAt > $1.playedAt }) {
            if seen.insert(event.trackId).inserted {
                if let track = byId[event.trackId] {
                    result.append(track)
                }
            }
            if result.count >= 18 { break }
        }
        return result
    }

    func upsertTrack(_ track: Track) {
        if let idx = libraryTracks.firstIndex(where: { $0.id == track.id }) {
            var merged = libraryTracks[idx]
            if merged.streamURLs == nil { merged.streamURLs = track.streamURLs }
            if merged.artworkURL == nil { merged.artworkURL = track.artworkURL }
            if merged.durationSeconds <= 0 { merged.durationSeconds = track.durationSeconds }
            libraryTracks[idx] = merged
        } else {
            libraryTracks.insert(track, at: 0)
        }
        scheduleSave()
    }

    func upsertTracks(_ tracks: [Track]) {
        guard !tracks.isEmpty else { return }
        for track in tracks.reversed() {
            if let idx = libraryTracks.firstIndex(where: { $0.id == track.id }) {
                libraryTracks[idx] = track
            } else {
                libraryTracks.insert(track, at: 0)
            }
        }
        scheduleSave()
    }

    func removeTrack(_ track: Track) {
        libraryTracks.removeAll { $0.id == track.id }
        favoriteIds.remove(track.id)
        for idx in playlists.indices {
            playlists[idx].trackIds.removeAll { $0 == track.id }
        }
        if let fileName = track.localFileName,
           let url = LocalDirectories.fileURL(in: .music, fileName: fileName) {
            try? FileManager.default.removeItem(at: url)
        }
        if let artName = track.localArtworkFileName,
           let url = LocalDirectories.fileURL(in: .artwork, fileName: artName) {
            try? FileManager.default.removeItem(at: url)
        }
        if let dl = LocalDirectories.downloadedURL(forTrackId: track.id) {
            try? FileManager.default.removeItem(at: dl)
        }
        scheduleSave()
    }

    func toggleFavorite(_ track: Track) {
        upsertTrack(track)
        if favoriteIds.contains(track.id) {
            favoriteIds.remove(track.id)
        } else {
            favoriteIds.insert(track.id)
        }
        scheduleSave()
    }

    func isFavorite(_ trackId: String) -> Bool {
        favoriteIds.contains(trackId)
    }

    func createPlaylist(name: String, initialTrackIds: [String] = []) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        playlists.insert(Playlist(name: trimmed, trackIds: initialTrackIds), at: 0)
        scheduleSave()
    }

    func updatePlaylist(id: UUID, name: String, tracks: [String]) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[index].name = clean
        var seen = Set<String>()
        playlists[index].trackIds = tracks.filter { seen.insert($0).inserted }
        scheduleSave()
    }

    func deletePlaylist(_ playlist: Playlist) {
        playlists.removeAll { $0.id == playlist.id }
        scheduleSave()
    }

    func addTrack(_ track: Track, to playlistId: UUID) {
        upsertTrack(track)
        guard let idx = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        if !playlists[idx].trackIds.contains(track.id) {
            playlists[idx].trackIds.append(track.id)
            scheduleSave()
        }
    }

    func removeTrack(trackId: String, from playlistId: UUID) {
        guard let idx = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        playlists[idx].trackIds.removeAll { $0 == trackId }
        scheduleSave()
    }

    func recordListening(track: Track, listenedSeconds: Double) {
        guard listenedSeconds >= 8 else { return }
        let event = ListeningEvent(
            trackId: track.id,
            title: track.title,
            artist: track.displayArtist,
            album: track.displayAlbum,
            artworkURL: track.artworkURL,
            playedAt: Date(),
            listenedSeconds: listenedSeconds
        )
        listeningEvents.append(event)
        if listeningEvents.count > 5_000 {
            listeningEvents.removeFirst(listeningEvents.count - 5_000)
        }
        scheduleSave()
    }

    func archiveQueue(_ tracks: [Track]) {
        guard tracks.count >= 2, let first = tracks.first else { return }
        let ids = tracks.map(\.id)
        if queueHistory.first?.trackIds == ids { return }
        let entry = QueueHistoryEntry(
            trackIds: ids,
            startTitle: first.title,
            startArtist: first.displayArtist,
            previewArtworkURL: first.artworkURL
        )
        queueHistory.insert(entry, at: 0)
        if queueHistory.count > 25 {
            queueHistory = Array(queueHistory.prefix(25))
        }
        scheduleSave()
    }

    func deleteQueueHistory(_ entry: QueueHistoryEntry) {
        queueHistory.removeAll { $0.id == entry.id }
        scheduleSave()
    }

    func addRecentSearch(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        preferences.recentSearches.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        preferences.recentSearches.insert(trimmed, at: 0)
        if preferences.recentSearches.count > 12 {
            preferences.recentSearches = Array(preferences.recentSearches.prefix(12))
        }
        scheduleSave()
    }

    func clearRecentSearches() {
        preferences.recentSearches = []
        scheduleSave()
    }

    func updatePreferences(_ mutate: (inout UserPreferences) -> Void) {
        mutate(&preferences)
        scheduleSave()
    }

    func setAnnouncements(_ items: [AppAnnouncement]) {
        announcements = items
        scheduleSave()
    }

    func markAnnouncementsRead() {
        let newest = announcements.map(\.publishedAt).max() ?? Date().timeIntervalSince1970 * 1000
        if newest > preferences.lastReadAnnouncementAt {
            preferences.lastReadAnnouncementAt = newest
            scheduleSave()
        }
    }

    func replaceAll(with manifest: PixelMusicBackupManifest) {
        libraryTracks = manifest.libraryTracks
        playlists = manifest.playlists
        favoriteIds = Set(manifest.favoriteIds)
        listeningEvents = manifest.listeningEvents
        queueHistory = manifest.queueHistory
        preferences = manifest.preferences
        scheduleSave()
    }

    func mergeBackup(_ manifest: PixelMusicBackupManifest) {
        let existingIds = Set(libraryTracks.map(\.id))
        for track in manifest.libraryTracks where !existingIds.contains(track.id) {
            libraryTracks.append(track)
        }
        let existingPlaylistIds = Set(playlists.map(\.id))
        for playlist in manifest.playlists where !existingPlaylistIds.contains(playlist.id) {
            playlists.append(playlist)
        }
        favoriteIds.formUnion(manifest.favoriteIds)
        let existingEvents = Set(listeningEvents.map(\.id))
        for event in manifest.listeningEvents where !existingEvents.contains(event.id) {
            listeningEvents.append(event)
        }
        let existingQueues = Set(queueHistory.map(\.id))
        for entry in manifest.queueHistory where !existingQueues.contains(entry.id) {
            queueHistory.append(entry)
        }
        scheduleSave()
    }

    func clearDownloads() {
        let fm = FileManager.default
        let dir = LocalDirectories.url(for: .downloads)
        if let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for file in files {
                try? fm.removeItem(at: file)
            }
        }
        objectWillChange.send()
    }

    func track(withId id: String) -> Track? {
        libraryTracks.first { $0.id == id }
    }

    func tracks(for playlist: Playlist) -> [Track] {
        let map = Dictionary(uniqueKeysWithValues: libraryTracks.map { ($0.id, $0) })
        return playlist.trackIds.compactMap { map[$0] }
    }

    // Older installations predate the expanded audio and Home settings.
    private static func decodeState(_ data: Data) -> PersistedAppState? {
        guard var root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let defaults = try? JSONEncoder().encode(UserPreferences()),
              var settings = try? JSONSerialization.jsonObject(with: defaults) as? [String: Any] else { return nil }
        settings.merge(root["preferences"] as? [String: Any] ?? [:]) { _, stored in stored }
        if (settings["eqBands"] as? [NSNumber])?.count != EqualizerPreset.labels.count {
            settings["eqBands"] = UserPreferences().eqBands
        }
        root["preferences"] = settings
        guard let upgraded = try? JSONSerialization.data(withJSONObject: root) else { return nil }
        return try? JSONDecoder().decode(PersistedAppState.self, from: upgraded)
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: stateURL.path),
              let data = try? Data(contentsOf: stateURL),
              let decoded = Self.decodeState(data) else {
            return
        }
        libraryTracks = decoded.libraryTracks
        playlists = decoded.playlists
        favoriteIds = Set(decoded.favoriteIds)
        listeningEvents = decoded.listeningEvents
        queueHistory = decoded.queueHistory
        preferences = decoded.preferences
        announcements = decoded.cachedAnnouncements
    }

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let snapshot = PersistedAppState(
            libraryTracks: libraryTracks,
            playlists: playlists,
            favoriteIds: Array(favoriteIds),
            listeningEvents: listeningEvents,
            queueHistory: queueHistory,
            preferences: preferences,
            cachedAnnouncements: announcements
        )
        let url = stateURL
        let item = DispatchWorkItem {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: url, options: .atomic)
        }
        saveWorkItem = item
        ioQueue.asyncAfter(deadline: .now() + 0.35, execute: item)
    }
}
