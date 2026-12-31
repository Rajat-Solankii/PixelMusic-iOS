import Foundation

/// Mirrors Android `SpotifyLoginUrls.kt` + lightweight Spotify web-session playlist fetcher.
enum SpotifyLoginURLs {
    static let loginURL = URL(string: "https://accounts.spotify.com/en/login")!

    static func isPostAuth(_ urlString: String?) -> Bool {
        guard let urlString, !urlString.isEmpty else { return false }
        let statusPattern = "^https://accounts\\.spotify\\.com/(?:[^/]+/)?status(?:\\?.*)?$"
        if urlString.range(of: statusPattern, options: .regularExpression) != nil {
            return true
        }
        guard urlString.hasPrefix("https://accounts.spotify.com/") else { return false }
        let anonPattern = "^https://accounts\\.spotify\\.com/(?:[^/]+/)?(?:login|signup|sign-up|reset-password|password-reset)(?:[/?#].*)?$"
        return urlString.range(of: anonPattern, options: .regularExpression) == nil
    }
}

enum SpotifyService {
    private static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15"

    private struct WebTokenResponse: Decodable {
        let accessToken: String?
    }

    private struct ProfileResponse: Decodable {
        let displayName: String?
        let id: String?

        enum CodingKeys: String, CodingKey {
            case displayName = "display_name"
            case id
        }
    }

    private struct PlaylistsResponse: Decodable {
        let items: [RawPlaylist]
    }

    private struct RawPlaylist: Decodable {
        let id: String
        let name: String
        let tracks: RawPlaylistTracksCount?
        let images: [RawImage]?
    }

    private struct RawPlaylistTracksCount: Decodable {
        let total: Int?
    }

    private struct RawImage: Decodable {
        let url: String?
    }

    private struct PlaylistTracksResponse: Decodable {
        let items: [RawTrackItem]
    }

    private struct RawTrackItem: Decodable {
        let track: RawSpotifyTrack?
    }

    private struct RawSpotifyTrack: Decodable {
        let id: String?
        let name: String?
        let durationMs: Int?
        let artists: [RawSpotifyArtist]?
        let album: RawSpotifyAlbum?

        enum CodingKeys: String, CodingKey {
            case id, name, artists, album
            case durationMs = "duration_ms"
        }
    }

    private struct RawSpotifyArtist: Decodable {
        let name: String?
    }

    private struct RawSpotifyAlbum: Decodable {
        let name: String?
        let images: [RawImage]?
    }

    static func fetchAccessToken(spDcCookie: String) async -> String? {
        let cookie = spDcCookie.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cookie.isEmpty,
              let url = URL(string: "https://open.spotify.com/get_access_token?reason=transport&productType=web_player") else {
            return nil
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue("sp_dc=\(cookie)", forHTTPHeaderField: "Cookie")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(WebTokenResponse.self, from: data) else {
            return nil
        }
        return decoded.accessToken
    }

    static func fetchProfileName(accessToken: String) async -> String? {
        guard let url = URL(string: "https://api.spotify.com/v1/me") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let profile = try? JSONDecoder().decode(ProfileResponse.self, from: data) else {
            return nil
        }
        return profile.displayName ?? profile.id
    }

    static func fetchPlaylists(accessToken: String) async -> [SpotifyPlaylistSummary] {
        guard let url = URL(string: "https://api.spotify.com/v1/me/playlists?limit=50") else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(PlaylistsResponse.self, from: data) else {
            return []
        }
        return decoded.items.map {
            SpotifyPlaylistSummary(
                id: $0.id,
                name: $0.name,
                trackCount: $0.tracks?.total ?? 0,
                artworkURL: $0.images?.first?.url
            )
        }
    }

    /// Fetches tracks from a Spotify playlist and matches each to playable 320 kbps JioSaavn audio.
    static func importPlaylistTracks(playlistId: String, accessToken: String, limit: Int = 25) async -> [Track] {
        guard let url = URL(string: "https://api.spotify.com/v1/playlists/\(playlistId)/tracks?limit=\(min(limit, 50))") else {
            return []
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(PlaylistTracksResponse.self, from: data) else {
            return []
        }

        var matched: [Track] = []
        for item in decoded.items {
            guard let t = item.track, let name = t.name, !name.isEmpty else { continue }
            let artist = t.artists?.compactMap(\.name).joined(separator: ", ") ?? ""
            if let results = try? await SaavnService.searchSongs(query: "\(name) \(artist)", limit: 2),
               let best = results.first {
                matched.append(best)
            }
        }
        return matched
    }
}
