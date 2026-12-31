import Foundation

struct ListeningEvent: Identifiable, Codable, Equatable {
    let id: UUID
    let trackId: String
    let title: String
    let artist: String
    let album: String
    let artworkURL: String?
    let playedAt: Date
    let listenedSeconds: Double

    init(
        id: UUID = UUID(),
        trackId: String,
        title: String,
        artist: String,
        album: String,
        artworkURL: String?,
        playedAt: Date = Date(),
        listenedSeconds: Double
    ) {
        self.id = id
        self.trackId = trackId
        self.title = title
        self.artist = artist
        self.album = album
        self.artworkURL = artworkURL
        self.playedAt = playedAt
        self.listenedSeconds = listenedSeconds
    }
}

struct QueueHistoryEntry: Identifiable, Codable, Equatable {
    let id: UUID
    let createdAt: Date
    let trackIds: [String]
    let startTitle: String
    let startArtist: String
    let previewArtworkURL: String?

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        trackIds: [String],
        startTitle: String,
        startArtist: String,
        previewArtworkURL: String?
    ) {
        self.id = id
        self.createdAt = createdAt
        self.trackIds = trackIds
        self.startTitle = startTitle
        self.startArtist = startArtist
        self.previewArtworkURL = previewArtworkURL
    }
}

enum WrappedPeriodKind: String, Codable, CaseIterable, Identifiable {
    case month
    case year
    case allTime

    var id: String { rawValue }

    var label: String {
        switch self {
        case .month: return "This month"
        case .year: return "This year"
        case .allTime: return "All time"
        }
    }
}

enum WrappedPersonality: String, Codable {
    case sunriseStarter = "Sunrise Starter"
    case morningMover = "Morning Mover"
    case afternoonGroover = "Afternoon Groover"
    case goldenHour = "Golden Hour Listener"
    case nightOwl = "Night Owl"
    case afterHours = "After-Hours Dreamer"

    var subtitle: String {
        switch self {
        case .sunriseStarter: return "Your music woke up with the sun."
        case .morningMover: return "Mornings came with a soundtrack."
        case .afternoonGroover: return "Afternoons were your main stage."
        case .goldenHour: return "Golden hour hit different."
        case .nightOwl: return "The night belonged to you."
        case .afterHours: return "You kept the music going after midnight."
        }
    }
}

struct WrappedTopItem: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let artworkURL: String?
    let playCount: Int
    let minutes: Int
}

struct WrappedData: Equatable {
    let periodLabel: String
    let totalMinutes: Int
    let totalPlays: Int
    let activeDays: Int
    let totalDaysInPeriod: Int
    let longestStreakDays: Int
    let totalSessions: Int
    let longestSessionMinutes: Int
    let discoveredSongs: Int
    let peakHour: Int
    let loudestWeekday: String
    let uniqueSongs: Int
    let uniqueArtists: Int
    let personality: WrappedPersonality
    let topSongs: [WrappedTopItem]
    let topArtists: [WrappedTopItem]
    let topAlbums: [WrappedTopItem]
    let topGenres: [WrappedGenreItem]
    let hourlyCounts: [Int]
    let weekdayMinutes: [Int] // Mon...Sun
    let daypartShares: [Double] // Morning, Afternoon, Evening, Night

    var peakHourFormatted: String {
        let hour12 = peakHour % 12 == 0 ? 12 : peakHour % 12
        let suffix = peakHour < 12 ? "AM" : "PM"
        return "\(hour12) \(suffix)"
    }

    var availableCards: [WrappedCardType] {
        var cards: [WrappedCardType] = [.intro, .minutes]
        if !topSongs.isEmpty { cards.append(.topSong) }
        if topSongs.count >= 2 { cards.append(.topSongs) }
        if !topArtists.isEmpty { cards.append(.topArtist) }
        if topArtists.count >= 2 { cards.append(.topArtists) }
        if !topAlbums.isEmpty { cards.append(.topAlbums) }
        if !topGenres.isEmpty { cards.append(.genres) }
        cards.append(contentsOf: [.clock, .habits, .personality, .summary])
        return cards
    }
}

struct AppAnnouncement: Identifiable, Codable, Equatable {
    let id: String
    let title: String
    let message: String
    let buttonLabel: String?
    let buttonURL: String?
    let publishedAt: Double
}

struct UserPreferences: Codable, Equatable {
    var themeMode: AppThemeMode = .system
    var palette: AppPalette = .sage
    var navBarStyle: NavBarStyle = .expressivePill
    var navBarCompactMode: Bool = false
    var navBarCollapseOnScroll: Bool = true
    var navBarAlwaysCollapsed: Bool = false
    var navBarCornerRadius: Double = 28
    var frostedGlassEnabled: Bool = true
    var playerLayout: PlayerLayoutStyle = .expressive
    var streamingQuality: StreamingQuality = .veryHigh
    var autoQueueEnabled: Bool = true
    var recentSearches: [String] = []
    var lastReadAnnouncementAt: Double = 0
    // Home customization
    var homeSectionOrder: [HomeSectionId] = HomeSectionId.defaultOrder
    var hiddenHomeSections: [HomeSectionId] = []
    var yourMixLayout: YourMixLayout = .carousel
    // Audio & EQ
    var eqEnabled: Bool = false
    var eqPresetId: String = "flat"
    var eqBands: [Float] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    var crossfadeSeconds: Double = 0
    var bassBoost: Double = 0
    // Integrations
    var listenBrainzToken: String = ""
    var listenBrainzUsername: String = ""
    var scrobbleEnabled: Bool = true
    var spotifySpDcCookie: String = ""
    var spotifyDisplayName: String = ""
    var losslessEnabled: Bool = false
    var losslessPoolBaseURL: String = "https://archivepool.vercel.app"
    var losslessPoolAPIKey: String = ""
    var proxyEnabled: Bool = false
    var proxyType: ProxyKind = .http
    var proxyHost: String = ""
    var proxyPort: String = ""
    var language: AppLanguage = .system
    // Wrapped prefs
    var wrappedMonthlyEnabled: Bool = true
    var wrappedCardStyles: [Int] = Array(repeating: 0, count: 12)
    var wrappedSwatchIndex: Int = 0
    var wrappedPlayHighlights: Bool = true
    var wrappedAutoAdvance: Bool = true
}

enum DeepLinkDestination: Equatable {
    case tab(AppTab)
    case wrapped
    case listen(id: String)
}

enum DeepLinkParser {
    static func parse(_ url: URL) -> DeepLinkDestination? {
        guard let scheme = url.scheme?.lowercased() else { return nil }
        let host = url.host?.lowercased() ?? ""
        let trimmedPath = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)

        if scheme == "pixelmusic" {
            if trimmedPath.isEmpty, let tab = AppTab(rawValue: host) { return .tab(tab) }
            if host == "wrapped" || trimmedPath == "wrapped" {
                return .wrapped
            }
            if host == "listen" || trimmedPath == "listen",
               let vid = components?.queryItems?.first(where: { $0.name == "v" || $0.name == "id" })?.value,
               !vid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return .listen(id: vid)
            }
            return nil
        }

        if scheme == "https" && (host == "pixelmusic.me" || host == "www.pixelmusic.me") {
            if trimmedPath == "wrapped" {
                return .wrapped
            }
            if trimmedPath == "listen",
               let vid = components?.queryItems?.first(where: { $0.name == "v" })?.value,
               !vid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return .listen(id: vid)
            }
        }

        return nil
    }
}
