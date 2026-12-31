import Foundation
import Combine

// MARK: - Provider Priority & Config

enum StreamingProviderID: String, Codable, CaseIterable, Identifiable {
    case monochrome
    case httpAddons
    case jiosaavn
    case youtubeMusic

    var id: String { rawValue }

    var label: String {
        switch self {
        case .monochrome: return "Monochrome FLAC"
        case .httpAddons: return "HTTP Add-ons"
        case .jiosaavn: return "JioSaavn AAC"
        case .youtubeMusic: return "YouTube Music"
        }
    }

    var subtitle: String {
        switch self {
        case .monochrome: return "Multi-mirror FLAC / Hi-Res resolver"
        case .httpAddons: return "Custom JSON manifest audio add-ons"
        case .jiosaavn: return "Fast 96 / 160 / 320 kbps AAC"
        case .youtubeMusic: return "InnerTube browse & discovery feed"
        }
    }

    var systemImage: String {
        switch self {
        case .monochrome: return "waveform.badge.magnifyingglass"
        case .httpAddons: return "puzzlepiece.extension"
        case .jiosaavn: return "bolt.horizontal.circle"
        case .youtubeMusic: return "play.rectangle.fill"
        }
    }

    static let defaultOrder: [StreamingProviderID] = [.monochrome, .httpAddons, .jiosaavn, .youtubeMusic]
}

// MARK: - Health Tracker (Cooldown + Latency Ranking)

struct OriginHealthState: Equatable {
    var failures: Int = 0
    var cooldownUntilMs: Int64 = 0
    var avgLatencyMs: Int64 = 0
    var lastError: String = ""
}

enum AddonHealthTracker {
    private static let lock = NSLock()
    private static var states: [String: OriginHealthState] = [:]

    static func reset() {
        lock.lock()
        states.removeAll()
        lock.unlock()
    }

    static func stateOf(_ key: String) -> OriginHealthState {
        lock.lock()
        defer { lock.unlock() }
        return states[key] ?? OriginHealthState()
    }

    static func isAvailable(_ key: String, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> Bool {
        let st = stateOf(key)
        return nowMs >= st.cooldownUntilMs
    }

    static func recordSuccess(_ key: String, latencyMs: Int64) {
        lock.lock()
        defer { lock.unlock() }
        var st = states[key] ?? OriginHealthState()
        st.failures = 0
        st.cooldownUntilMs = 0
        st.lastError = ""
        let clamped = max(1, latencyMs)
        st.avgLatencyMs = st.avgLatencyMs == 0 ? clamped : ((st.avgLatencyMs * 3 + clamped) / 4)
        states[key] = st
    }

    static func recordFailure(_ key: String, reason: String, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        lock.lock()
        defer { lock.unlock() }
        var st = states[key] ?? OriginHealthState()
        st.failures += 1
        st.lastError = reason
        let cooldownSec: Int64
        switch st.failures {
        case 1: cooldownSec = 15
        case 2: cooldownSec = 45
        case 3: cooldownSec = 120
        default: cooldownSec = 300
        }
        st.cooldownUntilMs = nowMs + cooldownSec * 1000
        states[key] = st
    }
}

// MARK: - Track Candidate & Matching

struct AddonTrackCandidate: Identifiable, Equatable, Codable {
    let id: String
    let title: String
    let artists: [String]
    let album: String?
    let durationMs: Int64?
    let isrc: String?
    let qualityLabel: String?
    let isHiRes: Bool
    let directStreamURL: String?
    let artworkURL: String?

    init(
        id: String,
        title: String,
        artists: [String],
        album: String? = nil,
        durationMs: Int64? = nil,
        isrc: String? = nil,
        qualityLabel: String? = nil,
        isHiRes: Bool = false,
        directStreamURL: String? = nil,
        artworkURL: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artists = artists
        self.album = album
        self.durationMs = durationMs
        self.isrc = isrc
        self.qualityLabel = qualityLabel
        self.isHiRes = isHiRes
        self.directStreamURL = directStreamURL
        self.artworkURL = artworkURL
    }
}

struct RankedAddonCandidate: Equatable {
    let candidate: AddonTrackCandidate
    let score: Double
}

enum AddonTrackMatcher {
    static func normalize(_ raw: String) -> String {
        let lower = raw.lowercased()
            .replacingOccurrences(of: "\\(.*?\\)|\\[.*?\\]", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "[^a-z0-9\\s]", with: " ", options: .regularExpression)
        return lower
            .split(whereSeparator: \.isWhitespace)
            .filter { !["feat", "ft", "featuring", "official", "audio", "video", "lyrics", "lyric", "visualizer"].contains($0) }
            .joined(separator: " ")
    }

