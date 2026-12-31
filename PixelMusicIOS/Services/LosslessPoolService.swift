import Foundation

enum LosslessPoolService {
    struct ProbeResult: Equatable {
        let reachable: Bool
        let message: String
        let statusCode: Int?
    }

    static func probe(baseURL rawBase: String, apiKey rawKey: String) async -> ProbeResult {
        let base = rawBase.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard base.hasPrefix("https://"), let url = URL(string: "\(base)/api/sources") else {
            return ProbeResult(reachable: false, message: "Use a valid https:// pool URL.", statusCode: nil)
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty {
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                return ProbeResult(reachable: false, message: "Invalid server response.", statusCode: nil)
            }
            if (200...299).contains(http.statusCode) {
                let bytes = data.count
                return ProbeResult(reachable: true, message: "Connected (\(bytes) bytes received).", statusCode: http.statusCode)
            }
            if http.statusCode == 401 || http.statusCode == 403 {
                return ProbeResult(reachable: false, message: "Unauthorized — check your API read key (atp_…).", statusCode: http.statusCode)
            }
            return ProbeResult(reachable: false, message: "Server returned HTTP \(http.statusCode).", statusCode: http.statusCode)
        } catch {
            return ProbeResult(reachable: false, message: error.localizedDescription, statusCode: nil)
        }
    }
}
