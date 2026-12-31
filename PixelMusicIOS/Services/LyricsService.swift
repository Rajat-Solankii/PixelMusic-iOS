import Foundation

enum LyricsService {
    private static let lrcRedBase = "https://lrc.red"
    private static let lrcLibBase = "https://lrclib.net/api"
    private static let userAgent = "PixelMusic-iOS/1.0 (https://pixelmusic.me)"
    private static let isrcRegex = try! NSRegularExpression(pattern: "^[A-Z0-9]{12}$")

    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 8
        cfg.timeoutIntervalForResource = 12
        return URLSession(configuration: cfg)
    }()

    static func fetchLyrics(title: String, artist: String, durationSeconds: Double) async -> LyricsResult? {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return nil }

        if let red = await fetchFromLrcRed(title: cleanTitle, artist: artist, durationSeconds: durationSeconds) {
            return red
        }
        return await fetchFromLrcLib(title: cleanTitle, artist: artist, durationSeconds: durationSeconds)
    }

    // MARK: - lrc.red

    private struct LrcRedSearch: Decodable {
        let hits: [LrcRedHit]
    }

    private struct LrcRedHit: Decodable {
        let isrc: String?
        let title: String?
        let artist: String?
        let duration: Double?
    }

    private static func fetchFromLrcRed(title: String, artist: String, durationSeconds: Double) async -> LyricsResult? {
        let query = "\(title) \(artist)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "\(lrcRedBase)/search.json?q=\(encoded)") else { return nil }

        var req = URLRequest(url: url)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        guard let (data, resp) = try? await session.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(LrcRedSearch.self, from: data) else {
            return nil
        }

        let targetNorm = normalize(title)
        let candidate = decoded.hits.first { hit in
            guard let isrc = hit.isrc?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
                  isValidISRC(isrc) else { return false }
            let hitNorm = normalize(hit.title ?? "")
            if hitNorm != targetNorm && !hitNorm.contains(targetNorm) && !targetNorm.contains(hitNorm) {
                return false
            }
            if durationSeconds > 0, let d = hit.duration, d > 0 {
                let tolerance = max(5.0, durationSeconds * 0.05)
                if abs(d - durationSeconds) > tolerance { return false }
            }
            return true
        }

        guard let best = candidate,
              let isrc = best.isrc?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
              let docURL = URL(string: "\(lrcRedBase)/s/\(isrc).ttml") else {
            return nil
        }

        var docReq = URLRequest(url: docURL)
        docReq.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        guard let (ttmlData, docResp) = try? await session.data(for: docReq),
              let docHttp = docResp as? HTTPURLResponse, (200...299).contains(docHttp.statusCode),
              let ttml = String(data: ttmlData, encoding: .utf8) else {
            return nil
        }

        return parseTTML(ttml)
    }

    // MARK: - LRCLIB fallback

    private struct LrcLibRecord: Decodable {
        let syncedLyrics: String?
        let plainLyrics: String?
    }

    private static func fetchFromLrcLib(title: String, artist: String, durationSeconds: Double) async -> LyricsResult? {
        var components = URLComponents(string: "\(lrcLibBase)/get")!
        var items = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        if durationSeconds > 0 {
            items.append(URLQueryItem(name: "duration", value: String(Int(durationSeconds.rounded()))))
        }
        components.queryItems = items
        guard let url = components.url else { return nil }

        var req = URLRequest(url: url)
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await session.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let record = try? JSONDecoder().decode(LrcLibRecord.self, from: data) else {
            return nil
        }

        if let synced = record.syncedLyrics, !synced.isEmpty {
            let lines = parseLRC(synced)
            if !lines.isEmpty {
                return LyricsResult(lines: lines, isSynced: true, isWordSynced: false, provider: "LRCLIB")
            }
        }
        if let plain = record.plainLyrics, !plain.isEmpty {
            let lines = plain.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .enumerated()
                .map { LyricsLine(id: $0.offset, timeSeconds: nil, text: $0.element) }
            if !lines.isEmpty {
                return LyricsResult(lines: lines, isSynced: false, isWordSynced: false, provider: "LRCLIB")
            }
        }
        return nil
    }

    // MARK: - Parsers (Line + Word-level Karaoke)

    static func parseLRC(_ text: String) -> [LyricsLine] {
        guard let regex = try? NSRegularExpression(pattern: "\\[(\\d{1,2}):(\\d{2})(?:\\.(\\d{1,3}))?\\](.*)") else {
            return []
        }
        var lines: [(Double, String)] = []
        for raw in text.components(separatedBy: .newlines) {
            let nsRange = NSRange(raw.startIndex..<raw.endIndex, in: raw)
            guard let match = regex.firstMatch(in: raw, range: nsRange),
                  let minR = Range(match.range(at: 1), in: raw),
                  let secR = Range(match.range(at: 2), in: raw),
                  let textR = Range(match.range(at: 4), in: raw) else { continue }
            let mins = Double(raw[minR]) ?? 0
            let secs = Double(raw[secR]) ?? 0
            var frac = 0.0
            if match.range(at: 3).location != NSNotFound, let fracR = Range(match.range(at: 3), in: raw) {
                let f = String(raw[fracR])
                let div = f.count == 1 ? 10.0 : (f.count == 2 ? 100.0 : 1000.0)
                frac = (Double(f) ?? 0) / div
            }
            let lyric = String(raw[textR]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !lyric.isEmpty else { continue }
            lines.append((mins * 60.0 + secs + frac, lyric))
        }
        return lines.sorted { $0.0 < $1.0 }.enumerated().map {
            LyricsLine(id: $0.offset, timeSeconds: $0.element.0, text: $0.element.1)
        }
    }

    static func parseTTML(_ ttml: String) -> LyricsResult? {
        guard !ttml.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let timingNone = ttml.range(of: #"(?:lrc|itunes):timing\s*=\s*"none""#, options: [.regularExpression, .caseInsensitive]) != nil

        let pRegex = try? NSRegularExpression(pattern: "<p\\b([^>]*)>(.*?)</p>", options: [.caseInsensitive, .dotMatchesLineSeparators])
        let spanRegex = try? NSRegularExpression(pattern: "<span\\b([^>]*)>(.*?)</span>", options: [.caseInsensitive, .dotMatchesLineSeparators])
        let beginRegex = try? NSRegularExpression(pattern: "\\bbegin=\"([^\"]+)\"")
        let endRegex = try? NSRegularExpression(pattern: "\\bend=\"([^\"]+)\"")
        let tagRegex = try? NSRegularExpression(pattern: "<[^>]+>")

        var timed: [(Double, String, [LyricsWord])] = []
        var plain: [String] = []
        var hasWordTimings = false

        if let pRegex {
            let full = NSRange(ttml.startIndex..<ttml.endIndex, in: ttml)
            for match in pRegex.matches(in: ttml, range: full) {
                guard let attrR = Range(match.range(at: 1), in: ttml),
                      let bodyR = Range(match.range(at: 2), in: ttml) else { continue }
                let attrs = String(ttml[attrR])
                let rawBody = String(ttml[bodyR])

                var words: [LyricsWord] = []
                if !timingNone, let spanRegex, let beginRegex {
                    let bRange = NSRange(rawBody.startIndex..<rawBody.endIndex, in: rawBody)
                    let spans = spanRegex.matches(in: rawBody, range: bRange)
                    for (idx, sm) in spans.enumerated() {
                        guard let sAttrR = Range(sm.range(at: 1), in: rawBody),
                              let sBodyR = Range(sm.range(at: 2), in: rawBody) else { continue }
                        let sAttrs = String(rawBody[sAttrR])
                        var sText = String(rawBody[sBodyR])
                        if let tagRegex {
                            let sr = NSRange(sText.startIndex..<sText.endIndex, in: sText)
                            sText = tagRegex.stringByReplacingMatches(in: sText, range: sr, withTemplate: "")
                        }
                        let cleanWord = SaavnService.unescapeHTML(sText).trimmingCharacters(in: .whitespacesAndNewlines)
                        let sARange = NSRange(sAttrs.startIndex..<sAttrs.endIndex, in: sAttrs)
                        if !cleanWord.isEmpty,
                           let bm = beginRegex.firstMatch(in: sAttrs, range: sARange),
                           let br = Range(bm.range(at: 1), in: sAttrs),
                           let start = parseTTMLTime(String(sAttrs[br])) {
                            var endSec: Double? = nil
                            if let endRegex,
                               let em = endRegex.firstMatch(in: sAttrs, range: sARange),
                               let er = Range(em.range(at: 1), in: sAttrs) {
                                endSec = parseTTMLTime(String(sAttrs[er]))
                            }
                            words.append(LyricsWord(id: idx, startSeconds: start, endSeconds: endSec, text: cleanWord))
                        }
                    }
                    if !words.isEmpty { hasWordTimings = true }
                }

                var body = rawBody
                if let tagRegex {
                    let bRange = NSRange(body.startIndex..<body.endIndex, in: body)
                    body = tagRegex.stringByReplacingMatches(in: body, range: bRange, withTemplate: " ")
                }
                let text = SaavnService.unescapeHTML(body)
                    .components(separatedBy: .whitespacesAndNewlines)
                    .filter { !$0.isEmpty }
                    .joined(separator: " ")
                guard !text.isEmpty else { continue }
                plain.append(text)

                if !timingNone, let beginRegex {
                    let aRange = NSRange(attrs.startIndex..<attrs.endIndex, in: attrs)
                    if let bm = beginRegex.firstMatch(in: attrs, range: aRange),
                       let br = Range(bm.range(at: 1), in: attrs),
                       let seconds = parseTTMLTime(String(attrs[br])) {
                        timed.append((seconds, text, words))
                    } else if let firstWord = words.first {
                        timed.append((firstWord.startSeconds, text, words))
                    }
                }
            }
        }

        if !timed.isEmpty {
            let distinct = Set(timed.map { Int(($0.0 * 100).rounded()) })
            if !(timed.count >= 2 && distinct.count == 1 && distinct.contains(0)) {
                let sorted = timed.sorted { $0.0 < $1.0 }.enumerated().map {
                    LyricsLine(id: $0.offset, timeSeconds: $0.element.0, text: $0.element.1, words: $0.element.2)
                }
                return LyricsResult(lines: sorted, isSynced: true, isWordSynced: hasWordTimings, provider: "lrc.red")
            }
        }

        guard !plain.isEmpty else { return nil }
        return LyricsResult(
            lines: plain.enumerated().map { LyricsLine(id: $0.offset, timeSeconds: nil, text: $0.element) },
            isSynced: false,
            isWordSynced: false,
            provider: "lrc.red"
        )
    }

    static func parseTTMLTime(_ raw: String) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix("ms"), let val = Double(trimmed.dropLast(2)) {
            return val / 1000.0
        }
        if trimmed.hasSuffix("s"), let val = Double(trimmed.dropLast(1)) {
            return val
        }
        let parts = trimmed.split(separator: ":").compactMap { Double($0) }
        switch parts.count {
        case 3: return parts[0] * 3600 + parts[1] * 60 + parts[2]
        case 2: return parts[0] * 60 + parts[1]
        case 1: return parts[0]
        default: return nil
        }
    }

    static func isValidISRC(_ raw: String) -> Bool {
        let range = NSRange(raw.startIndex..<raw.endIndex, in: raw)
        return isrcRegex.firstMatch(in: raw, range: range) != nil
    }

    private static func normalize(_ s: String) -> String {
        s.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
