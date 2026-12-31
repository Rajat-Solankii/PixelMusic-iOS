import Foundation

enum AnnouncementsService {
    private static let endpoint = "https://www.pixelmusic.me/api/wishes?config=1"

    private struct ConfigPayload: Decodable {
        let announcements: [RawAnnouncement]?
        let announcement: RawAnnouncement?
    }

    private struct RawAnnouncement: Decodable {
        let id: String?
        let title: String?
        let message: String?
        let buttonLabel: String?
        let buttonUrl: String?
        let publishedAt: Double?
    }

    static func fetchAnnouncements() async -> [AppAnnouncement] {
        guard let url = URL(string: endpoint) else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let payload = try? JSONDecoder().decode(ConfigPayload.self, from: data) else {
            return []
        }

        let rawList = payload.announcements ?? (payload.announcement.map { [$0] } ?? [])
        return rawList.compactMap { item -> AppAnnouncement? in
            guard let id = item.id?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty,
                  let title = item.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else {
                return nil
            }
            let safeURL = (item.buttonUrl?.trimmingCharacters(in: .whitespacesAndNewlines))
                .flatMap { $0.hasPrefix("https://") ? $0 : nil }
            let safeLabel = safeURL != nil ? item.buttonLabel?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
            return AppAnnouncement(
                id: id,
                title: String(title.prefix(80)),
                message: String((item.message ?? "").prefix(600)),
                buttonLabel: safeLabel?.isEmpty == true ? nil : safeLabel.map { String($0.prefix(30)) },
                buttonURL: safeURL,
                publishedAt: item.publishedAt ?? 0
            )
        }
    }
}
