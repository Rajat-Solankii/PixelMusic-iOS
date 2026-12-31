import Foundation
import Security
import Combine
import UIKit

// MARK: - Keychain Helper

enum KeychainSecret {
    private static let servicePrefix = "com.unshoo.pixelmusic.ios."

    private static func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servicePrefix + account,
            kSecAttrAccount as String: account
        ]
    }

    @discardableResult
    static func save(_ value: String, account: String) -> Bool {
        let query = baseQuery(account: account)
        let data = Data(value.utf8)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let addQuery = query.merging(attributes) { _, new in new }
            return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }

    static func read(account: String) -> String {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else {
            return ""
        }
        return String(decoding: data, as: UTF8.self)
    }

    @discardableResult
    static func clear(account: String) -> Bool {
        let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}

// MARK: - Crash & Diagnostic Logs

struct CrashLogEntry: Identifiable, Codable, Equatable {
    let id: UUID
    let timestamp: Date
    let category: String
    let message: String
    let detail: String
    let appVersion: String
    let iosVersion: String

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        category: String,
        message: String,
        detail: String = "",
        appVersion: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0",
        iosVersion: String = "iOS"
    ) {
        self.id = id
        self.timestamp = timestamp
        self.category = category
        self.message = message
        self.detail = detail
        self.appVersion = appVersion
        self.iosVersion = iosVersion
    }

    var formattedDate: String {
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .medium
        return df.string(from: timestamp)
    }

    var fullText: String {
        var parts = [
            "[\(formattedDate)] [\(category)]",
            "App: PixelMusic iOS v\(appVersion) · iOS \(iosVersion)",
            "Error: \(message)"
        ]
        if !detail.isEmpty {
            parts.append("Detail: \(detail)")
        }
        return parts.joined(separator: "\n")
    }
}

@MainActor
final class CrashLogStore: ObservableObject {
    static let shared = CrashLogStore()

    @Published private(set) var entries: [CrashLogEntry] = []

    private let storageKey = "pixelmusic.crashLogs.v1"
    private let maxEntries = 40

    private init() {
        load()
    }

    func record(category: String, message: String, detail: String = "") {
        let cleanMsg = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanMsg.isEmpty else { return }
        let entry = CrashLogEntry(
            category: category,
            message: String(cleanMsg.prefix(400)),
            detail: String(detail.prefix(1500)),
            iosVersion: UIDevice.current.systemVersion
        )
        entries.insert(entry, at: 0)
        if entries.count > maxEntries {
            entries = Array(entries.prefix(maxEntries))
        }
        persist()
    }

    func clear() {
        entries = []
        UserDefaults.standard.removeObject(forKey: storageKey)
    }

    func exportReport() -> String {
        guard !entries.isEmpty else { return "No diagnostic events recorded." }
        return entries.map(\.fullText).joined(separator: "\n\n---\n\n")
    }

    nonisolated static func appendToBuffer(_ existing: [CrashLogEntry], entry: CrashLogEntry, limit: Int = 40) -> [CrashLogEntry] {
        var next = [entry] + existing
        if next.count > limit {
            next = Array(next.prefix(limit))
        }
        return next
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([CrashLogEntry].self, from: data) else {
            return
        }
        entries = decoded
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}

// MARK: - App Update Checker

struct AppReleaseInfo: Equatable {
    let tagName: String
    let title: String
    let notes: String
    let htmlURL: URL
    let publishedAt: String
    let isPrerelease: Bool
    let isNewerThanCurrent: Bool
}

enum AppUpdateService {
    static let defaultOwner = "Rajat-Solankii"
    static let defaultRepo = "PixelMusic-iOS"

    static func compareVersions(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let a = numericParts(lhs)
        let b = numericParts(rhs)
        let count = max(a.count, b.count)
        for i in 0..<count {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av < bv { return .orderedAscending }
            if av > bv { return .orderedDescending }
        }
        return .orderedSame
    }

    private static func numericParts(_ raw: String) -> [Int] {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "v", with: "")
            .split(separator: "-", maxSplits: 1)
            .first.map(String.init) ?? ""
        return cleaned.split(separator: ".").map { Int($0) ?? 0 }
    }

    private struct GitHubReleasePayload: Decodable {
        let tagName: String
        let name: String?
        let body: String?
        let htmlUrl: String
        let publishedAt: String?
        let prerelease: Bool?

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case name, body, prerelease
            case htmlUrl = "html_url"
            case publishedAt = "published_at"
        }
    }

    static func checkLatest(
        owner: String = defaultOwner,
        repo: String = defaultRepo,
        currentVersion: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    ) async -> Result<AppReleaseInfo, Error> {
        guard let url = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/releases/latest") else {
            return .failure(NSError(domain: "AppUpdate", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid repository URL."]))
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("PixelMusic-iOS/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                return .failure(NSError(domain: "AppUpdate", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid server response."]))
            }
            if http.statusCode == 404 {
                return .failure(NSError(domain: "AppUpdate", code: 404, userInfo: [NSLocalizedDescriptionKey: "No published GitHub releases yet. Builds are available in Actions."]))
            }
            guard (200...299).contains(http.statusCode) else {
                return .failure(NSError(domain: "AppUpdate", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "GitHub returned HTTP \(http.statusCode)."]))
            }
            let payload = try JSONDecoder().decode(GitHubReleasePayload.self, from: data)
            guard let link = URL(string: payload.htmlUrl), link.scheme?.lowercased() == "https" else {
                return .failure(NSError(domain: "AppUpdate", code: 422, userInfo: [NSLocalizedDescriptionKey: "Invalid release link."]))
            }
            let newer = compareVersions(payload.tagName, currentVersion) == .orderedDescending
            return .success(AppReleaseInfo(
                tagName: payload.tagName,
                title: (payload.name ?? payload.tagName).trimmingCharacters(in: .whitespacesAndNewlines),
                notes: (payload.body ?? "No release notes provided.").trimmingCharacters(in: .whitespacesAndNewlines),
                htmlURL: link,
                publishedAt: payload.publishedAt ?? "",
                isPrerelease: payload.prerelease ?? false,
                isNewerThanCurrent: newer
            ))
        } catch {
            return .failure(error)
        }
    }
}

