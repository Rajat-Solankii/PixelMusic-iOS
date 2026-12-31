import Foundation
import CommonCrypto

enum SaavnService {
    private static let baseURL = "https://www.jiosaavn.com/api.php"
    private static let desKeyBytes = Array("38346591".utf8)
    private static let cacheLock = NSLock()
    private static var searchCache: [String: (expires: Date, tracks: [Track])] = [:]
    private static let cacheTTL: TimeInterval = 10 * 60

    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 8
        cfg.timeoutIntervalForResource = 12
        return URLSession(configuration: cfg)
    }()

    /// Decrypts JioSaavn `encrypted_media_url` using DES-ECB / PKCS7 padding via CommonCrypto.
    static func decryptMediaURL(_ encrypted: String) -> String? {
        let trimmed = encrypted.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = Data(base64Encoded: trimmed, options: .ignoreUnknownCharacters), !data.isEmpty else {
            return nil
        }

        let outCapacity = data.count + kCCBlockSizeDES
        var outBytes = [UInt8](repeating: 0, count: outCapacity)
        var outMoved: size_t = 0

        let status = data.withUnsafeBytes { rawIn -> CCCryptorStatus in
            desKeyBytes.withUnsafeBytes { rawKey -> CCCryptorStatus in
                CCCrypt(
                    CCOperation(kCCDecrypt),
                    CCAlgorithm(kCCAlgorithmDES),
                    CCOptions(kCCOptionECBMode | kCCOptionPKCS7Padding),
                    rawKey.baseAddress,
                    kCCKeySizeDES,
                    nil,
                    rawIn.baseAddress,
                    data.count,
                    &outBytes,
                    outCapacity,
                    &outMoved
                )
            }
        }

        guard status == kCCSuccess, outMoved > 0 else { return nil }
        let decrypted = Data(bytes: outBytes, count: outMoved)
        return String(data: decrypted, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
    }

    static func buildQualityURLs(fromDecrypted urlString: String) -> [String: String] {
        guard !urlString.isEmpty else { return [:] }
        let secure = urlString.replacingOccurrences(of: "http://", with: "https://")
        let pattern = "_(48|96|160|320)\\.(mp4|aac|mp3)$"
        let regex = try? NSRegularExpression(pattern: pattern)
        var map: [String: String] = [:]
        let qualities = [("96kbps", "_96"), ("160kbps", "_160"), ("320kbps", "_320")]

        for (key, suffix) in qualities {
            if let regex {
                let nsRange = NSRange(secure.startIndex..<secure.endIndex, in: secure)
                if let match = regex.firstMatch(in: secure, range: nsRange),
                   match.numberOfRanges >= 3,
                   let extRange = Range(match.range(at: 2), in: secure) {
                    let ext = String(secure[extRange])
                    let replaced = regex.stringByReplacingMatches(in: secure, range: nsRange, withTemplate: "\(suffix).\(ext)")
                    map[key] = replaced
                    continue
                }
            }
            map[key] = secure.replacingOccurrences(of: "_96", with: suffix)
        }
        return map
    }

    static func upgradeArtworkURL(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return trimmed
            .replacingOccurrences(of: "http://", with: "https://")
            .replacingOccurrences(of: "50x50", with: "500x500")
            .replacingOccurrences(of: "150x150", with: "500x500")
    }

    static func unescapeHTML(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = text
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#039;", with: "'")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&#x27;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")

        // Handle remaining numeric entities like &#8217;
        if let regex = try? NSRegularExpression(pattern: "&#(\\d+);") {
            let matches = regex.matches(in: result, range: NSRange(result.startIndex..<result.endIndex, in: result)).reversed()
            for match in matches {
                if let codeRange = Range(match.range(at: 1), in: result),
                   let fullRange = Range(match.range(at: 0), in: result),
                   let scalarVal = UInt32(result[codeRange]),
                   let scalar = UnicodeScalar(scalarVal) {
                    result.replaceSubrange(fullRange, with: String(scalar))
                }
            }
        }
        return result
    }

    static func searchSongs(query: String, limit: Int = 18) async throws -> [Track] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let safeLimit = min(max(limit, 1), 40)
        let key = "\(trimmed.lowercased())|\(safeLimit)"

        cacheLock.lock()
        if let cached = searchCache[key], cached.expires > Date() {
            cacheLock.unlock()
            return cached.tracks
        }
        cacheLock.unlock()

        var components = URLComponents(string: baseURL)!
        components.queryItems = [
            URLQueryItem(name: "__call", value: "search.getResults"),
            URLQueryItem(name: "_format", value: "json"),
            URLQueryItem(name: "_marker", value: "0"),
            URLQueryItem(name: "api_version", value: "4"),
            URLQueryItem(name: "ctx", value: "android"),
            URLQueryItem(name: "q", value: trimmed),
            URLQueryItem(name: "p", value: "1"),
            URLQueryItem(name: "n", value: String(safeLimit))
        ]
        guard let url = components.url else { return [] }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        request.setValue("en-IN,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        request.setValue("explicit_content=1", forHTTPHeaderField: "Cookie")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            return []
        }

        let decoded = try JSONDecoder().decode(SaavnSearchPayload.self, from: data)
        let tracks = decoded.results.compactMap { item -> Track? in
            guard let enc = item.moreInfo?.encryptedMediaUrl,
                  let decrypted = decryptMediaURL(enc) else {
                return nil
            }
            let urls = buildQualityURLs(fromDecrypted: decrypted)
            guard !urls.isEmpty else { return nil }

            let primaryArtists = item.moreInfo?.artistMap.primaryArtists.map { unescapeHTML($0.name) } ?? []
            let fallbackArtists = item.moreInfo?.artistMap.artists.map { unescapeHTML($0.name) } ?? []
            let artistString = (primaryArtists.isEmpty ? Array(fallbackArtists.prefix(2)) : primaryArtists)
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .joined(separator: ", ")

            return Track(
                id: "saavn_\(item.id)",
                title: unescapeHTML(item.title),
                artist: artistString.isEmpty ? "Unknown Artist" : artistString,
                album: unescapeHTML(item.moreInfo?.album ?? ""),
                durationSeconds: Double(item.moreInfo?.duration ?? "") ?? 0,
                artworkURL: upgradeArtworkURL(item.image ?? ""),
                streamURLs: urls,
                source: .online,
                year: item.year?.nilIfEmpty,
                explicit: item.explicitContent == "1"
            )
        }

        if !tracks.isEmpty {
            cacheLock.lock()
            if searchCache.count > 48 { searchCache.removeAll() }
            searchCache[key] = (Date().addingTimeInterval(cacheTTL), tracks)
            cacheLock.unlock()
        }
        return tracks
    }

    static func fetchRelatedTracks(seed: Track, excluding signatures: Set<String>, limit: Int = 15) async -> [Track] {
        let query = "\(seed.displayArtist.split(separator: ",").first.map(String.init) ?? seed.displayArtist) top songs"
        guard let results = try? await searchSongs(query: query, limit: 25) else { return [] }
        var seen = signatures
        var filtered: [Track] = []
        for track in results {
            let sig = track.normalizedSignature
            if sig == seed.normalizedSignature || seen.contains(sig) { continue }
            seen.insert(sig)
            filtered.append(track)
            if filtered.count >= limit { break }
        }
        return filtered
    }
}

