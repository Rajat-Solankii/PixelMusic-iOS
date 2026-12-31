import Foundation

enum TrackSource: String, Codable, CaseIterable, Identifiable {
    case online
    case local

    var id: String { rawValue }

    var label: String {
        switch self {
        case .online: return "Online"
        case .local: return "Local"
        }
    }
}

enum StreamingQuality: Int, Codable, CaseIterable, Identifiable {
    case low = 96
    case high = 160
    case veryHigh = 320

    var id: Int { rawValue }

    var suffix: String { "_\(rawValue)" }

    var displayName: String {
        switch self {
        case .low: return "96 kbps (Data saver)"
        case .high: return "160 kbps (High)"
        case .veryHigh: return "320 kbps (Best AAC)"
        }
    }

    var badgeText: String {
        "\(rawValue) KBPS • AAC"
    }
}

struct Track: Identifiable, Codable, Equatable, Hashable {
    let id: String
    var title: String
    var artist: String
    var album: String
    var durationSeconds: Double
    var artworkURL: String?
    var localFileName: String?
    var localArtworkFileName: String?
    var streamURLs: [String: String]?
    var source: TrackSource
    var year: String?
    var explicit: Bool
    var addedAt: Date

    init(
        id: String,
        title: String,
        artist: String,
        album: String = "",
        durationSeconds: Double = 0,
        artworkURL: String? = nil,
        localFileName: String? = nil,
        localArtworkFileName: String? = nil,
        streamURLs: [String: String]? = nil,
        source: TrackSource,
        year: String? = nil,
        explicit: Bool = false,
        addedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.durationSeconds = durationSeconds
        self.artworkURL = artworkURL
        self.localFileName = localFileName
        self.localArtworkFileName = localArtworkFileName
        self.streamURLs = streamURLs
        self.source = source
        self.year = year
        self.explicit = explicit
        self.addedAt = addedAt
    }

    var displayArtist: String {
        artist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Unknown Artist" : artist
    }

    var displayAlbum: String {
        album.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Single" : album
    }

    var isDownloadedOrLocal: Bool {
        if source == .local, let localFileName, !localFileName.isEmpty {
            return LocalDirectories.fileURL(in: .music, fileName: localFileName)
                .map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        }
        return LocalDirectories.downloadedURL(forTrackId: id)
            .map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }

    func resolvedPlaybackURL(quality: StreamingQuality) -> URL? {
        if source == .local, let localFileName,
           let url = LocalDirectories.fileURL(in: .music, fileName: localFileName),
           FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        if let offline = LocalDirectories.downloadedURL(forTrackId: id),
           FileManager.default.fileExists(atPath: offline.path) {
            return offline
        }
        if let map = streamURLs {
            let preferred = [quality.displayKey, "320kbps", "160kbps", "96kbps"]
            for key in preferred {
                if let raw = map[key], let url = URL(string: raw) {
                    return url
                }
            }
            if let any = map.values.first, let url = URL(string: any) {
                return url
            }
        }
        return nil
    }

    func resolvedArtworkURL() -> URL? {
        if let localArtworkFileName,
           let url = LocalDirectories.fileURL(in: .artwork, fileName: localArtworkFileName),
           FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        if let artworkURL, let url = URL(string: artworkURL) {
            return url
        }
        return nil
    }

    var formattedDuration: String {
        TimeFormatter.mmss(durationSeconds)
    }

    var normalizedSignature: String {
        let normTitle = title.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let primaryArtist = artist.lowercased()
            .split(whereSeparator: { ",&|/".contains($0) })
            .first
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
        return "\(normTitle)|\(primaryArtist)"
    }
}

private extension StreamingQuality {
    var displayKey: String { "\(rawValue)kbps" }
}

struct Playlist: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var trackIds: [String]
    var createdAt: Date

    init(id: UUID = UUID(), name: String, trackIds: [String] = [], createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.trackIds = trackIds
        self.createdAt = createdAt
    }
}

struct AlbumGroup: Identifiable, Equatable {
    var id: String { "\(title)|\(artist)" }
    let title: String
    let artist: String
    let artworkURL: URL?
    let tracks: [Track]
}

