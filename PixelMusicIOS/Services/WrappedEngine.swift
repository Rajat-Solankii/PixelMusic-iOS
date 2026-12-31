import Foundation

enum WrappedEngine {
    static func compute(events: [ListeningEvent], kind: WrappedPeriodKind, now: Date = Date()) -> WrappedData {
        let cal = Calendar.current
        let filtered: [ListeningEvent]
        let priorEvents: [ListeningEvent]
        let label: String
        let periodDays: Int

        switch kind {
        case .month:
            let comps = cal.dateComponents([.year, .month], from: now)
            let startOfMonth = cal.date(from: comps) ?? now
            filtered = events.filter {
                let ec = cal.dateComponents([.year, .month], from: $0.playedAt)
                return ec.year == comps.year && ec.month == comps.month
            }
            priorEvents = events.filter { $0.playedAt < startOfMonth }
            periodDays = cal.range(of: .day, in: .month, for: now)?.count ?? 30
            let df = DateFormatter()
            df.dateFormat = "MMMM yyyy"
            label = df.string(from: now)
        case .year:
            let year = cal.component(.year, from: now)
            let startOfYear = cal.date(from: DateComponents(year: year, month: 1, day: 1)) ?? now
            filtered = events.filter { cal.component(.year, from: $0.playedAt) == year }
            priorEvents = events.filter { $0.playedAt < startOfYear }
            periodDays = cal.range(of: .day, in: .year, for: now)?.count ?? 365
            label = "\(year)"
        case .allTime:
            filtered = events
            priorEvents = []
            let first = events.map(\.playedAt).min() ?? now
            periodDays = max(1, (cal.dateComponents([.day], from: first, to: now).day ?? 0) + 1)
            label = "All time"
        }

        let totalSeconds = filtered.reduce(0.0) { $0 + max(0, $1.listenedSeconds) }
        let totalMinutes = Int((totalSeconds / 60.0).rounded())

        let dayStarts = Set(filtered.map { cal.startOfDay(for: $0.playedAt) }).sorted()
        let activeDays = dayStarts.count
        let longestStreak = computeLongestStreak(sortedDays: dayStarts, calendar: cal)

        // Sessions: events separated by <= 30 minutes count as one session.
        let sortedEvents = filtered.sorted { $0.playedAt < $1.playedAt }
        var totalSessions = sortedEvents.isEmpty ? 0 : 1
        var longestSessionSeconds: Double = sortedEvents.first?.listenedSeconds ?? 0
        var currentSessionSeconds: Double = sortedEvents.first?.listenedSeconds ?? 0
        for i in sortedEvents.indices.dropFirst() {
            let gap = sortedEvents[i].playedAt.timeIntervalSince(sortedEvents[i - 1].playedAt)
            if gap <= 1800 {
                currentSessionSeconds += max(0, sortedEvents[i].listenedSeconds)
            } else {
                totalSessions += 1
                currentSessionSeconds = max(0, sortedEvents[i].listenedSeconds)
            }
            longestSessionSeconds = max(longestSessionSeconds, currentSessionSeconds)
        }

        let priorTrackIds = Set(priorEvents.map(\.trackId))
        let uniqueInPeriod = Set(filtered.map(\.trackId))
        let discoveredSongs = kind == .allTime ? uniqueInPeriod.count : uniqueInPeriod.subtracting(priorTrackIds).count

        var hourly = Array(repeating: 0, count: 24)
        var weekdaySeconds = Array(repeating: 0.0, count: 7) // Mon...Sun
        var dayparts = [0.0, 0.0, 0.0, 0.0] // Morning, Afternoon, Evening, Night
        for event in filtered {
            let h = cal.component(.hour, from: event.playedAt)
            if (0..<24).contains(h) {
                hourly[h] += 1
                switch h {
                case 5..<12: dayparts[0] += 1
                case 12..<17: dayparts[1] += 1
                case 17..<21: dayparts[2] += 1
                default: dayparts[3] += 1
                }
            }
            let wd = cal.component(.weekday, from: event.playedAt)
            let monIndex = (wd + 5) % 7
            if (0..<7).contains(monIndex) { weekdaySeconds[monIndex] += max(0, event.listenedSeconds) }
        }
        let dpTotal = max(dayparts.reduce(0, +), 1)
        let daypartShares = dayparts.map { $0 / dpTotal }
        let peakHour = hourly.enumerated().max(by: { $0.element < $1.element })?.offset ?? 20
        let weekdayNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        let loudestIndex = weekdaySeconds.enumerated().max(by: { $0.element < $1.element })?.offset ?? 0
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

        let topGenres = inferVibeGenres(from: filtered, daypartShares: daypartShares)

        return WrappedData(
            periodLabel: label,
            totalMinutes: totalMinutes,
            totalPlays: filtered.count,
            activeDays: activeDays,
            totalDaysInPeriod: periodDays,
            longestStreakDays: longestStreak,
            totalSessions: totalSessions,
            longestSessionMinutes: Int((longestSessionSeconds / 60.0).rounded()),
            discoveredSongs: discoveredSongs,
            peakHour: peakHour,
            loudestWeekday: weekdayNames[loudestIndex],
            uniqueSongs: songGroups.count,
            uniqueArtists: artistGroups.count,
            personality: personality,
            topSongs: Array(topSongs.prefix(10)),
            topArtists: Array(topArtists.prefix(10)),
            topAlbums: Array(topAlbums.prefix(8)),
            topGenres: topGenres,
            hourlyCounts: hourly,
            weekdayMinutes: weekdaySeconds.map { Int(($0 / 60.0).rounded()) },
            daypartShares: daypartShares
        )
    }

