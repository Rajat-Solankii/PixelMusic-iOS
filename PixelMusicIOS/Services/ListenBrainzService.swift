import Foundation

enum ListenBrainzService {
    private static let apiBase = "https://api.listenbrainz.org"
    private static let userAgent = "PixelMusic-iOS/1.0 (https://pixelmusic.me)"

    private struct ValidateResponse: Decodable {
        let valid: Bool?
        let userName: String?

        enum CodingKeys: String, CodingKey {
            case valid
            case userName = "user_name"
        }
    }

    static func validateToken(_ rawToken: String) async -> Result<String, Error> {
        let token = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty, let url = URL(string: "\(apiBase)/1/validate-token") else {
            return .failure(NSError(domain: "ListenBrainz", code: 400, userInfo: [NSLocalizedDescriptionKey: "Enter a valid ListenBrainz user token."]))
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue("Token \(token)", forHTTPHeaderField: "Authorization")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return .failure(NSError(domain: "ListenBrainz", code: 401, userInfo: [NSLocalizedDescriptionKey: "Token rejected by ListenBrainz."]))
            }
            let decoded = try JSONDecoder().decode(ValidateResponse.self, from: data)
            guard decoded.valid == true, let name = decoded.userName, !name.isEmpty else {
                return .failure(NSError(domain: "ListenBrainz", code: 401, userInfo: [NSLocalizedDescriptionKey: "This token is not valid."]))
            }
            return .success(name)
        } catch {
            return .failure(error)
        }
    }

    static func submitPlayingNow(token: String, track: Track) async {
        await submit(listenType: "playing_now", token: token, track: track, listenedAt: nil)
    }

    static func submitListen(token: String, track: Track, listenedAt: Date = Date()) async {
        await submit(listenType: "single", token: token, track: track, listenedAt: Int(listenedAt.timeIntervalSince1970))
    }

    private static func submit(listenType: String, token: String, track: Track, listenedAt: Int?) async {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: "\(apiBase)/1/submit-listens") else { return }

        var additionalInfo: [String: Any] = [
            "media_player": "PixelMusic iOS",
            "submission_client": "PixelMusic iOS"
        ]
        if track.durationSeconds > 0 {
            additionalInfo["duration_ms"] = Int(track.durationSeconds * 1000)
        }

        var metadata: [String: Any] = [
            "artist_name": track.displayArtist,
            "track_name": track.title,
            "additional_info": additionalInfo
        ]
        if !track.album.isEmpty {
            metadata["release_name"] = track.album
        }

        var listenObj: [String: Any] = ["track_metadata": metadata]
        if let listenedAt { listenObj["listened_at"] = listenedAt }

        let body: [String: Any] = [
            "listen_type": listenType,
            "payload": [listenObj]
        ]

        guard let payload = try? JSONSerialization.data(withJSONObject: body) else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 10
        req.httpBody = payload
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Token \(trimmed)", forHTTPHeaderField: "Authorization")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        _ = try? await URLSession.shared.data(for: req)
    }
}
