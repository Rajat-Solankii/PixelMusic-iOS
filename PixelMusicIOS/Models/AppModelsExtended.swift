import Foundation

// MARK: - Karaoke / Word-level Lyrics

struct LyricsWord: Identifiable, Equatable {
    let id: Int
    let startSeconds: Double
    let endSeconds: Double?
    let text: String
}

struct LyricsLine: Identifiable, Equatable {
    let id: Int
    let timeSeconds: Double?
    let text: String
    let words: [LyricsWord]

    init(id: Int, timeSeconds: Double?, text: String, words: [LyricsWord] = []) {
        self.id = id
        self.timeSeconds = timeSeconds
        self.text = text
        self.words = words
    }
}

struct LyricsResult: Equatable {
    let lines: [LyricsLine]
    let isSynced: Bool
    let isWordSynced: Bool
    let provider: String

    init(lines: [LyricsLine], isSynced: Bool, isWordSynced: Bool = false, provider: String) {
        self.lines = lines
        self.isSynced = isSynced
        self.isWordSynced = isWordSynced
        self.provider = provider
    }
}

// MARK: - Stream & Format Info

struct StreamFormatInfo: Equatable {
    let sourceLabel: String
    let codec: String
    let bitrateKbps: Int
    let container: String
    let engineLabel: String
    let host: String
    let isOffline: Bool
    let isLossless: Bool
    let eqActive: Bool

    var badgeText: String {
        if isLossless {
            return "LOSSLESS • \(codec.uppercased())"
        }
        if isOffline && bitrateKbps <= 0 {
            return "LOCAL • \(codec.uppercased())"
        }
        return "\(max(bitrateKbps, 96)) KBPS • \(codec.uppercased())"
    }
}

// MARK: - Equalizer

struct EqualizerPreset: Identifiable, Equatable {
    let id: String
    let name: String
    let gains: [Float] // 10 bands: 31, 62, 125, 250, 500, 1k, 2k, 4k, 8k, 16k Hz (-12...+12 dB)

    static let frequencies: [Float] = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    static let labels: [String] = ["31", "62", "125", "250", "500", "1K", "2K", "4K", "8K", "16K"]

    static let all: [EqualizerPreset] = [
        EqualizerPreset(id: "flat", name: "Flat", gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
        EqualizerPreset(id: "bass", name: "Bass Boost", gains: [6, 5, 4, 2, 0, 0, 0, 1, 2, 2]),
        EqualizerPreset(id: "vocal", name: "Vocal", gains: [-2, -2, -1, 1, 4, 5, 4, 2, 0, -1]),
        EqualizerPreset(id: "electronic", name: "Electronic", gains: [5, 4, 1, 0, -1, 2, 1, 3, 5, 5]),
        EqualizerPreset(id: "hiphop", name: "Hip-Hop", gains: [6, 5, 3, 1, -1, -1, 1, 1, 2, 3]),
        EqualizerPreset(id: "rock", name: "Rock", gains: [4, 3, 2, 0, -1, 0, 2, 4, 5, 4]),
        EqualizerPreset(id: "acoustic", name: "Acoustic", gains: [3, 2, 1, 0, 1, 2, 3, 3, 2, 1]),
        EqualizerPreset(id: "pop", name: "Pop", gains: [-1, 1, 3, 4, 3, 0, -1, -1, 1, 2]),
        EqualizerPreset(id: "latenight", name: "Late Night", gains: [3, 2, 0, 0, 1, 1, 0, -1, -2, -3]),
    ]
}

// MARK: - Home Customization

enum HomeSectionId: String, Codable, CaseIterable, Identifiable {
    case wrapped
    case recentlyPlayed
    case yourMix
    case quickPicks
    case dailyMix
    case smartMix

    var id: String { rawValue }

    var label: String {
        switch self {
        case .wrapped: return "PixelWrapped Card"
        case .recentlyPlayed: return "Recently Played"
        case .yourMix: return "Your Mix"
        case .quickPicks: return "Quick Picks"
        case .dailyMix: return "Daily Mix"
        case .smartMix: return "Shuffle & Smart Mix"
        }
    }

    var systemImage: String {
        switch self {
        case .wrapped: return "sparkles"
        case .recentlyPlayed: return "clock.arrow.circlepath"
        case .yourMix: return "square.grid.2x2"
        case .quickPicks: return "bolt.fill"
        case .dailyMix: return "sun.max.fill"
        case .smartMix: return "shuffle"
        }
    }

    static let defaultOrder: [HomeSectionId] = [.wrapped, .recentlyPlayed, .yourMix, .quickPicks, .dailyMix, .smartMix]
}

enum YourMixLayout: String, Codable, CaseIterable, Identifiable {
    case grid
    case modern
    case carousel

    var id: String { rawValue }

    var label: String {
        switch self {
        case .grid: return "Grid"
        case .modern: return "Modern"
        case .carousel: return "Carousel"
        }
    }
}

// MARK: - Smart Mix & Daily Mix

enum SmartMixMood: String, Codable, CaseIterable, Identifiable {
    case chill
    case energetic
    case romantic
    case focus
    case workout
    case lateNight
    case sad
    case party

    var id: String { rawValue }

