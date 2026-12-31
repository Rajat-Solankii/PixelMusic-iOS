import Foundation

struct BackupSelection {
    var playlists = true
    var favorites = true
    var history = true
    var queues = true
}

extension PixelMusicBackupManifest {
    func including(_ selection: BackupSelection) -> PixelMusicBackupManifest {
        PixelMusicBackupManifest(schemaVersion: schemaVersion, exportedAt: exportedAt, appName: appName,
            libraryTracks: libraryTracks, playlists: selection.playlists ? playlists : [],
            favoriteIds: selection.favorites ? favoriteIds : [],
            listeningEvents: selection.history ? listeningEvents : [], queueHistory: selection.queues ? queueHistory : [],
            preferences: preferences)
    }
}

enum BackupService {
    static let currentSchemaVersion = 1

    @MainActor
    static func exportBackupFile(from store: LocalStore, selection: BackupSelection = BackupSelection()) async -> URL? {
        var preferences = store.preferences
        preferences.recentSearches = []
        preferences.listenBrainzUsername = ""
        preferences.spotifyDisplayName = ""
        preferences.spotifySpDcCookie = ""
        preferences.listenBrainzToken = ""
        preferences.losslessPoolAPIKey = ""
        preferences.proxyHost = ""
        preferences.proxyEnabled = false
        preferences.losslessPoolBaseURL = UserPreferences().losslessPoolBaseURL
        let manifest = PixelMusicBackupManifest(
            schemaVersion: currentSchemaVersion,
            exportedAt: Date(),
            appName: "PixelMusic-iOS",
            libraryTracks: store.libraryTracks,
            playlists: store.playlists,
            favoriteIds: Array(store.favoriteIds),
            listeningEvents: store.listeningEvents,
            queueHistory: store.queueHistory,
            preferences: preferences
        )

        return await Task.detached(priority: .utility) {
            writeBackup(manifest.including(selection))
        }.value
    }

    private static func writeBackup(_ manifest: PixelMusicBackupManifest) -> URL? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(manifest) else { return nil }

        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd_HHmm"
        let fileName = "pixelmusic-backup-\(df.string(from: Date())).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    static func decodeBackup(from data: Data) -> PixelMusicBackupManifest? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let backup = try? decoder.decode(PixelMusicBackupManifest.self, from: data),
              backup.appName == "PixelMusic-iOS", backup.schemaVersion == currentSchemaVersion,
              Set(backup.libraryTracks.map(\.id)).count == backup.libraryTracks.count,
              Set(backup.playlists.map(\.id)).count == backup.playlists.count,
              Set(backup.listeningEvents.map(\.id)).count == backup.listeningEvents.count,
              Set(backup.queueHistory.map(\.id)).count == backup.queueHistory.count else { return nil }
        return backup
    }

    @MainActor
    static func restoreBackup(from url: URL, into store: LocalStore, replaceExisting: Bool, selection: BackupSelection = BackupSelection()) async -> Result<String, Error> {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        do {
            let decoded = try await Task.detached(priority: .utility) {
                try decodeBackup(from: Data(contentsOf: url))?.including(selection)
            }.value
            guard let manifest = decoded else {
                return .failure(NSError(domain: "Backup", code: 422, userInfo: [NSLocalizedDescriptionKey: "Invalid PixelMusic backup file."]))
            }
            if replaceExisting {
                store.replaceAll(with: manifest)
            } else {
                store.mergeBackup(manifest)
            }
            return .success("Restored \(manifest.libraryTracks.count) tracks, \(manifest.playlists.count) playlists, and \(manifest.listeningEvents.count) plays.")
        } catch {
            return .failure(error)
        }
    }

    static func findDuplicates(in tracks: [Track]) -> [DuplicateTrackGroup] {
        let grouped = Dictionary(grouping: tracks) { $0.normalizedSignature }
        return grouped.compactMap { sig, items -> DuplicateTrackGroup? in
            guard !sig.isEmpty, items.count > 1 else { return nil }
            return DuplicateTrackGroup(signature: sig, tracks: items)
        }.sorted { $0.tracks.count > $1.tracks.count }
    }
}
