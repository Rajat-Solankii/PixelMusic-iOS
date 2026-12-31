import Foundation

enum InnerTubeSearchFilter: String, CaseIterable, Identifiable {
    case all
    case songs
    case albums
    case artists
    case playlists

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "All"
        case .songs: return "Songs"
        case .albums: return "Albums"
        case .artists: return "Artists"
        case .playlists: return "Playlists"
        }
    }

    var params: String? {
        switch self {
        case .all: return nil
        case .songs: return "EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D"
        case .albums: return "EgWKAQIYAWoKEAkQBRAKEAMQBA%3D%3D"
        case .artists: return "EgWKAQIgAWoKEAkQBRAKEAMQBA%3D%3D"
        case .playlists: return "EgWKAQIoAWoKEAkQBRAKEAMQBA%3D%3D"
        }
    }
}

struct InnerTubeBrowseCollection: Identifiable, Equatable {
    let id: String
    let browseId: String
    let title: String
    let subtitle: String
    let artworkURL: String?
    let kind: String // "album", "artist", "playlist"
}

enum InnerTubeEngine {
    private static let musicAPI = "https://music.youtube.com/youtubei/v1"
    private static let origin = "https://music.youtube.com"
    private static let defaultKey = "AIzaSyC9XL3ZjWddXya6X74dJoCTL-WEYFDNX30"
    private static let defaultVersion = "1.20260707.12.00"
    private static let userAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0"

    private static let lock = NSLock()
    private static var shelfCache: [String: (expires: Date, shelves: [ExploreShelf])] = [:]
    private static var searchCache: [String: (expires: Date, tracks: [Track])] = [:]
    private static let cacheTTL: TimeInterval = 10 * 60

    static func browseShelves(browseId: String, region: String = "IN", language: String = "en") async -> [ExploreShelf] {
        let key = "\(browseId)|\(region)|\(language)"
        lock.lock()
        if let hit = shelfCache[key], hit.expires > Date() {
            lock.unlock()
            return hit.shelves
        }
        lock.unlock()

        let payload: [String: Any] = [
            "context": clientContext(region: region, language: language),
            "browseId": browseId
        ]
        guard let root = await postJSON(endpoint: "browse", payload: payload) else { return [] }
        let shelves = parseShelves(from: root)
        if !shelves.isEmpty {
            lock.lock()
            if shelfCache.count > 24 { shelfCache.removeAll() }
            shelfCache[key] = (Date().addingTimeInterval(cacheTTL), shelves)
            lock.unlock()
        }
        return shelves
    }

    static func search(
        query: String,
        filter: InnerTubeSearchFilter = .songs,
        region: String = "IN",
        language: String = "en"
    ) async -> [Track] {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return [] }
        let key = "\(clean.lowercased())|\(filter.rawValue)|\(region)|\(language)"
        lock.lock()
        if let hit = searchCache[key], hit.expires > Date() {
            lock.unlock()
            return hit.tracks
        }
        lock.unlock()

