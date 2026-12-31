import Foundation
import CryptoKit
import Combine

// MARK: - Navidrome / OpenSubsonic Client

enum NavidromeClient {
    static let passwordAccount = "navidrome_password"

    static func normalizedServerURL(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    static func md5Hex(_ input: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func makeQueryItems(username: String, password: String, salt: String = UUID().uuidString.prefix(8).lowercased(), extra: [URLQueryItem] = []) -> [URLQueryItem] {
        let token = md5Hex(password + salt)
        var items = [
            URLQueryItem(name: "u", value: username),
            URLQueryItem(name: "t", value: token),
            URLQueryItem(name: "s", value: salt),
            URLQueryItem(name: "v", value: "1.16.1"),
            URLQueryItem(name: "c", value: "PixelMusicIOS"),
            URLQueryItem(name: "f", value: "json")
        ]
        items.append(contentsOf: extra)
        return items
    }

    static func streamURL(serverURL: String, username: String, password: String, songId: String) -> URL? {
        guard var comps = URLComponents(string: "\(normalizedServerURL(serverURL))/rest/stream.view") else { return nil }
        comps.queryItems = makeQueryItems(username: username, password: password, extra: [URLQueryItem(name: "id", value: songId)])
        return comps.url
    }

    static func coverArtURL(serverURL: String, username: String, password: String, artId: String) -> String? {
        guard var comps = URLComponents(string: "\(normalizedServerURL(serverURL))/rest/getCoverArt.view") else { return nil }
        comps.queryItems = makeQueryItems(username: username, password: password, extra: [
            URLQueryItem(name: "id", value: artId),
            URLQueryItem(name: "size", value: "512")
        ])
        return comps.url?.absoluteString
    }

    static func ping(serverURL: String, username: String, password: String) async -> Result<String, Error> {
        let base = normalizedServerURL(serverURL)
        guard base.lowercased().hasPrefix("https://") || base.lowercased().hasPrefix("http://"),
              var comps = URLComponents(string: "\(base)/rest/ping.view") else {
            return .failure(NSError(domain: "Navidrome", code: 400, userInfo: [NSLocalizedDescriptionKey: "Enter a valid server URL."]))
        }
        comps.queryItems = makeQueryItems(username: username, password: password)
        guard let url = comps.url else {
            return .failure(NSError(domain: "Navidrome", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid server URL."]))
        }
        do {
            let (data, resp) = try await URLSession.shared.data(from: url)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let sub = root["subsonic-response"] as? [String: Any] else {
                return .failure(NSError(domain: "Navidrome", code: 502, userInfo: [NSLocalizedDescriptionKey: "Unexpected server response."]))
            }
            if (sub["status"] as? String) == "ok" {
                let serverVersion = (sub["serverVersion"] as? String) ?? (sub["version"] as? String) ?? "OpenSubsonic"
                return .success(serverVersion)
            }
            let errMsg = ((sub["error"] as? [String: Any])?["message"] as? String) ?? "Authentication failed."
            return .failure(NSError(domain: "Navidrome", code: 401, userInfo: [NSLocalizedDescriptionKey: errMsg]))
        } catch {
            return .failure(error)
        }
    }

    static func searchSongs(serverURL: String, username: String, password: String, query: String, count: Int = 40) async -> [Track] {
        guard var comps = URLComponents(string: "\(normalizedServerURL(serverURL))/rest/search3.view") else { return [] }
        comps.queryItems = makeQueryItems(username: username, password: password, extra: [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "songCount", value: String(count)),
            URLQueryItem(name: "albumCount", value: "0"),
            URLQueryItem(name: "artistCount", value: "0")
        ])
        guard let url = comps.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sub = root["subsonic-response"] as? [String: Any],
              let search = sub["searchResult3"] as? [String: Any],
              let songs = search["song"] as? [[String: Any]] else {
            return []
        }
        return songs.compactMap { parseSong($0, serverURL: serverURL, username: username, password: password) }
    }

    static func recentSongs(serverURL: String, username: String, password: String) async -> [Track] {
        guard var comps = URLComponents(string: "\(normalizedServerURL(serverURL))/rest/getRandomSongs.view") else { return [] }
        comps.queryItems = makeQueryItems(username: username, password: password, extra: [
            URLQueryItem(name: "size", value: "40")
        ])
        guard let url = comps.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sub = root["subsonic-response"] as? [String: Any],
              let list = sub["randomSongs"] as? [String: Any],
              let songs = list["song"] as? [[String: Any]] else {
            return []
        }
        return songs.compactMap { parseSong($0, serverURL: serverURL, username: username, password: password) }
    }

    private static func parseSong(_ dict: [String: Any], serverURL: String, username: String, password: String) -> Track? {
        guard let id = dict["id"] as? String,
              let title = dict["title"] as? String,
              let stream = streamURL(serverURL: serverURL, username: username, password: password, songId: id) else {
            return nil
        }
        let artId = dict["coverArt"] as? String
        let artURL = artId.flatMap { coverArtURL(serverURL: serverURL, username: username, password: password, artId: $0) }
        return Track(
            id: "subsonic_\(id)",
            title: title,
            artist: (dict["artist"] as? String) ?? "Unknown Artist",
            album: (dict["album"] as? String) ?? "",
            durationSeconds: (dict["duration"] as? Double) ?? Double((dict["duration"] as? Int) ?? 0),
            artworkURL: artURL,
            streamURLs: ["320kbps": stream.absoluteString, "160kbps": stream.absoluteString, "96kbps": stream.absoluteString],
            source: .online,
            year: (dict["year"] as? Int).map(String.init)
        )
    }
}

// MARK: - Jellyfin Client

enum JellyfinClient {
    static let tokenAccount = "jellyfin_token"

    struct AuthResult: Equatable {
        let userId: String
        let userName: String
        let accessToken: String
    }

    static func normalizedServerURL(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    static func streamURL(serverURL: String, itemId: String, token: String) -> URL? {
        guard var comps = URLComponents(string: "\(normalizedServerURL(serverURL))/Audio/\(itemId)/stream") else { return nil }
        comps.queryItems = [
            URLQueryItem(name: "static", value: "true"),
            URLQueryItem(name: "api_key", value: token)
        ]
        return comps.url
    }

    static func imageURL(serverURL: String, itemId: String) -> String? {
        "\(normalizedServerURL(serverURL))/Items/\(itemId)/Images/Primary?maxWidth=512"
    }

    static func authenticate(serverURL: String, username: String, password: String) async -> Result<AuthResult, Error> {
        let base = normalizedServerURL(serverURL)
        guard base.lowercased().hasPrefix("https://") || base.lowercased().hasPrefix("http://"),
              let url = URL(string: "\(base)/Users/AuthenticateByName") else {
            return .failure(NSError(domain: "Jellyfin", code: 400, userInfo: [NSLocalizedDescriptionKey: "Enter a valid Jellyfin server URL."]))
        }
        let body: [String: String] = ["Username": username, "Pw": password]
        guard let dataBody = try? JSONSerialization.data(withJSONObject: body) else {
            return .failure(NSError(domain: "Jellyfin", code: 400, userInfo: [NSLocalizedDescriptionKey: "Could not encode credentials."]))
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 10
        req.httpBody = dataBody
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("MediaBrowser Client=\"PixelMusic iOS\", Device=\"iPhone\", DeviceId=\"pixelmusic-ios\", Version=\"1.0.0\"", forHTTPHeaderField: "X-Emby-Authorization")

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let token = obj["AccessToken"] as? String,
                  let user = obj["User"] as? [String: Any],
                  let userId = user["Id"] as? String else {
                return .failure(NSError(domain: "Jellyfin", code: 401, userInfo: [NSLocalizedDescriptionKey: "Invalid username, password, or server URL."]))
            }
            return .success(AuthResult(
                userId: userId,
                userName: (user["Name"] as? String) ?? username,
                accessToken: token
            ))
        } catch {
            return .failure(error)
        }
    }

    static func fetchAudioItems(serverURL: String, userId: String, token: String, search: String = "", limit: Int = 50) async -> [Track] {
        guard var comps = URLComponents(string: "\(normalizedServerURL(serverURL))/Users/\(userId)/Items") else { return [] }
        var queryItems = [
            URLQueryItem(name: "IncludeItemTypes", value: "Audio"),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "SortBy", value: "SortName"),
            URLQueryItem(name: "Limit", value: String(limit)),
            URLQueryItem(name: "Fields", value: "Artists,Album,RunTimeTicks,ProductionYear")
        ]
        if !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            queryItems.append(URLQueryItem(name: "SearchTerm", value: search))
        }
        comps.queryItems = queryItems
        guard let url = comps.url else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue("MediaBrowser Token=\"\(token)\"", forHTTPHeaderField: "X-Emby-Authorization")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = obj["Items"] as? [[String: Any]] else {
            return []
        }
        return items.compactMap { item in
            guard let id = item["Id"] as? String,
                  let name = item["Name"] as? String,
                  let stream = streamURL(serverURL: serverURL, itemId: id, token: token) else {
                return nil
            }
            let artists = (item["Artists"] as? [String])?.joined(separator: ", ") ?? (item["AlbumArtist"] as? String) ?? "Unknown Artist"
            let ticks = (item["RunTimeTicks"] as? NSNumber)?.doubleValue ?? 0
            let seconds = ticks / 10_000_000.0
            return Track(
                id: "jellyfin_\(id)",
                title: name,
                artist: artists,
                album: (item["Album"] as? String) ?? "",
                durationSeconds: seconds,
                artworkURL: imageURL(serverURL: serverURL, itemId: id),
                streamURLs: ["320kbps": stream.absoluteString, "160kbps": stream.absoluteString, "96kbps": stream.absoluteString],
                source: .online,
                year: (item["ProductionYear"] as? Int).map(String.init)
            )
        }
    }
}

// MARK: - Self-Hosted Account Store (Secrets in Keychain Only)

@MainActor
final class SelfHostedAccountStore: ObservableObject {
    static let shared = SelfHostedAccountStore()

    @Published var navidromeURL: String = ""
    @Published var navidromeUser: String = ""
    @Published var navidromeVersion: String = ""

    @Published var jellyfinURL: String = ""
    @Published var jellyfinUser: String = ""
    @Published var jellyfinUserId: String = ""

    var isNavidromeConnected: Bool {
        !navidromeURL.isEmpty && !navidromeUser.isEmpty && !KeychainSecret.read(account: NavidromeClient.passwordAccount).isEmpty
    }

    var isJellyfinConnected: Bool {
        !jellyfinURL.isEmpty && !jellyfinUserId.isEmpty && !KeychainSecret.read(account: JellyfinClient.tokenAccount).isEmpty
    }

    private init() {
        let d = UserDefaults.standard
        navidromeURL = d.string(forKey: "selfhosted.navidrome.url") ?? ""
        navidromeUser = d.string(forKey: "selfhosted.navidrome.user") ?? ""
        navidromeVersion = d.string(forKey: "selfhosted.navidrome.version") ?? ""
        jellyfinURL = d.string(forKey: "selfhosted.jellyfin.url") ?? ""
        jellyfinUser = d.string(forKey: "selfhosted.jellyfin.user") ?? ""
        jellyfinUserId = d.string(forKey: "selfhosted.jellyfin.userId") ?? ""
    }

    func saveNavidrome(url: String, user: String, password: String, version: String) -> Bool {
        guard KeychainSecret.save(password, account: NavidromeClient.passwordAccount) else { return false }
        navidromeURL = NavidromeClient.normalizedServerURL(url)
        navidromeUser = user
        navidromeVersion = version
        let d = UserDefaults.standard
        d.set(navidromeURL, forKey: "selfhosted.navidrome.url")
        d.set(navidromeUser, forKey: "selfhosted.navidrome.user")
        d.set(navidromeVersion, forKey: "selfhosted.navidrome.version")
        return true
    }

    func disconnectNavidrome() {
        KeychainSecret.clear(account: NavidromeClient.passwordAccount)
        navidromeURL = ""
        navidromeUser = ""
        navidromeVersion = ""
        let d = UserDefaults.standard
        d.removeObject(forKey: "selfhosted.navidrome.url")
        d.removeObject(forKey: "selfhosted.navidrome.user")
        d.removeObject(forKey: "selfhosted.navidrome.version")
    }

    func saveJellyfin(url: String, auth: JellyfinClient.AuthResult) -> Bool {
        guard KeychainSecret.save(auth.accessToken, account: JellyfinClient.tokenAccount) else { return false }
        jellyfinURL = JellyfinClient.normalizedServerURL(url)
        jellyfinUser = auth.userName
        jellyfinUserId = auth.userId
        let d = UserDefaults.standard
        d.set(jellyfinURL, forKey: "selfhosted.jellyfin.url")
        d.set(jellyfinUser, forKey: "selfhosted.jellyfin.user")
        d.set(jellyfinUserId, forKey: "selfhosted.jellyfin.userId")
        return true
    }

    func disconnectJellyfin() {
        KeychainSecret.clear(account: JellyfinClient.tokenAccount)
        jellyfinURL = ""
        jellyfinUser = ""
        jellyfinUserId = ""
        let d = UserDefaults.standard
        d.removeObject(forKey: "selfhosted.jellyfin.url")
        d.removeObject(forKey: "selfhosted.jellyfin.user")
        d.removeObject(forKey: "selfhosted.jellyfin.userId")
    }
}
