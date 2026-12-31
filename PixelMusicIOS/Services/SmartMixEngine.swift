import Foundation

enum SmartMixEngine {
    static func generateMix(
        mood: SmartMixMood,
        targetCount: Int,
        includeDiscovery: Bool,
        library: [Track],
        events: [ListeningEvent]
    ) async -> [Track] {
        guard targetCount > 0 else { return [] }
        let playCounts = Dictionary(grouping: events, by: \.trackId).mapValues(\.count)
        let localCandidates = library.sorted { (playCounts[$0.id] ?? 0) > (playCounts[$1.id] ?? 0) }
        var seen = Set<String>()
        var result: [Track] = []

        // Pick mood-matching library tracks first.
        let keywords = mood.searchTerms.flatMap { $0.lowercased().split(separator: " ").map(String.init) }
        for track in localCandidates where track.streamURLs != nil || track.source == .local {
            let haystack = "\(track.title) \(track.displayArtist) \(track.displayAlbum)".lowercased()
            if keywords.contains(where: { haystack.contains($0) }) && seen.insert(track.normalizedSignature).inserted {
                result.append(track)
            }
            if result.count >= (includeDiscovery ? max(1, targetCount / 2) : targetCount) { break }
        }

        // Fill remaining slots with online discovery (or top mood queries).
        if includeDiscovery && result.count < targetCount {
            for term in mood.searchTerms {
                let online = (try? await SaavnService.searchSongs(query: term, limit: 15)) ?? []
                for track in online {
                    if seen.insert(track.normalizedSignature).inserted {
                        result.append(track)
                    }
                    if result.count >= targetCount { break }
                }
                if result.count >= targetCount { break }
            }
        }

        for track in localCandidates where result.count < targetCount {
            if seen.insert(track.normalizedSignature).inserted { result.append(track) }
        }
        return Array(result.prefix(targetCount))
    }

    static func buildDailyMixes(from events: [ListeningEvent], library: [Track]) -> [DailyMixBundle] {
        let artistPlays = Dictionary(grouping: events) { $0.artist }
            .sorted { $0.value.count > $1.value.count }
            .prefix(4)

        var bundles: [DailyMixBundle] = []
        for (idx, entry) in artistPlays.enumerated() {
            let artist = entry.key
            let tracks = library.filter { $0.displayArtist.localizedCaseInsensitiveContains(artist) }
            guard !tracks.isEmpty else { continue }
            bundles.append(
                DailyMixBundle(
                    id: "daily_\(idx)_\(artist.lowercased())",
                    title: "Daily Mix \(idx + 1)",
                    subtitle: artist,
                    seedArtist: artist,
                    artworkURL: tracks.first?.resolvedArtworkURL(),
                    tracks: tracks
                )
            )
        }
        return bundles
    }
}