    /// Lightweight offline sound profile derived from title/artist keywords + listening time distribution.
    private static func inferVibeGenres(from events: [ListeningEvent], daypartShares: [Double]) -> [WrappedGenreItem] {
        guard !events.isEmpty else { return [] }
        var buckets: [String: Double] = [:]
        let rules: [(String, [String])] = [
            ("Lo-Fi & Chill", ["lofi", "lo-fi", "chill", "ambient", "acoustic", "rain", "sleep"]),
            ("Hip-Hop & Rap", ["rap", "hip hop", "trap", "sidhu", "moose", "drake", "kanye", "kendrick", "seedhe", "raftaar"]),
            ("Punjabi", ["punjabi", "diljit", "karan", "aujla", "ap dhillon", "shubh", "talwiinder"]),
            ("Pop & Dance", ["pop", "remix", "dance", "club", "party", "weeknd", "taylor", "dua"]),
            ("Indie & Alt", ["indie", "alt", "band", "rock", "guitar"]),
            ("Romantic & Soul", ["love", "ishq", "pyar", "arijit", "dil", "heart", "soul", "r&b"]),
        ]
        for event in events {
            let text = "\(event.title) \(event.artist) \(event.album)".lowercased()
            var matched = false
            for (name, keys) in rules {
                if keys.contains(where: { text.contains($0) }) {
                    buckets[name, default: 0] += 1
                    matched = true
                }
            }
            if !matched {
                if daypartShares[3] > 0.35 {
                    buckets["Late Night", default: 0] += 1
                } else {
                    buckets["Modern Pop", default: 0] += 1
                }
            }
        }
        let total = max(buckets.values.reduce(0, +), 1)
        return buckets.map { WrappedGenreItem(name: $0.key, percent: ($0.value / total) * 100.0) }
            .sorted { $0.percent > $1.percent }
            .prefix(5)
            .map { $0 }
    }

    private static func computeLongestStreak(sortedDays: [Date], calendar: Calendar) -> Int {
        guard !sortedDays.isEmpty else { return 0 }
        var best = 1
        var current = 1
        for i in sortedDays.indices.dropFirst() {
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