    var label: String {
        switch self {
        case .chill: return "Chill"
        case .energetic: return "Energetic"
        case .romantic: return "Romantic"
        case .focus: return "Focus"
        case .workout: return "Workout"
        case .lateNight: return "Late Night"
        case .sad: return "Melancholy"
        case .party: return "Party"
        }
    }

    var searchTerms: [String] {
        switch self {
        case .chill: return ["chill lofi hits", "acoustic chill songs", "relaxing indie"]
        case .energetic: return ["upbeat pop hits", "high energy songs", "electronic dance hits"]
        case .romantic: return ["romantic love songs", "soft romantic hits", "hindi romantic"]
        case .focus: return ["lofi study beats", "instrumental focus music", "ambient chill"]
        case .workout: return ["workout pump songs", "gym hip hop", "running music"]
        case .lateNight: return ["late night vibes", "midnight R&B", "slowed reverb songs"]
        case .sad: return ["sad heartbreak songs", "emotional ballads", "melancholy indie"]
        case .party: return ["party dance hits", "club bangers", "punjabi party songs"]
        }
    }

    var systemImage: String {
        switch self {
        case .chill: return "wind"
        case .energetic: return "bolt.fill"
        case .romantic: return "heart.fill"
        case .focus: return "brain.head.profile"
        case .workout: return "figure.run"
        case .lateNight: return "moon.stars.fill"
        case .sad: return "cloud.rain.fill"
        case .party: return "party.popper.fill"
        }
    }
}

struct DailyMixBundle: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let seedArtist: String
    let artworkURL: URL?
    let tracks: [Track]
}

// MARK: - Wrapped 12-Card Share Deck

enum WrappedCardType: Int, CaseIterable, Identifiable {
    case intro
    case minutes
    case topSong
    case topSongs
    case topArtist
    case topArtists
    case topAlbums
    case genres
    case clock
    case habits
    case personality
    case summary

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .intro: return "Intro"
        case .minutes: return "Minutes"
        case .topSong: return "Top song"
        case .topSongs: return "Top songs"
        case .topArtist: return "Top artist"
        case .topArtists: return "Top artists"
        case .topAlbums: return "Top albums"
        case .genres: return "Sound"
        case .clock: return "Clock"
        case .habits: return "Habits"
        case .personality: return "Persona"
        case .summary: return "Summary"
        }
    }
}

enum WrappedShareStyle: Int, CaseIterable, Identifiable {
    case pass
    case aura
    case stack
    case spotlight

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .pass: return "Pass"
        case .aura: return "Aura"
        case .stack: return "Stack"
        case .spotlight: return "Spotlight"
        }
    }
}

struct WrappedGenreItem: Identifiable, Equatable {
    var id: String { name }
    let name: String
    let percent: Double
}

struct SpotifyPlaylistSummary: Identifiable, Codable, Equatable {
    let id: String
    let name: String
    let trackCount: Int
    let artworkURL: String?
}

enum ProxyKind: String, Codable, CaseIterable, Identifiable {
    case http
    case socks5

    var id: String { rawValue }

    var label: String { rawValue.uppercased() }
}

enum AppLanguage: String, Codable, CaseIterable, Identifiable {
    case system
    case en
    case de
    case es
    case fr
    case id
    case it
    case ko
    case nb
    case pt
    case ru
    case zhHans
    case hi
    case pa
    case ur

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "System Default"
        case .en: return "English"
        case .de: return "Deutsch"
        case .es: return "Español"
        case .fr: return "Français"
        case .id: return "Bahasa Indonesia"
        case .it: return "Italiano"
        case .ko: return "한국어"
        case .nb: return "Norsk Bokmål"
        case .pt: return "Português"
        case .ru: return "Русский"
        case .zhHans: return "简体中文"
        case .hi: return "हिन्दी (Hindi)"
        case .pa: return "ਪੰਜਾਬੀ (Punjabi)"
        case .ur: return "اردو (Urdu)"
        }
    }
}

// MARK: - YouTube Music Browse Models

struct ExploreShelf: Identifiable, Equatable {
    let id: String
    let title: String
    let tracks: [Track]
    let sourceLabel: String
}

// MARK: - Backup Manifest

struct PixelMusicBackupManifest: Codable {
    let schemaVersion: Int
    let exportedAt: Date
    let appName: String
    let libraryTracks: [Track]
    let playlists: [Playlist]
    let favoriteIds: [String]
    let listeningEvents: [ListeningEvent]
    let queueHistory: [QueueHistoryEntry]
    let preferences: UserPreferences
}

// MARK: - Settings Search Index Entry

struct SettingsSearchItem: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let section: String
    let systemImage: String
    let keywords: [String]
    let route: SettingsRoute
}

enum SettingsRoute: String, Identifiable {
    case navBarStyle
    case playerLayout
    case customizeHome
    case equalizer
    case spotifyAccount
    case listenBrainz
    case losslessPool
    case proxy
    case smartStorage
    case backupRestore
    case wrappedHub
    case widgetStudio
    case licenses
    case shareStudio

    var id: String { rawValue }
}

// MARK: - Duplicate Detection

struct DuplicateTrackGroup: Identifiable, Equatable {
    var id: String { signature }
    let signature: String
    let tracks: [Track]
}