private struct SaavnSearchPayload: Decodable {
    let results: [SaavnRawItem]

    enum CodingKeys: String, CodingKey {
        case results
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        results = (try? c.decode([SaavnRawItem].self, forKey: .results)) ?? []
    }
}

private struct SaavnRawItem: Decodable {
    let id: String
    let title: String
    let year: String?
    let image: String?
    let explicitContent: String?
    let moreInfo: SaavnMoreInfo?

    enum CodingKeys: String, CodingKey {
        case id, title, year, image
        case explicitContent = "explicit_content"
        case moreInfo = "more_info"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? ""
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        year = try? c.decode(String.self, forKey: .year)
        image = try? c.decode(String.self, forKey: .image)
        explicitContent = try? c.decode(String.self, forKey: .explicitContent)
        moreInfo = try? c.decode(SaavnMoreInfo.self, forKey: .moreInfo)
    }
}

private struct SaavnMoreInfo: Decodable {
    let album: String?
    let encryptedMediaUrl: String?
    let duration: String?
    let artistMap: SaavnArtistMap

    enum CodingKeys: String, CodingKey {
        case album, duration, artistMap
        case encryptedMediaUrl = "encrypted_media_url"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        album = try? c.decode(String.self, forKey: .album)
        encryptedMediaUrl = try? c.decode(String.self, forKey: .encryptedMediaUrl)
        if let str = try? c.decode(String.self, forKey: .duration) {
            duration = str
        } else if let num = try? c.decode(Int.self, forKey: .duration) {
            duration = String(num)
        } else {
            duration = nil
        }
        artistMap = (try? c.decode(SaavnArtistMap.self, forKey: .artistMap)) ?? SaavnArtistMap(primaryArtists: [], artists: [])
    }
}

private struct SaavnArtistMap: Decodable {
    let primaryArtists: [SaavnArtistEntry]
    let artists: [SaavnArtistEntry]

    enum CodingKeys: String, CodingKey {
        case primaryArtists = "primary_artists"
        case artists
    }

    init(primaryArtists: [SaavnArtistEntry], artists: [SaavnArtistEntry]) {
        self.primaryArtists = primaryArtists
        self.artists = artists
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        primaryArtists = (try? c.decode([SaavnArtistEntry].self, forKey: .primaryArtists)) ?? []
        artists = (try? c.decode([SaavnArtistEntry].self, forKey: .artists)) ?? []
    }
}

private struct SaavnArtistEntry: Decodable {
    let id: String
    let name: String

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? ""
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
    }

    enum CodingKeys: String, CodingKey {
        case id, name
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