// MARK: - Birthday Surprise Service

struct BirthdaySiteConfig: Equatable {
    let mode: String
    let month: Int
    let day: Int

    static let defaultDate = (month: 12, day: 14)

    var dateLabel: String {
        var comps = DateComponents()
        comps.year = 2000
        comps.month = month
        comps.day = day
        let date = Calendar.current.date(from: comps) ?? Date()
        let df = DateFormatter()
        df.dateFormat = "MMMM d"
        return df.string(from: date)
    }

    func isActive(on date: Date, calendar: Calendar = .current) -> Bool {
        switch mode {
        case "on": return true
        case "off": return false
        default:
            let parts = calendar.dateComponents([.month, .day], from: date)
            return parts.month == month && parts.day == day
        }
    }

    static func parse(mode rawMode: String?, date rawDate: String?) -> BirthdaySiteConfig {
        let mode: String
        switch rawMode?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "on": mode = "on"
        case "off": mode = "off"
        default: mode = "auto"
        }
        var month = defaultDate.month
        var day = defaultDate.day
        if let rawDate {
            let pieces = rawDate.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "-")
            if pieces.count == 2,
               let m = Int(pieces[0]), (1...12).contains(m),
               let d = Int(pieces[1]), (1...31).contains(d) {
                month = m
                day = d
            }
        }
        return BirthdaySiteConfig(mode: mode, month: month, day: day)
    }
}

enum BirthdayWishResult: Equatable {
    case sent
    case notConfigured
    case rejected(String)
    case failed(String)
}

enum BirthdaySurpriseService {
    static let wishEndpoint = "https://www.pixelmusic.me/api/wishes"
    static let wishesPageURL = URL(string: "https://www.pixelmusic.me/#wishes")!
    static let trustedHosts: Set<String> = ["www.pixelmusic.me"]
    static let maxNameLength = 40
    static let maxMessageLength = 300

    static func isTrustedURL(_ raw: String?) -> Bool {
        guard let raw, let url = URL(string: raw),
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased() else {
            return false
        }
        return trustedHosts.contains(host)
    }

    static func fetchSiteConfig() async -> BirthdaySiteConfig {
        guard let url = URL(string: "\(wishEndpoint)?config=1") else {
            return BirthdaySiteConfig.parse(mode: nil, date: nil)
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return BirthdaySiteConfig.parse(mode: nil, date: nil)
        }
        return BirthdaySiteConfig.parse(
            mode: obj["mode"] as? String,
            date: obj["date"] as? String
        )
    }

    static func sendWish(name: String, message: String) async -> BirthdayWishResult {
        let trimmedMessage = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedMessage.isEmpty else { return .rejected("message_required") }
        guard let url = URL(string: wishEndpoint) else { return .notConfigured }

        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload: [String: Any] = [
            "name": String((cleanName.isEmpty ? "A PixelMusic listener" : cleanName).prefix(maxNameLength)),
            "message": String(trimmedMessage.prefix(maxMessageLength)),
            "platform": "ios",
            "appVersion": version,
            "sentAt": Int64(Date().timeIntervalSince1970 * 1000)
        ]

        guard let body = try? JSONSerialization.data(withJSONObject: payload) else {
            return .failed("Could not encode wish.")
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 10
        req.httpBody = body
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                return .failed("Invalid server response.")
            }
            if (200...299).contains(http.statusCode) {
                return .sent
            }
            if http.statusCode == 503 {
                return .notConfigured
            }
            if http.statusCode == 422 || http.statusCode == 429 {
                let reason = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
                return .rejected(reason ?? (http.statusCode == 429 ? "slow_down" : "not_kind"))
            }
            return .failed("Server returned HTTP \(http.statusCode).")
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}

// MARK: - Library Sync Progress Overlay State

@MainActor
final class LibrarySyncState: ObservableObject {
    static let shared = LibrarySyncState()

    @Published var isSyncing: Bool = false
    @Published var label: String = ""
    @Published var completed: Int = 0
    @Published var total: Int = 0

    var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1.0, max(0.0, Double(completed) / Double(total)))
    }

    func begin(label: String, total: Int = 0) {
        self.label = label
        self.completed = 0
        self.total = total
        self.isSyncing = true
    }

    func update(completed: Int, label: String? = nil) {
        self.completed = completed
        if let label { self.label = label }
    }

    func end() {
        self.isSyncing = false
        self.label = ""
        self.completed = 0
        self.total = 0
    }
}
