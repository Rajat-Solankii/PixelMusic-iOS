import SwiftUI
import Security

enum ListenBrainzCredential {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.unshoo.pixelmusic.ios.listenbrainz",
         kSecAttrAccount as String: "listenbrainz"]
    }
    static func save(_ token: String) -> Bool {
        let attributes: [String: Any] = [kSecValueData as String: Data(token.utf8),
                                       kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let result = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if result == errSecItemNotFound {
            return SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil) == errSecSuccess
        }
        return result == errSecSuccess
    }
    static func read() -> String {
        var request = query
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
    static func clear() -> Bool {
        let result = SecItemDelete(query as CFDictionary)
        return result == errSecSuccess || result == errSecItemNotFound
    }
}

struct AccountPage: View {
    @EnvironmentObject private var store: LocalStore
    @ObservedObject private var selfHosted = SelfHostedAccountStore.shared
    @State private var token = ""
    @State private var waiting = false
    @State private var error = ""
    var body: some View {
        Form {
            Section("Self-hosted & cloud") {
                NavigationLink { NavidromeAccountView() } label: {
                    Label(selfHosted.isNavidromeConnected ? "Navidrome (Connected)" : "Navidrome / OpenSubsonic", systemImage: "server.rack")
                }
                NavigationLink { JellyfinAccountView() } label: {
                    Label(selfHosted.isJellyfinConnected ? "Jellyfin (Connected)" : "Jellyfin Music", systemImage: "externaldrive.connected.to.line.below")
                }
                NavigationLink { GDriveAccountView() } label: {
                    Label(KeychainSecret.read(account: GDriveClient.accessTokenAccount).isEmpty ? "Google Drive" : "Google Drive (Connected)", systemImage: "externaldrive.fill.badge.icloud")
                }
            }
            Section("Music websites") {
                ForEach(MusicAccount.allCases) { item in
                    NavigationLink(item.rawValue) { ProviderPage(account: item) }
                }
            }
            Section {
                if store.preferences.listenBrainzUsername.isEmpty {
                    SecureField("ListenBrainz user token", text: $token).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Connect ListenBrainz") {
                        let value = token.trimmingCharacters(in: .whitespacesAndNewlines)
                        waiting = true
                        error = ""
                        Task {
                            defer { waiting = false }
                            switch await ListenBrainzService.validateToken(value) {
                            case .success(let user):
                                guard ListenBrainzCredential.save(value) else { error = "Could not save the token in Keychain."; return }
                                store.updatePreferences { $0.listenBrainzUsername = user; $0.scrobbleEnabled = false }
                                token = ""
                            case .failure(let reason): error = reason.localizedDescription
                            }
                        }
                    }.disabled(waiting || token.isEmpty)
                    if waiting { ProgressView() }
                } else {
                    LabeledContent("ListenBrainz", value: store.preferences.listenBrainzUsername)
                    Toggle("Share listening activity", isOn: store.setting(\.scrobbleEnabled))
                    Button("Disconnect", role: .destructive) {
                        guard ListenBrainzCredential.clear() else { error = "Could not remove the token."; return }
                        store.updatePreferences { $0.listenBrainzUsername = ""; $0.listenBrainzToken = ""; $0.scrobbleEnabled = false }
                    }
                }
                if !error.isEmpty { Text(error).foregroundStyle(.secondary) }
            } header: { Text("ListenBrainz") } footer: {
                Text("Sharing sends the song, artist, album and listening time to ListenBrainz. Connecting alone leaves sharing off.")
            }
        }
    }
}