        var payload: [String: Any] = [
            "context": clientContext(region: region, language: language),
            "query": clean
        ]
        if let params = filter.params?.removingPercentEncoding {
            payload["params"] = params
        }
        guard let root = await postJSON(endpoint: "search", payload: payload) else { return [] }
        let tracks = parseSearchTracks(from: root)
        if !tracks.isEmpty {
            lock.lock()
            if searchCache.count > 48 { searchCache.removeAll() }
            searchCache[key] = (Date().addingTimeInterval(cacheTTL), tracks)
            lock.unlock()
        }
        return tracks
    }

    static func fetchCollectionTracks(browseId: String, region: String = "IN", language: String = "en") async -> [Track] {
        let payload: [String: Any] = [
            "context": clientContext(region: region, language: language),
            "browseId": browseId
        ]
        guard let root = await postJSON(endpoint: "browse", payload: payload) else { return [] }
        return parseSearchTracks(from: root)
    }

    static func searchCollections(
        query: String,
        filter: InnerTubeSearchFilter,
        region: String = "IN",
        language: String = "en"
    ) async -> [InnerTubeBrowseCollection] {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return [] }
        var payload: [String: Any] = [
            "context": clientContext(region: region, language: language),
            "query": clean
        ]
        if let params = filter.params?.removingPercentEncoding {
            payload["params"] = params
        }
        guard let root = await postJSON(endpoint: "search", payload: payload) else { return [] }
        return parseCollections(from: root)
    }

    static func parseShelves(from root: Any) -> [ExploreShelf] {
        var shelfObjects: [[String: Any]] = []
        collectDicts(root, key: "musicCarouselShelfRenderer", into: &shelfObjects)
        var shelves: [ExploreShelf] = []

        for (sIdx, shelf) in shelfObjects.prefix(8).enumerated() {
            let header = (shelf["header"] as? [String: Any])?["musicCarouselShelfBasicHeaderRenderer"] as? [String: Any]
            let title = extractRunsText(header?["title"] as? [String: Any]) ?? "Featured"
            let contents = shelf["contents"] as? [[String: Any]] ?? []
            var tracks: [Track] = []
            for item in contents.prefix(16) {
                if let twoRow = item["musicTwoRowItemRenderer"] as? [String: Any],
                   let t = parseTrack(from: twoRow, isList: false) {
                    tracks.append(t)
                } else if let list = item["musicResponsiveListItemRenderer"] as? [String: Any],
                          let t = parseTrack(from: list, isList: true) {
                    tracks.append(t)
                }
            }
            if !tracks.isEmpty {
                shelves.append(ExploreShelf(id: "yt_\(sIdx)_\(title)", title: title, tracks: tracks, sourceLabel: "YouTube Music"))
            }
        }
        return shelves
    }

    static func parseSearchTracks(from root: Any) -> [Track] {
        var rows: [[String: Any]] = []
        collectDicts(root, key: "musicResponsiveListItemRenderer", into: &rows)
        var seen = Set<String>()
        var tracks: [Track] = []
        for row in rows.prefix(35) {
            guard let track = parseTrack(from: row, isList: true),
                  seen.insert(track.id).inserted else {
                continue
            }
            tracks.append(track)
        }
        return tracks
    }

    static func parseCollections(from root: Any) -> [InnerTubeBrowseCollection] {
        var items: [[String: Any]] = []
        collectDicts(root, key: "musicTwoRowItemRenderer", into: &items)
        var results: [InnerTubeBrowseCollection] = []
        var seen = Set<String>()
        for dict in items.prefix(24) {
            guard let nav = dict["navigationEndpoint"] as? [String: Any],
                  let browse = nav["browseEndpoint"] as? [String: Any],
                  let browseId = browse["browseId"] as? String,
                  !browseId.isEmpty,
                  seen.insert(browseId).inserted,
                  let title = extractRunsText(dict["title"] as? [String: Any]) else {
                continue
            }
            let subtitle = extractRunsText(dict["subtitle"] as? [String: Any]) ?? ""
            let art = extractBestThumbnail(from: dict)
            let kind: String
            if browseId.hasPrefix("MPREb") { kind = "album" }
            else if browseId.hasPrefix("UC") { kind = "artist" }
            else { kind = "playlist" }
            results.append(InnerTubeBrowseCollection(
                id: browseId,
                browseId: browseId,
                title: title,
                subtitle: subtitle,
                artworkURL: art,
                kind: kind
            ))
        }
        return results
    }

    static func clearCache() {
        lock.lock()
        shelfCache.removeAll()
        searchCache.removeAll()
        lock.unlock()
    }

    private static func clientContext(region: String, language: String) -> [String: Any] {
        [
            "client": [
                "clientName": "WEB_REMIX",
                "clientVersion": defaultVersion,
                "hl": language,
                "gl": region
            ]
        ]
    }

    private static func postJSON(endpoint: String, payload: [String: Any]) async -> Any? {
        guard let url = URL(string: "\(musicAPI)/\(endpoint)?key=\(defaultKey)"),
              let body = try? JSONSerialization.data(withJSONObject: payload) else {
            return nil
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 10
        req.httpBody = body
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue(origin, forHTTPHeaderField: "Origin")
        req.setValue("\(origin)/", forHTTPHeaderField: "Referer")

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }
        return json
    }

    private static func parseTrack(from dict: [String: Any], isList: Bool) -> Track? {
        let title: String?
        let subtitle: String?
        if isList {
            let flex = dict["flexColumns"] as? [[String: Any]] ?? []
            let firstCol = (flex.first?["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"] as? [String: Any]
            let secondCol = flex.count > 1 ? ((flex[1]["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"] as? [String: Any]) : nil
            title = extractRunsText(firstCol)
            subtitle = extractRunsText(secondCol)
        } else {
            title = extractRunsText(dict["title"] as? [String: Any])
            subtitle = extractRunsText(dict["subtitle"] as? [String: Any])
        }
        guard let cleanTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanTitle.isEmpty else {
            return nil
        }
        let parts = (subtitle ?? "").components(separatedBy: "•").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let artist = parts.first(where: { !$0.isEmpty && !["song", "video", "album", "single", "ep"].contains($0.lowercased()) }) ?? "YouTube Music"
        let durationSeconds = parts.compactMap(parseDurationText).last ?? 0
        let art = extractBestThumbnail(from: dict)
        let videoId = ((dict["playlistItemData"] as? [String: Any])?["videoId"] as? String)
            ?? (((dict["navigationEndpoint"] as? [String: Any])?["watchEndpoint"] as? [String: Any])?["videoId"] as? String)
            ?? (((dict["overlay"] as? [String: Any])?["musicItemThumbnailOverlayRenderer"] as? [String: Any])
                .flatMap { ($0["content"] as? [String: Any])?["musicPlayButtonRenderer"] as? [String: Any] }
                .flatMap { ($0["playNavigationEndpoint"] as? [String: Any])?["watchEndpoint"] as? [String: Any] }
                .flatMap { $0["videoId"] as? String })
            ?? "\(cleanTitle.lowercased())|\(artist.lowercased())"

        return Track(
            id: "yt_\(videoId)",
            title: cleanTitle,
            artist: artist,
            durationSeconds: durationSeconds,
            artworkURL: art,
            streamURLs: nil,
            source: .online
        )
    }

    private static func parseDurationText(_ raw: String) -> Double? {
        let parts = raw.split(separator: ":").compactMap { Double($0) }
        guard parts.count == 2 || parts.count == 3 else { return nil }
        if parts.count == 2 { return parts[0] * 60 + parts[1] }
        return parts[0] * 3600 + parts[1] * 60 + parts[2]
    }

    private static func extractRunsText(_ node: [String: Any]?) -> String? {
        guard let runs = node?["runs"] as? [[String: Any]] else { return nil }
        let joined = runs.compactMap { $0["text"] as? String }.joined()
        return joined.isEmpty ? nil : joined
    }

    private static func extractBestThumbnail(from root: Any) -> String? {
        var arrays: [[[String: Any]]] = []
        func walk(_ node: Any) {
            if let dict = node as? [String: Any] {
                if let thumbs = dict["thumbnails"] as? [[String: Any]], !thumbs.isEmpty {
                    arrays.append(thumbs)
                }
                for val in dict.values { walk(val) }
            } else if let arr = node as? [Any] {
                for item in arr { walk(item) }
            }
        }
        walk(root)
        guard let best = arrays.first?.last?["url"] as? String else { return nil }
        return best.hasPrefix("//") ? "https:\(best)" : best
    }

    private static func collectDicts(_ node: Any, key: String, into output: inout [[String: Any]]) {
        if let dict = node as? [String: Any] {
            for (k, v) in dict {
                if k == key, let child = v as? [String: Any] {
                    output.append(child)
                }
                collectDicts(v, key: key, into: &output)
            }
        } else if let arr = node as? [Any] {
            for item in arr { collectDicts(item, key: key, into: &output) }
        }
    }
}