    static func buildSearchQuery(title: String, artists: [String]) -> String {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let primaryArtist = artists.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return [cleanTitle, primaryArtist].filter { !$0.isEmpty }.joined(separator: " ")
    }

    static func tokenOverlap(_ a: String, _ b: String) -> Double {
        let ta = Set(normalize(a).split(separator: " ").map(String.init))
        let tb = Set(normalize(b).split(separator: " ").map(String.init))
        guard !ta.isEmpty && !tb.isEmpty else { return 0 }
        let shared = ta.intersection(tb).count
        return Double(shared) / Double(max(ta.count, tb.count))
    }

    static func rankCandidates(
        wantedTitle: String,
        wantedArtists: [String],
        wantedAlbum: String? = nil,
        wantedDurationMs: Int64? = nil,
        wantedIsrc: String? = nil,
        candidates: [AddonTrackCandidate],
        strictMatch: Bool = false
    ) -> [RankedAddonCandidate] {
        let normWantedTitle = normalize(wantedTitle)
        let normWantedArtists = wantedArtists.map(normalize).filter { !$0.isEmpty }
        let normWantedAlbum = wantedAlbum.map(normalize)
        let cleanIsrc = wantedIsrc?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()

        var ranked: [RankedAddonCandidate] = []
        for candidate in candidates {
            var score = 0.0
            if let cleanIsrc, !cleanIsrc.isEmpty,
               candidate.isrc?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == cleanIsrc {
                score += 100
            }

            let candTitle = normalize(candidate.title)
            if candTitle == normWantedTitle && !normWantedTitle.isEmpty {
                score += 45
            } else {
                score += tokenOverlap(wantedTitle, candidate.title) * 35
            }

            let candArtistsJoined = candidate.artists.map(normalize).joined(separator: " ")
            if !normWantedArtists.isEmpty {
                let bestArtist = normWantedArtists.map { wa in
                    candArtistsJoined.contains(wa) ? 1.0 : tokenOverlap(wa, candArtistsJoined)
                }.max() ?? 0
                score += bestArtist * 30
            }

            if let normWantedAlbum, !normWantedAlbum.isEmpty, let candAlbum = candidate.album {
                score += tokenOverlap(normWantedAlbum, candAlbum) * 10
            }

            if let wantedDurationMs, wantedDurationMs > 0, let candDur = candidate.durationMs, candDur > 0 {
                let diffSec = abs(Double(wantedDurationMs - candDur)) / 1000.0
                if diffSec <= 2 { score += 15 }
                else if diffSec <= 6 { score += 10 }
                else if diffSec <= 12 { score += 4 }
                else if diffSec > 35 { score -= 18 }
            }

            if candidate.isHiRes { score += 3 }

            let threshold = strictMatch ? 62.0 : 38.0
            if score >= threshold {
                ranked.append(RankedAddonCandidate(candidate: candidate, score: score))
            }
        }
        return ranked.sorted { $0.score > $1.score }
    }
}

// MARK: - HTTP JSON Add-on Models & Client

struct AddonSettingOption: Codable, Equatable, Identifiable {
    var id: String { value }
    let value: String
    let label: String
}

struct AddonSettingSpec: Codable, Equatable, Identifiable {
    var id: String { key }
    let key: String
    let type: String // "select", "toggle", "text", "number"
    let label: String
    let description: String
    let defaultValue: String
    let options: [AddonSettingOption]
}

struct InstalledHttpAddon: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var version: String
    var description: String
    var sourceURL: String
    var resources: [String]
    var settingsSpecs: [AddonSettingSpec]
    var settingValues: [String: String]
    var isEnabled: Bool
    var allowDownloads: Bool
}

struct AddonResolvedStream: Equatable {
    let addonName: String
    let url: URL
    let codec: String
    let qualityLabel: String
    let bitrateKbps: Int
    let isLossless: Bool
}

enum HttpAddonService {
    static func isSafeURL(_ raw: String) -> Bool {
        guard let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              url.host != nil else {
            return false
        }
        let path = url.path.lowercased()
        return !path.contains("/http://") && !path.contains("/https://")
    }

