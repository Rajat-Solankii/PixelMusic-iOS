import Foundation

/// Fetches real YouTube Music browse shelves (`FEmusic_home`, `FEmusic_charts`, `FEmusic_new_releases`)
/// via InnerTube REST API (same endpoint & web config as Android `FeedInnerTubeApi.kt`).
enum YouTubeMusicService {
    private static let musicAPI = "https://music.youtube.com/youtubei/v1"
    private static let origin = "https://music.youtube.com"
    private static let fallbackKey = "AIzaSyC9XL3ZjWddXya6X74dJoCTL-WEYFDNX30"
    private static let fallbackVersion = "1.20260707.12.00"
    private static let userAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0"

    static func fetchBrowseShelves(browseId: String = "FEmusic_charts") async -> [ExploreShelf] {
        guard let url = URL(string: "\(musicAPI)/browse?key=\(fallbackKey)") else { return [] }
        let payload: [String: Any] = [
            "context": [
                "client": [
                    "clientName": "WEB_REMIX",
                    "clientVersion": fallbackVersion,
                    "hl": "en",
                    "gl": "IN"
                ]
            ],
            "browseId": browseId
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else { return [] }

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
              let root = try? JSONSerialization.jsonObject(with: data) else {
            return []
        }

        return parseShelves(from: root)
    }

    private static func parseShelves(from root: Any) -> [ExploreShelf] {
        var shelfObjects: [[String: Any]] = []
        collectDicts(root, key: "musicCarouselShelfRenderer", into: &shelfObjects)
        var shelves: [ExploreShelf] = []

        for (sIdx, shelf) in shelfObjects.prefix(6).enumerated() {
            let header = (shelf["header"] as? [String: Any])?["musicCarouselShelfBasicHeaderRenderer"] as? [String: Any]
            let title = extractRunsText((header?["title"] as? [String: Any])) ?? "Featured"
            let contents = shelf["contents"] as? [[String: Any]] ?? []
            var tracks: [Track] = []
            for item in contents.prefix(12) {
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
        let artist = (subtitle ?? "")
            .components(separatedBy: "•")
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "YouTube Music"
        let art = extractBestThumbnail(from: dict)
        let videoId = ((dict["playlistItemData"] as? [String: Any])?["videoId"] as? String)
            ?? (((dict["navigationEndpoint"] as? [String: Any])?["watchEndpoint"] as? [String: Any])?["videoId"] as? String)
            ?? UUID().uuidString

        return Track(
            id: "yt_\(videoId)",
            title: cleanTitle,
            artist: artist.isEmpty ? "YouTube Music" : artist,
            artworkURL: art,
            streamURLs: nil, // Resolved smoothly to JioSaavn 320 kbps AAC when tapped
            source: .online
        )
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
