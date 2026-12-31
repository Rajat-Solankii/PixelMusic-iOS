import SwiftUI

// MARK: - HTTP JSON Add-ons Settings, Configuration & Catalog Picker

struct AddonsSettingsView: View {
    @ObservedObject private var config = StreamingConfigStore.shared
    @State private var manifestInput = ""
    @State private var installing = false
    @State private var message = ""
    @State private var selectedForConfig: InstalledHttpAddon?
    @State private var selectedForCatalog: InstalledHttpAddon?

    var body: some View {
        Form {
            Section {
                TextField("https://your-addon.example/manifest.json", text: $manifestInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                Button("Install HTTP add-on") {
                    Task { await install() }
                }
                .disabled(installing || manifestInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if installing { ProgressView() }
                if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
            } header: {
                Text("Add new add-on")
            } footer: {
                Text("Compatible with HTTP JSON manifests exposing /manifest.json, /search?q=, and /stream/{id}. JavaScript/QuickJS modules are Android-only.")
            }

            Section("Installed (\(config.installedAddons.count))") {
                if config.installedAddons.isEmpty {
                    Text("No add-ons installed yet.").foregroundStyle(.secondary)
                } else {
                    ForEach(config.installedAddons) { addon in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(addon.name).font(.headline)
                                    Text("v\(addon.version) · \(addon.sourceURL)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Toggle("", isOn: Binding(
                                    get: { addon.isEnabled },
                                    set: { val in
                                        var updated = addon
                                        updated.isEnabled = val
                                        config.updateAddon(updated)
                                    }
                                ))
                                .labelsHidden()
                            }
                            HStack(spacing: 10) {
                                Button("Browse catalog") { selectedForCatalog = addon }
                                    .buttonStyle(.bordered)
                                    .font(.caption)
                                Button("Settings") { selectedForConfig = addon }
                                    .buttonStyle(.bordered)
                                    .font(.caption)
                                Spacer()
                                Button(role: .destructive) {
                                    config.removeAddon(id: addon.id)
                                } label: {
                                    Image(systemName: "trash")
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle("HTTP Add-ons")
        .sheet(item: $selectedForConfig) { addon in
            AddonSettingsSheet(addon: addon)
        }
        .sheet(item: $selectedForCatalog) { addon in
            CatalogPickerSheet(addon: addon)
        }
    }

    private func install() async {
        installing = true
        message = ""
        defer { installing = false }
        switch await HttpAddonService.fetchManifest(rawURL: manifestInput) {
        case .success(let addon):
            config.addOrReplaceAddon(addon)
            manifestInput = ""
            message = "Installed \(addon.name) v\(addon.version)."
        case .failure(let err):
            message = err.localizedDescription
        }
    }
}

struct AddonSettingsSheet: View {
    @ObservedObject private var config = StreamingConfigStore.shared
    @Environment(\.dismiss) private var dismiss
    @State var addon: InstalledHttpAddon

    var body: some View {
        NavigationStack {
            Form {
                Section("General") {
                    Toggle("Enabled", isOn: $addon.isEnabled)
                    Toggle("Allow offline downloads", isOn: $addon.allowDownloads)
                }

                if !addon.settingsSpecs.isEmpty {
                    Section("Add-on options") {
                        ForEach(addon.settingsSpecs) { spec in
                            let binding = Binding<String>(
                                get: { addon.settingValues[spec.key] ?? spec.defaultValue },
                                set: { addon.settingValues[spec.key] = $0 }
                            )
                            switch spec.type {
                            case "toggle":
                                Toggle(spec.label, isOn: Binding(
                                    get: { binding.wrappedValue.lowercased() == "true" || binding.wrappedValue == "1" },
                                    set: { binding.wrappedValue = $0 ? "true" : "false" }
                                ))
                            case "select":
                                Picker(spec.label, selection: binding) {
                                    ForEach(spec.options) { opt in
                                        Text(opt.label).tag(opt.value)
                                    }
                                }
                            default:
                                TextField(spec.label, text: binding)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                            }
                        }
                    }
                }
            }
            .navigationTitle(addon.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        config.updateAddon(addon)
                        dismiss()
                    }
                }
            }
        }
    }
}

struct CatalogPickerSheet: View {
    let addon: InstalledHttpAddon

    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var searching = false
    @State private var results: [AddonTrackCandidate] = []
    @State private var status = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("Search \(addon.name)…", text: $query)
                            .submitLabel(.search)
                            .onSubmit { Task { await runSearch() } }
                        Button("Go") { Task { await runSearch() } }
                            .disabled(searching || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                if searching {
                    Section { ProgressView("Searching…") }
                } else if !status.isEmpty {
                    Section { Text(status).font(.footnote).foregroundStyle(.secondary) }
                }

                Section("Results") {
                    ForEach(results) { item in
                        Button {
                            Task { await playCandidate(item) }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(.headline)
                                HStack {
                                    Text(item.artists.joined(separator: ", "))
                                    if let q = item.qualityLabel {
                                        Text("· \(q)")
                                    }
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle(addon.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    private func runSearch() async {
        searching = true
        status = ""
        defer { searching = false }
        let items = await HttpAddonService.searchTracks(addon: addon, query: query)
        results = items
        if items.isEmpty { status = "No matching items returned." }
    }

    private func playCandidate(_ item: AddonTrackCandidate) async {
        guard let resolved = await HttpAddonService.resolveStream(addon: addon, candidate: item) else {
            status = "Could not resolve a playable stream for \(item.title)."
            return
        }
        let track = Track(
            id: "addon_\(addon.id)_\(item.id)",
            title: item.title,
            artist: item.artists.joined(separator: ", "),
            album: item.album ?? "",
            durationSeconds: Double(item.durationMs ?? 0) / 1000.0,
            artworkURL: item.artworkURL,
            streamURLs: ["320kbps": resolved.url.absoluteString],
            source: .online
        )
        player.play(track: track)
        dismiss()
    }
}

// MARK: - Navidrome / OpenSubsonic Login & Library

struct NavidromeAccountView: View {
    @ObservedObject private var accounts = SelfHostedAccountStore.shared
    @EnvironmentObject private var player: AudioPlayerEngine
    @State private var serverURL = ""
    @State private var username = ""
    @State private var password = ""
    @State private var connecting = false
    @State private var message = ""
    @State private var query = ""
    @State private var songs: [Track] = []

    var body: some View {
        Form {
            if accounts.isNavidromeConnected {
                Section("Connected server") {
                    LabeledContent("Server", value: accounts.navidromeURL)
                    LabeledContent("User", value: accounts.navidromeUser)
                    LabeledContent("API", value: accounts.navidromeVersion)
                    Button("Disconnect", role: .destructive) {
                        accounts.disconnectNavidrome()
                        songs = []
                    }
                }
                Section("Library") {
                    HStack {
                        TextField("Search server…", text: $query)
                            .submitLabel(.search)
                            .onSubmit { Task { await loadSongs(search: query) } }
                        Button("Search") { Task { await loadSongs(search: query) } }
                    }
                    Button("Load random tracks") { Task { await loadSongs(search: "") } }
                    ForEach(songs) { track in
                        Button {
                            player.play(track: track, in: songs)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(track.title).font(.headline)
                                Text(track.displayArtist).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } else {
                Section("Sign in") {
                    TextField("https://music.example.com", text: $serverURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    TextField("Username", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Password", text: $password)
                    Button("Connect") { Task { await connect() } }
                        .disabled(connecting || serverURL.isEmpty || username.isEmpty || password.isEmpty)
                    if connecting { ProgressView() }
                    if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
                }
            }
        }
        .navigationTitle("Navidrome")
        .task {
            if accounts.isNavidromeConnected && songs.isEmpty {
                await loadSongs(search: "")
            }
        }
    }

    private func connect() async {
        connecting = true
        message = ""
        defer { connecting = false }
        switch await NavidromeClient.ping(serverURL: serverURL, username: username, password: password) {
        case .success(let version):
            if accounts.saveNavidrome(url: serverURL, user: username, password: password, version: version) {
                password = ""
                await loadSongs(search: "")
            } else {
                message = "Could not store credentials in Keychain."
            }
        case .failure(let err):
            message = err.localizedDescription
        }
    }

    private func loadSongs(search: String) async {
        let pwd = KeychainSecret.read(account: NavidromeClient.passwordAccount)
        guard !pwd.isEmpty else { return }
        if search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            songs = await NavidromeClient.recentSongs(serverURL: accounts.navidromeURL, username: accounts.navidromeUser, password: pwd)
        } else {
            songs = await NavidromeClient.searchSongs(serverURL: accounts.navidromeURL, username: accounts.navidromeUser, password: pwd, query: search)
        }
    }
}

// MARK: - Jellyfin Login & Library

struct JellyfinAccountView: View {
    @ObservedObject private var accounts = SelfHostedAccountStore.shared
    @EnvironmentObject private var player: AudioPlayerEngine
    @State private var serverURL = ""
    @State private var username = ""
    @State private var password = ""
    @State private var connecting = false
    @State private var message = ""
    @State private var query = ""
    @State private var songs: [Track] = []

    var body: some View {
        Form {
            if accounts.isJellyfinConnected {
                Section("Connected server") {
                    LabeledContent("Server", value: accounts.jellyfinURL)
                    LabeledContent("User", value: accounts.jellyfinUser)
                    Button("Disconnect", role: .destructive) {
                        accounts.disconnectJellyfin()
                        songs = []
                    }
                }
                Section("Music library") {
                    HStack {
                        TextField("Search Jellyfin…", text: $query)
                            .submitLabel(.search)
                            .onSubmit { Task { await loadSongs(search: query) } }
                        Button("Search") { Task { await loadSongs(search: query) } }
                    }
                    Button("Refresh library") { Task { await loadSongs(search: "") } }
                    ForEach(songs) { track in
                        Button {
                            player.play(track: track, in: songs)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(track.title).font(.headline)
                                Text(track.displayArtist).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } else {
                Section("Sign in") {
                    TextField("https://jellyfin.example.com", text: $serverURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    TextField("Username", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Password", text: $password)
                    Button("Connect") { Task { await connect() } }
                        .disabled(connecting || serverURL.isEmpty || username.isEmpty || password.isEmpty)
                    if connecting { ProgressView() }
                    if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
                }
            }
        }
        .navigationTitle("Jellyfin")
        .task {
            if accounts.isJellyfinConnected && songs.isEmpty {
                await loadSongs(search: "")
            }
        }
    }

    private func connect() async {
        connecting = true
        message = ""
        defer { connecting = false }
        switch await JellyfinClient.authenticate(serverURL: serverURL, username: username, password: password) {
        case .success(let auth):
            if accounts.saveJellyfin(url: serverURL, auth: auth) {
                password = ""
                await loadSongs(search: "")
            } else {
                message = "Could not store token in Keychain."
            }
        case .failure(let err):
            message = err.localizedDescription
        }
    }

    private func loadSongs(search: String) async {
        let token = KeychainSecret.read(account: JellyfinClient.tokenAccount)
        guard !token.isEmpty else { return }
        songs = await JellyfinClient.fetchAudioItems(
            serverURL: accounts.jellyfinURL,
            userId: accounts.jellyfinUserId,
            token: token,
            search: search
        )
    }
}