    static func normalizedBaseURL(_ raw: String) -> String {
        var clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.lowercased().hasSuffix("/manifest.json") {
            clean = String(clean.dropLast("/manifest.json".count))
        }
        return clean.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    static func parseManifest(data: Data, baseURL: String) -> InstalledHttpAddon? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let name = (obj["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !name.isEmpty else { return nil }
        let id = ((obj["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
        let version = (obj["version"] as? String) ?? "1.0.0"
        let desc = (obj["description"] as? String) ?? ""
        let resources = (obj["resources"] as? [Any])?.compactMap { entry -> String? in
            if let str = entry as? String { return str }
            if let dict = entry as? [String: Any] { return dict["name"] as? String }
            return nil
        } ?? ["search", "stream"]

        var specs: [AddonSettingSpec] = []
        var defaults: [String: String] = [:]
        if let rawSettings = obj["settings"] as? [[String: Any]] {
            for item in rawSettings {
                guard let key = item["key"] as? String, !key.isEmpty else { continue }
                let rawOptions = (item["options"] as? [Any]) ?? (item["choices"] as? [Any]) ?? []
                let opts = rawOptions.compactMap { entry -> AddonSettingOption? in
                    if let str = entry as? String { return AddonSettingOption(value: str, label: str) }
                    if let dict = entry as? [String: Any] {
                        let val = (dict["value"] as? String) ?? (dict["id"] as? String) ?? ""
                        let lbl = (dict["label"] as? String) ?? (dict["name"] as? String) ?? val
                        return val.isEmpty ? nil : AddonSettingOption(value: val, label: lbl)
                    }
                    return nil
                }
                let rawType = (item["type"] as? String)?.lowercased() ?? (opts.isEmpty ? "text" : "select")
                let mappedType: String
                if ["select", "dropdown", "enum", "choice"].contains(rawType) { mappedType = "select" }
                else if ["toggle", "boolean", "bool", "switch"].contains(rawType) { mappedType = "toggle" }
                else if ["number", "int", "integer", "float"].contains(rawType) { mappedType = "number" }
                else { mappedType = "text" }
                let defVal: String
                if let b = item["defaultValue"] as? Bool ?? item["default"] as? Bool { defVal = b ? "true" : "false" }
                else if let s = item["defaultValue"] as? String ?? item["default"] as? String { defVal = s }
                else { defVal = opts.first?.value ?? "" }
                let label = (item["label"] as? String) ?? (item["title"] as? String) ?? key.capitalized
                let help = (item["description"] as? String) ?? ""
                specs.append(AddonSettingSpec(key: key, type: mappedType, label: label, description: help, defaultValue: defVal, options: opts))
                defaults[key] = defVal
            }
        }

        return InstalledHttpAddon(
            id: id,
            name: name,
            version: version,
            description: desc,
            sourceURL: normalizedBaseURL(baseURL),
            resources: resources,
            settingsSpecs: specs,
            settingValues: defaults,
            isEnabled: true,
            allowDownloads: true
        )
    }

    static func fetchManifest(rawURL: String) async -> Result<InstalledHttpAddon, Error> {
        let base = normalizedBaseURL(rawURL)
        guard isSafeURL(base), let url = URL(string: "\(base)/manifest.json") else {
            return .failure(NSError(domain: "Addon", code: 400, userInfo: [NSLocalizedDescriptionKey: "Enter a valid https:// add-on URL."]))
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return .failure(NSError(domain: "Addon", code: 502, userInfo: [NSLocalizedDescriptionKey: "Could not read manifest.json."]))
            }
            guard let addon = parseManifest(data: data, baseURL: base) else {
                return .failure(NSError(domain: "Addon", code: 422, userInfo: [NSLocalizedDescriptionKey: "Invalid add-on manifest format."]))
            }
            return .success(addon)
        } catch {
            return .failure(error)
        }
    }

    static func parseArtists(from dict: [String: Any]) -> [String] {
        if let arr = dict["artists"] as? [Any] {
            return arr.compactMap { entry in
                if let s = entry as? String { return s.trimmingCharacters(in: .whitespacesAndNewlines) }
                if let o = entry as? [String: Any] { return (o["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
                return nil
            }.filter { !$0.isEmpty }
        }
        if let single = dict["artist"] as? String {
            return single.components(separatedBy: CharacterSet(charactersIn: ",;/"))
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }
        return []
    }

    static func parseTracksPayload(_ data: Data) -> [AddonTrackCandidate] {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { return [] }
        let items: [[String: Any]]
        if let arr = root as? [[String: Any]] {
            items = arr
        } else if let dict = root as? [String: Any] {
            items = (dict["tracks"] as? [[String: Any]])
                ?? (dict["results"] as? [[String: Any]])
                ?? (dict["items"] as? [[String: Any]])
                ?? ((dict["data"] as? [String: Any])?["items"] as? [[String: Any]])
                ?? []
        } else {
            return []
        }

        return items.compactMap { item in
            let id = ((item["id"] as? String) ?? (item["trackId"] as? String) ?? (item["id"] as? Int).map(String.init) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let title = ((item["title"] as? String) ?? (item["name"] as? String) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty, !title.isEmpty else { return nil }
            let artists = parseArtists(from: item)
            let album = (item["album"] as? String) ?? ((item["album"] as? [String: Any])?["title"] as? String)
            let rawDur = (item["durationMs"] as? NSNumber)?.int64Value ?? (item["duration"] as? NSNumber)?.int64Value
            let durMs = rawDur.map { $0 > 10_000 ? $0 : $0 * 1000 }
            let quality = (item["quality"] as? String) ?? (item["audioQuality"] as? String)
            let isHiRes = (quality?.lowercased().contains("flac") == true) || (quality?.lowercased().contains("lossless") == true)
            let direct = (item["streamURL"] as? String) ?? (item["streamUrl"] as? String) ?? (item["url"] as? String)
            let art = (item["artwork"] as? String) ?? (item["artworkURL"] as? String) ?? (item["cover"] as? String)
            return AddonTrackCandidate(
                id: id,
                title: title,
                artists: artists,
                album: album,
                durationMs: durMs,
                isrc: item["isrc"] as? String,
                qualityLabel: quality,
                isHiRes: isHiRes,
                directStreamURL: direct,
                artworkURL: art
            )
        }
    }

    static func searchTracks(addon: InstalledHttpAddon, query: String) async -> [AddonTrackCandidate] {
        guard var comps = URLComponents(string: "\(normalizedBaseURL(addon.sourceURL))/search") else { return [] }
        var items = [URLQueryItem(name: "q", value: query)]
        for (k, v) in addon.settingValues where !v.isEmpty {
            items.append(URLQueryItem(name: k, value: v))
        }
        comps.queryItems = items
        guard let url = comps.url else { return [] }
        let key = "addon:\(addon.id)"
        guard AddonHealthTracker.isAvailable(key) else { return [] }
        let start = Int64(Date().timeIntervalSince1970 * 1000)
        var req = URLRequest(url: url)
        req.timeoutInterval = 7
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            AddonHealthTracker.recordFailure(key, reason: "Search request failed")
            return []
        }
        AddonHealthTracker.recordSuccess(key, latencyMs: Int64(Date().timeIntervalSince1970 * 1000) - start)
        return parseTracksPayload(data)
    }

    static func resolveStream(addon: InstalledHttpAddon, candidate: AddonTrackCandidate) async -> AddonResolvedStream? {
        let base = normalizedBaseURL(addon.sourceURL)
        let encodedId = candidate.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? candidate.id
        if var comps = URLComponents(string: "\(base)/stream/\(encodedId)") {
            if !addon.settingValues.isEmpty {
                comps.queryItems = addon.settingValues.compactMap { $0.value.isEmpty ? nil : URLQueryItem(name: $0.key, value: $0.value) }
            }
            if let url = comps.url {
                var req = URLRequest(url: url)
                req.timeoutInterval = 7
                if let (data, resp) = try? await URLSession.shared.data(for: req),
                   let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                   let parsed = parseStreamObject(addonName: addon.name, data: data, fallbackQuality: candidate.qualityLabel) {
                    return parsed
                }
            }
        }
        if let direct = candidate.directStreamURL, isSafeURL(direct), let directURL = URL(string: direct) {
            let ext = directURL.pathExtension.uppercased()
            let lossless = ["FLAC", "ALAC", "WAV", "AIFF"].contains(ext)
            return AddonResolvedStream(
                addonName: addon.name,
                url: directURL,
                codec: ext.isEmpty ? "AAC" : ext,
                qualityLabel: candidate.qualityLabel ?? (lossless ? "Lossless" : "Stream"),
                bitrateKbps: lossless ? 1411 : 320,
                isLossless: lossless
            )
        }
        return nil
    }

    static func parseStreamObject(addonName: String, data: Data, fallbackQuality: String?) -> AddonResolvedStream? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let rawURL = ((obj["url"] as? String) ?? (obj["streamUrl"] as? String) ?? (obj["streamURL"] as? String) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard isSafeURL(rawURL), let url = URL(string: rawURL) else { return nil }
        let fmt = ((obj["format"] as? String) ?? (obj["codecs"] as? String) ?? url.pathExtension).lowercased()
        let codec = fmt.isEmpty ? "aac" : fmt
        let lossless = codec.contains("flac") || codec.contains("alac") || codec.contains("wav") || codec.contains("aiff")
        let bitrate = (obj["bitrate"] as? Int) ?? (obj["kbps"] as? Int) ?? (lossless ? 1411 : 320)
        let normKbps = bitrate > 10_000 ? bitrate / 1000 : bitrate
        let quality = (obj["quality"] as? String) ?? fallbackQuality ?? (lossless ? "FLAC" : "\(normKbps) kbps")
        return AddonResolvedStream(
            addonName: addonName,
            url: url,
            codec: codec.uppercased(),
            qualityLabel: quality,
            bitrateKbps: normKbps,
            isLossless: lossless
        )
    }
}

// MARK: - Monochrome Multi-Mirror FLAC Resolver

enum MonochromeInstancePool {
    static let defaultInstances = [
        "https://conductor.monochrome.st",
        "https://tracks.monochrome.st"
    ]

    static func combinedInstances(customRaw: String) -> [String] {
        let custom = customRaw
            .components(separatedBy: CharacterSet(charactersIn: "\n,;"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/")) }
            .filter { $0.lowercased().hasPrefix("https://") || $0.lowercased().hasPrefix("http://") }
        var seen = Set<String>()
        return (custom + defaultInstances).filter { seen.insert($0).inserted }
    }

    static func rankedHealthy(customRaw: String) -> [String] {
        let combined = combinedInstances(customRaw: customRaw)
        let healthy = combined.filter { AddonHealthTracker.isAvailable("mono:\($0)") }.sorted { a, b in
            let la = AddonHealthTracker.stateOf("mono:\(a)").avgLatencyMs
            let lb = AddonHealthTracker.stateOf("mono:\(b)").avgLatencyMs
            return (la > 0 ? la : 600) < (lb > 0 ? lb : 600)
        }
        return healthy.isEmpty ? Array(combined.prefix(2)) : healthy
    }

    static func parseHifiTrackManifest(data: Data) -> (url: URL, codec: String, sampleRate: Int, bitDepth: Int)? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let obj = (root["data"] as? [String: Any]) ?? root
        let bitDepth = (obj["bitDepth"] as? Int).flatMap { (16...32).contains($0) ? $0 : nil } ?? 16
        let sampleRate = (obj["sampleRate"] as? Int).flatMap { $0 > 0 ? $0 : nil } ?? 44_100

        if let direct = (obj["OriginalTrackUrl"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
           direct.lowercased().hasPrefix("http"),
           let url = URL(string: direct) {
            return (url, "FLAC", sampleRate, bitDepth)
        }

        guard let manifestB64 = (obj["manifest"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              let decodedData = Data(base64Encoded: manifestB64, options: .ignoreUnknownCharacters) else {
            return nil
        }
        let mime = ((obj["manifestMimeType"] as? String) ?? "").lowercased()
        let text = String(decoding: decodedData, as: UTF8.self)
        if mime.contains("dash+xml") || text.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("<") {
            return nil // DASH MPD needs custom local proxy; skip to next mirror/source.
        }
        guard let bts = try? JSONSerialization.jsonObject(with: decodedData) as? [String: Any],
              let urls = bts["urls"] as? [String],
              let first = urls.first?.trimmingCharacters(in: .whitespacesAndNewlines),
              first.lowercased().hasPrefix("http"),
              let url = URL(string: first) else {
            return nil
        }
        let codec = ((bts["codecs"] as? String) ?? "flac").uppercased()
        return (url, codec, sampleRate, bitDepth)
    }

    static func resolve(
        title: String,
        artists: [String],
        durationSeconds: Double,
        customRaw: String
    ) async -> AddonResolvedStream? {
        let query = AddonTrackMatcher.buildSearchQuery(title: title, artists: artists)
        guard !query.isEmpty,
              let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return nil
        }
        let mirrors = rankedHealthy(customRaw: customRaw)
        for base in mirrors.prefix(3) {
            let key = "mono:\(base)"
            let start = Int64(Date().timeIntervalSince1970 * 1000)
            guard let searchURL = URL(string: "\(base)/search/?s=\(encoded)") else { continue }
            var req = URLRequest(url: searchURL)
            req.timeoutInterval = 5
            req.setValue("PixelMusic-iOS/1.0", forHTTPHeaderField: "User-Agent")
            guard let (data, resp) = try? await URLSession.shared.data(for: req),
                  let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                AddonHealthTracker.recordFailure(key, reason: "Unreachable")
                continue
            }
            let candidates = HttpAddonService.parseTracksPayload(data)
            let wantedDur = durationSeconds > 0 ? Int64(durationSeconds * 1000) : nil
            guard let winner = AddonTrackMatcher.rankCandidates(
                wantedTitle: title,
                wantedArtists: artists,
                wantedDurationMs: wantedDur,
                candidates: candidates
            ).first?.candidate else {
                continue
            }
            for tier in ["HI_RES_LOSSLESS", "LOSSLESS"] {
                guard let trackURL = URL(string: "\(base)/track/?id=\(winner.id)&quality=\(tier)") else { continue }
                var tReq = URLRequest(url: trackURL)
                tReq.timeoutInterval = 5
                guard let (tData, tResp) = try? await URLSession.shared.data(for: tReq),
                      let tHttp = tResp as? HTTPURLResponse, (200...299).contains(tHttp.statusCode),
                      let manifest = parseHifiTrackManifest(data: tData) else {
                    continue
                }
                AddonHealthTracker.recordSuccess(key, latencyMs: Int64(Date().timeIntervalSince1970 * 1000) - start)
                let label = (manifest.bitDepth >= 24 || manifest.sampleRate > 48_000)
                    ? "Monochrome \(manifest.bitDepth)-bit/\(manifest.sampleRate / 1000)kHz"
                    : "Monochrome FLAC"
                return AddonResolvedStream(
                    addonName: "Monochrome",
                    url: manifest.url,
                    codec: manifest.codec,
                    qualityLabel: label,
                    bitrateKbps: manifest.bitDepth >= 24 ? 2304 : 1411,
                    isLossless: true
                )
            }
        }
        return nil
    }
}

// MARK: - ArchivePool Client & Apple Tokens

struct PoolCategoryStatus: Identifiable, Equatable {
    var id: String { "\(service)|\(kind)" }
    let service: String
    let kind: String
    let label: String
    let total: Int
    let alive: Int
    let premium: Int
}

enum ArchivePoolClient {
    static let apiKeyAccount = "archivepool_api_key"

    static func fetchStatus(baseURL rawBase: String) async -> Result<[PoolCategoryStatus], Error> {
        let base = rawBase.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard base.lowercased().hasPrefix("https://"), let url = URL(string: "\(base)/api/sources") else {
            return .failure(NSError(domain: "Pool", code: 400, userInfo: [NSLocalizedDescriptionKey: "Use a valid https:// pool URL."]))
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let key = KeychainSecret.read(account: apiKeyAccount).trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty {
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
                let msg = (code == 401 || code == 403) ? "Unauthorized — check your API read key." : "Server returned HTTP \(code)."
                return .failure(NSError(domain: "Pool", code: code, userInfo: [NSLocalizedDescriptionKey: msg]))
            }
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return .success([])
            }
            let rawList = (obj["categories"] as? [[String: Any]]) ?? (obj["sources"] as? [[String: Any]]) ?? []
            let items = rawList.map { row in
                PoolCategoryStatus(
                    service: (row["service"] as? String) ?? "pool",
                    kind: (row["kind"] as? String) ?? "account",
                    label: (row["label"] as? String) ?? ((row["service"] as? String) ?? "Source").capitalized,
                    total: (row["total"] as? Int) ?? 0,
                    alive: (row["alive"] as? Int) ?? 0,
                    premium: (row["premium"] as? Int) ?? 0
                )
            }
            return .success(items)
        } catch {
            return .failure(error)
        }
    }
}

enum AppleMusicTokens {
    static let developerTokenAccount = "apple_dev_token"
    static let mediaUserTokenAccount = "apple_media_user_token"

    static var hasTokens: Bool {
        !KeychainSecret.read(account: developerTokenAccount).isEmpty &&
        !KeychainSecret.read(account: mediaUserTokenAccount).isEmpty
    }
}

// MARK: - Streaming Config Store

@MainActor
final class StreamingConfigStore: ObservableObject {
    static let shared = StreamingConfigStore()

    @Published var providerOrder: [StreamingProviderID] = StreamingProviderID.defaultOrder
    @Published var disabledProviders: Set<StreamingProviderID> = []
    @Published var monochromeEnabled: Bool = false
    @Published var monochromeCustomMirrors: String = ""
    @Published var installedAddons: [InstalledHttpAddon] = []
    @Published var ytRegion: String = "IN"
    @Published var ytLanguage: String = "en"

    private let orderKey = "streaming.providerOrder.v1"
    private let disabledKey = "streaming.disabledProviders.v1"
    private let monoEnabledKey = "streaming.monochromeEnabled.v1"
    private let monoMirrorsKey = "streaming.monochromeMirrors.v1"
    private let addonsKey = "streaming.httpAddons.v1"
    private let ytRegionKey = "streaming.ytRegion.v1"
    private let ytLangKey = "streaming.ytLang.v1"

    private init() {
        load()
    }

    func isEnabled(_ provider: StreamingProviderID) -> Bool {
        !disabledProviders.contains(provider)
    }

    func setEnabled(_ provider: StreamingProviderID, enabled: Bool) {
        if enabled { disabledProviders.remove(provider) }
        else { disabledProviders.insert(provider) }
        save()
    }

    func moveProvider(from offsets: IndexSet, to destination: Int) {
        providerOrder.move(fromOffsets: offsets, toOffset: destination)
        save()
    }

    func setMonochrome(enabled: Bool, mirrors: String? = nil) {
        monochromeEnabled = enabled
        if let mirrors { monochromeCustomMirrors = mirrors }
        save()
    }

    func addOrReplaceAddon(_ addon: InstalledHttpAddon) {
        if let idx = installedAddons.firstIndex(where: { $0.id == addon.id || $0.sourceURL == addon.sourceURL }) {
            installedAddons[idx] = addon
        } else {
            installedAddons.append(addon)
        }
        save()
    }

    func removeAddon(id: String) {
        installedAddons.removeAll { $0.id == id }
        save()
    }

    func updateAddon(_ addon: InstalledHttpAddon) {
        guard let idx = installedAddons.firstIndex(where: { $0.id == addon.id }) else { return }
        installedAddons[idx] = addon
        save()
    }

    func setYouTubeLocale(region: String, language: String) {
        ytRegion = region.uppercased()
        ytLanguage = language.lowercased()
        save()
    }

    private func save() {
        let d = UserDefaults.standard
        if let orderData = try? JSONEncoder().encode(providerOrder) { d.set(orderData, forKey: orderKey) }
        if let disData = try? JSONEncoder().encode(Array(disabledProviders)) { d.set(disData, forKey: disabledKey) }
        d.set(monochromeEnabled, forKey: monoEnabledKey)
        d.set(monochromeCustomMirrors, forKey: monoMirrorsKey)
        if let addonData = try? JSONEncoder().encode(installedAddons) { d.set(addonData, forKey: addonsKey) }
        d.set(ytRegion, forKey: ytRegionKey)
        d.set(ytLanguage, forKey: ytLangKey)
    }

    private func load() {
        let d = UserDefaults.standard
        if let data = d.data(forKey: orderKey),
           let decoded = try? JSONDecoder().decode([StreamingProviderID].self, from: data) {
            var merged = decoded.filter { StreamingProviderID.allCases.contains($0) }
            for missing in StreamingProviderID.defaultOrder where !merged.contains(missing) {
                merged.append(missing)
            }
            providerOrder = merged
        }
        if let data = d.data(forKey: disabledKey),
           let decoded = try? JSONDecoder().decode([StreamingProviderID].self, from: data) {
            disabledProviders = Set(decoded)
        }
        monochromeEnabled = d.bool(forKey: monoEnabledKey)
        monochromeCustomMirrors = d.string(forKey: monoMirrorsKey) ?? ""
        if let data = d.data(forKey: addonsKey),
           let decoded = try? JSONDecoder().decode([InstalledHttpAddon].self, from: data) {
            installedAddons = decoded
        }
        if let r = d.string(forKey: ytRegionKey), !r.isEmpty { ytRegion = r }
        if let l = d.string(forKey: ytLangKey), !l.isEmpty { ytLanguage = l }
    }
}

// MARK: - Unified Stream Orchestrator

enum StreamingOrchestrator {
    static func resolveStream(
        for track: Track,
        quality: StreamingQuality
    ) async -> (url: URL, format: StreamFormatInfo, fallbackURLs: [String: String]?)? {
        let config = await MainActor.run {
            (
                order: StreamingConfigStore.shared.providerOrder,
                disabled: StreamingConfigStore.shared.disabledProviders,
                monoEnabled: StreamingConfigStore.shared.monochromeEnabled,
                monoMirrors: StreamingConfigStore.shared.monochromeCustomMirrors,
                addons: StreamingConfigStore.shared.installedAddons.filter(\.isEnabled)
            )
        }

        let artists = track.displayArtist.components(separatedBy: CharacterSet(charactersIn: ",&"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        for provider in config.order where !config.disabled.contains(provider) {
            switch provider {
            case .monochrome:
                guard config.monoEnabled else { continue }
                if let resolved = await MonochromeInstancePool.resolve(
                    title: track.title,
                    artists: artists,
                    durationSeconds: track.durationSeconds,
                    customRaw: config.monoMirrors
                ) {
                    return (
                        resolved.url,
                        StreamFormatInfo(
                            sourceLabel: resolved.qualityLabel,
                            codec: resolved.codec,
                            bitrateKbps: resolved.bitrateKbps,
                            container: resolved.url.pathExtension.uppercased().isEmpty ? "FLAC" : resolved.url.pathExtension.uppercased(),
                            engineLabel: "AVPlayer (Monochrome)",
                            host: resolved.url.host ?? "monochrome.st",
                            isOffline: false,
                            isLossless: resolved.isLossless,
                            eqActive: false
                        ),
                        nil
                    )
                }

            case .httpAddons:
                for addon in config.addons {
                    let query = AddonTrackMatcher.buildSearchQuery(title: track.title, artists: artists)
                    let candidates = await HttpAddonService.searchTracks(addon: addon, query: query)
                    let wantedDur = track.durationSeconds > 0 ? Int64(track.durationSeconds * 1000) : nil
                    guard let winner = AddonTrackMatcher.rankCandidates(
                        wantedTitle: track.title,
                        wantedArtists: artists,
                        wantedDurationMs: wantedDur,
                        candidates: candidates
                    ).first?.candidate,
                    let resolved = await HttpAddonService.resolveStream(addon: addon, candidate: winner) else {
                        continue
                    }
                    return (
                        resolved.url,
                        StreamFormatInfo(
                            sourceLabel: resolved.addonName,
                            codec: resolved.codec,
                            bitrateKbps: resolved.bitrateKbps,
                            container: resolved.url.pathExtension.uppercased().isEmpty ? resolved.codec : resolved.url.pathExtension.uppercased(),
                            engineLabel: "AVPlayer (Add-on)",
                            host: resolved.url.host ?? "Add-on",
                            isOffline: false,
                            isLossless: resolved.isLossless,
                            eqActive: false
                        ),
                        nil
                    )
                }

            case .jiosaavn:
                let hits = (try? await SaavnService.searchSongs(query: "\(track.title) \(track.displayArtist)", limit: 3)) ?? []
                if let match = hits.first, let url = match.resolvedPlaybackURL(quality: quality) {
                    return (
                        url,
                        StreamFormatInfo(
                            sourceLabel: "JioSaavn AAC",
                            codec: "AAC",
                            bitrateKbps: quality.rawValue,
                            container: url.pathExtension.uppercased().isEmpty ? "MP4" : url.pathExtension.uppercased(),
                            engineLabel: "AVPlayer",
                            host: url.host ?? "saavncdn.com",
                            isOffline: false,
                            isLossless: false,
                            eqActive: false
                        ),
                        match.streamURLs
                    )
                }

            case .youtubeMusic:
                continue // InnerTube provides catalog/discovery metadata; playback resolves via enabled audio providers.
            }
        }
        return nil
    }
}
