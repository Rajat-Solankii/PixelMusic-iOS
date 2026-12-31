import Foundation

enum WrappedEngine {
    static func compute(events: [ListeningEvent], kind: WrappedPeriodKind, now: Date = Date()) -> WrappedData {
        let cal = Calendar.current
        let filtered: [ListeningEvent]
        let label: String

        switch kind {
        case .month:
            let comps = cal.dateComponents([.year, .month], from: now)
            filtered = events.filter {
                let ec = cal.dateComponents([.year, .month], from: $0.playedAt)
                return ec.year == comps.year && ec.month == comps.month
            }
            let df = DateFormatter()
            df.dateFormat = "MMMM yyyy"
            label = df.string(from: now)
        case .year:
            let year = cal.component(.year, from: now)
            filtered = events.filter { cal.component(.year, from: $0.playedAt) == year }
            label = "\(year)"
        case .allTime:
            filtered = events
            label = "All time"
        }

        let totalSeconds = filtered.reduce(0.0) { $0 + max(0, $1.listenedSeconds) }
        let totalMinutes = Int((totalSeconds / 60.0).rounded())

        let dayStarts = Set(filtered.map { cal.startOfDay(for: $0.playedAt) }).sorted()
        let activeDays = dayStarts.count
        let longestStreak = computeLongestStreak(sortedDays: dayStarts, calendar: cal)

        var hourly = Array(repeating: 0, count: 24)
        var weekdaySeconds = Array(repeating: 0.0, count: 7) // 0=Mon ... 6=Sun
        for event in filtered {
            let h = cal.component(.hour, from: event.playedAt)
            if (0..<24).contains(h) { hourly[h] += 1 }
            // Calendar weekday: 1=Sun, 2=Mon ... 7=Sat
            let wd = cal.component(.weekday, from: event.playedAt)
            let monIndex = (wd + 5) % 7
            if (0..<7).contains(monIndex) { weekdaySeconds[monIndex] += max(0, event.listenedSeconds) }
        }
        let peakHour = hourly.enumerated().max(by: { $0.element < $1.element })?.offset ?? 20
        let personality = personalityFor(peakHour: peakHour)

        let songGroups = Dictionary(grouping: filtered) { $0.trackId }
        let topSongs = songGroups.values.compactMap { group -> WrappedTopItem? in
            guard let first = group.first else { return nil }
            let mins = Int((group.reduce(0.0) { $0 + $1.listenedSeconds } / 60.0).rounded())
            return WrappedTopItem(
                id: first.trackId,
                title: first.title,
                subtitle: first.artist,
                artworkURL: first.artworkURL,
                playCount: group.count,
                minutes: mins
            )
        }.sorted { lhs, rhs in
            if lhs.playCount != rhs.playCount { return lhs.playCount > rhs.playCount }
            return lhs.minutes > rhs.minutes
        }

        let artistGroups = Dictionary(grouping: filtered) { $0.artist.lowercased() }
        let topArtists = artistGroups.values.compactMap { group -> WrappedTopItem? in
            guard let first = group.first else { return nil }
            let mins = Int((group.reduce(0.0) { $0 + $1.listenedSeconds } / 60.0).rounded())
            return WrappedTopItem(
                id: first.artist.lowercased(),
                title: first.artist,
                subtitle: "\(group.count) plays",
                artworkURL: group.compactMap { $0.artworkURL }.first,
                playCount: group.count,
                minutes: mins
            )
        }.sorted { $0.minutes > $1.minutes }

        let albumGroups = Dictionary(grouping: filtered) { "\($0.album.lowercased())|\($0.artist.lowercased())" }
        let topAlbums = albumGroups.values.compactMap { group -> WrappedTopItem? in
            guard let first = group.first else { return nil }
            let mins = Int((group.reduce(0.0) { $0 + $1.listenedSeconds } / 60.0).rounded())
            return WrappedTopItem(
                id: "\(first.album)|\(first.artist)",
                title: first.album.isEmpty ? "Single" : first.album,
                subtitle: first.artist,
                artworkURL: group.compactMap { $0.artworkURL }.first,
                playCount: group.count,
                minutes: mins
            )
        }.sorted { $0.playCount > $1.playCount }

        return WrappedData(
            periodLabel: label,
            totalMinutes: totalMinutes,
            totalPlays: filtered.count,
            activeDays: activeDays,
            longestStreakDays: longestStreak,
            peakHour: peakHour,
            uniqueSongs: songGroups.count,
            uniqueArtists: artistGroups.count,
            personality: personality,
            topSongs: Array(topSongs.prefix(10)),
            topArtists: Array(topArtists.prefix(10)),
            topAlbums: Array(topAlbums.prefix(8)),
            hourlyCounts: hourly,
            weekdayMinutes: weekdaySeconds.map { Int(($0 / 60.0).rounded()) }
        )
    }

    private static func computeLongestStreak(sortedDays: [Date], calendar: Calendar) -> Int {
        guard !sortedDays.isEmpty else { return 0 }
        var best = 1
        var current = 1
        for i in 1..<sortedDays.count {
            let diff = calendar.dateComponents([.day], from: sortedDays[i - 1], to: sortedDays[i]).day ?? 0
            if diff == 1 {
                current += 1
                best = max(best, current)
            } else if diff > 1 {
                current = 1
            }
        }
        return best
    }

    private static func personalityFor(peakHour: Int) -> WrappedPersonality {
        switch peakHour {
        case 5...7: return .sunriseStarter
        case 8...11: return .morningMover
        case 12...16: return .afternoonGroover
        case 17...19: return .goldenHour
        case 20...23: return .nightOwl
        default: return .afterHours
        }
    }
}