struct ArtistGroup: Identifiable, Equatable {
    var id: String { name.lowercased() }
    let name: String
    let artworkURL: URL?
    let tracks: [Track]
}

struct LyricsLine: Identifiable, Equatable {
    let id: Int
    let timeSeconds: Double?
    let text: String
}

struct LyricsResult: Equatable {
    let lines: [LyricsLine]
    let isSynced: Bool
    let provider: String
}

enum AppTab: String, CaseIterable, Identifiable {
    case home
    case explore
    case search
    case library

    var id: String { rawValue }

    var label: String {
        switch self {
        case .home: return "Home"
        case .explore: return "Explore"
        case .search: return "Search"
        case .library: return "Library"
        }
    }

    var systemImage: String {
        switch self {
        case .home: return "house"
        case .explore: return "dot.radiowaves.left.and.right"
        case .search: return "magnifyingglass"
        case .library: return "music.note.list"
        }
    }

    var selectedSystemImage: String {
        switch self {
        case .home: return "house.fill"
        case .explore: return "record.circle.fill"
        case .search: return "magnifyingglass"
        case .library: return "music.note.list"
        }
    }
}

enum RepeatMode: String, Codable, CaseIterable {
    case off
    case all
    case one

    var next: RepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }

    var systemImage: String {
        switch self {
        case .off: return "repeat"
        case .all: return "repeat"
        case .one: return "repeat.1"
        }
    }
}

enum AppThemeMode: String, Codable, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "Follow System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

enum AppPalette: String, Codable, CaseIterable, Identifiable {
    case sage
    case orange
    case purple

    var id: String { rawValue }

    var label: String {
        switch self {
        case .sage: return "Sage"
        case .orange: return "Sunset Orange"
        case .purple: return "Purple Pink"
        }
    }
}

enum NavBarStyle: String, Codable, CaseIterable, Identifiable {
    case expressivePill
    case floatingBar
    case fullWidth

    var id: String { rawValue }

    var label: String {
        switch self {
        case .expressivePill: return "Expressive"
        case .floatingBar: return "Default"
        case .fullWidth: return "Full Width"
        }
    }

    var subtitle: String {
        switch self {
        case .expressivePill: return "Floating pill with Search button & inline mini player"
        case .floatingBar: return "Classic rounded floating dock"
        case .fullWidth: return "Edge-to-edge bottom navigation bar"
        }
    }
}

enum PlayerLayoutStyle: String, Codable, CaseIterable, Identifiable {
    case expressive
    case classic
    case kinetic

    var id: String { rawValue }

    var label: String {
        switch self {
        case .expressive: return "Expressive"
        case .classic: return "Classic"
        case .kinetic: return "Kinetic"
        }
    }

    var subtitle: String {
        switch self {
        case .expressive: return "Bold pill controls with blurred atmosphere"
        case .classic: return "Clean balanced layout with crisp icons"
        case .kinetic: return "Minimal poster artwork with wide transport"
        }
    }
}

enum LibrarySourceFilter: String, CaseIterable, Identifiable {
    case all
    case online
    case local

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "All"
        case .online: return "Online"
        case .local: return "Local"
        }
    }

    var next: LibrarySourceFilter {
        switch self {
        case .all: return .online
        case .online: return .local
        case .local: return .all
        }
    }
}

enum LibraryCategory: String, CaseIterable, Identifiable {
    case songs
    case albums
    case artists
    case playlists
    case favorites

    var id: String { rawValue }

    var label: String {
        switch self {
        case .songs: return "SONGS"
        case .albums: return "ALBUMS"
        case .artists: return "ARTISTS"
        case .playlists: return "PLAYLISTS"
        case .favorites: return "LIKED"
        }
    }
}

enum TimeFormatter {
    static func mmss(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "00:00" }
        let total = Int(seconds.rounded(.down))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    static func compactMinutes(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes)m" }
        return "\(minutes / 60)h \(minutes % 60)m"
    }
}
