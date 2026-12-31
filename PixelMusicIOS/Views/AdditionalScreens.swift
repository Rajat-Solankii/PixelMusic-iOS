import SwiftUI
import UIKit
import CoreImage.CIFilterBuiltins

// MARK: - Donate & UPI Payment Sheets

struct DonateOptionsView: View {
    var title: String = "Support PixelMusic"
    var upiNote: String = "Support PixelMusic"
    var upiAmountInr: Int? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var showUPI = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(title, systemImage: "heart.fill")
                            .font(.title3.bold())
                            .foregroundStyle(.pink)
                        Text("PixelMusic is free and built for music lovers. Support is completely optional.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                Section("Support options") {
                    Button {
                        showUPI = true
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("UPI (India)")
                                Text("GPay, PhonePe, Paytm, BHIM, FamPay")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "qrcode")
                        }
                    }

                    Link(destination: URL(string: "https://ko-fi.com/ianshulyadav")!) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Ko-fi (Global)")
                                Text("https://ko-fi.com/ianshulyadav")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "cup.and.saucer.fill")
                        }
                    }
                }
            }
            .navigationTitle("Donate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .sheet(isPresented: $showUPI) {
                UpiPaymentSheet(note: upiNote, amountInr: upiAmountInr)
            }
        }
    }
}

struct UpiPaymentSheet: View {
    let note: String
    let amountInr: Int?

    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    private let upiId = "anshulyadavv@fam"

    private var upiURIString: String {
        var comps = URLComponents()
        comps.scheme = "upi"
        comps.host = "pay"
        var items = [
            URLQueryItem(name: "pa", value: upiId),
            URLQueryItem(name: "pn", value: "PixelMusic"),
            URLQueryItem(name: "cu", value: "INR"),
            URLQueryItem(name: "tn", value: note)
        ]
        if let amountInr, amountInr > 0 {
            items.append(URLQueryItem(name: "am", value: String(amountInr)))
        }
        comps.queryItems = items
        return comps.string ?? "upi://pay?pa=\(upiId)&cu=INR"
    }

    private var qrImage: UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(upiURIString.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let context = CIContext()
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if let qrImage {
                        Image(uiImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 220, height: 220)
                            .padding(14)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                    VStack(spacing: 4) {
                        Text("UPI ID")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(upiId)
                            .font(.headline.monospaced())
                        if let amountInr {
                            Text("Amount: ₹\(amountInr)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack(spacing: 12) {
                        Button {
                            UIPasteboard.general.string = upiId
                            copied = true
                        } label: {
                            Label(copied ? "Copied" : "Copy UPI ID", systemImage: copied ? "checkmark" : "doc.on.doc")
                        }
                        .buttonStyle(.borderedProminent)

                        if let url = URL(string: upiURIString) {
                            Link(destination: url) {
                                Label("Open UPI App", systemImage: "arrow.up.right.square")
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
                .padding(24)
            }
            .navigationTitle("UPI Payment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

// MARK: - App Update Sheet

struct AppUpdateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var loading = false
    @State private var release: AppReleaseInfo?
    @State private var errorMessage = ""

    private var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Installed") {
                    LabeledContent("Version", value: currentVersion)
                    LabeledContent("Repository", value: "\(AppUpdateService.defaultOwner)/\(AppUpdateService.defaultRepo)")
                }

                if loading {
                    Section { ProgressView("Checking GitHub Releases…") }
                } else if let release {
                    Section(release.isNewerThanCurrent ? "Update available" : "Up to date") {
                        LabeledContent("Latest", value: release.tagName)
                        if !release.title.isEmpty {
                            Text(release.title).font(.headline)
                        }
                        Text(release.notes)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Link("Open release on GitHub", destination: release.htmlURL)
                    }
                } else if !errorMessage.isEmpty {
                    Section("Status") {
                        Text(errorMessage).foregroundStyle(.secondary)
                        Link("View builds on GitHub Actions", destination: URL(string: "https://github.com/\(AppUpdateService.defaultOwner)/\(AppUpdateService.defaultRepo)/actions")!)
                    }
                }

                Section {
                    Button("Check again") { Task { await check() } }
                        .disabled(loading)
                }
            }
            .navigationTitle("Check for updates")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .task { await check() }
        }
    }

    private func check() async {
        loading = true
        errorMessage = ""
        defer { loading = false }
        switch await AppUpdateService.checkLatest() {
        case .success(let info): release = info
        case .failure(let err): errorMessage = err.localizedDescription
        }
    }
}

// MARK: - Crash & Diagnostic Report Sheet

struct CrashReportSheet: View {
    @ObservedObject private var logStore = CrashLogStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        NavigationStack {
            List {
                if logStore.entries.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("No errors recorded", systemImage: "checkmark.seal.fill")
                                .font(.headline)
                                .foregroundStyle(.green)
                            Text("Playback, import, and network diagnostics will appear here if an issue occurs.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 8)
                    }
                } else {
                    Section("Actions") {
                        Button {
                            UIPasteboard.general.string = logStore.exportReport()
                            copied = true
                        } label: {
                            Label(copied ? "Copied full report" : "Copy full report", systemImage: copied ? "checkmark" : "doc.on.doc")
                        }
                        ShareLink(item: logStore.exportReport()) {
                            Label("Share diagnostic log", systemImage: "square.and.arrow.up")
                        }
                        Button("Clear logs", role: .destructive) {
                            logStore.clear()
                            copied = false
                        }
                    }

                    Section("Recorded events (\(logStore.entries.count))") {
                        ForEach(logStore.entries) { entry in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(entry.category.uppercased())
                                        .font(.caption.bold())
                                        .foregroundStyle(.red)
                                    Spacer()
                                    Text(entry.formattedDate)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Text(entry.message)
                                    .font(.subheadline.monospaced())
                                if !entry.detail.isEmpty {
                                    Text(entry.detail)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(4)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .navigationTitle("Crash & diagnostics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

// MARK: - Birthday Surprise Dialog

struct BirthdaySurpriseView: View {
    private struct GiftChoice: Identifiable {
        let id: String
        let label: String
        let amount: Int?
    }

    @Environment(\.dismiss) private var dismiss
    @State private var config = BirthdaySiteConfig.parse(mode: nil, date: nil)
    @State private var name = ""
    @State private var message = ""
    @State private var sending = false
    @State private var statusMessage = ""
    @State private var sent = false
    @State private var selectedGift: GiftChoice?

    private let gifts: [GiftChoice] = [
        GiftChoice(id: "coffee", label: "Coffee · ₹99", amount: 99),
        GiftChoice(id: "cake", label: "Cake · ₹249", amount: 249),
        GiftChoice(id: "party", label: "Party · ₹499", amount: 499),
        GiftChoice(id: "custom", label: "Custom amount", amount: nil)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(LinearGradient(
                                colors: [Color(hex: 0xFF7AA8), Color(hex: 0xB388FF)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ))
                        VStack(spacing: 8) {
                            Image(systemName: "gift.fill")
                                .font(.system(size: 46))
                                .foregroundStyle(.white)
                            Text("Birthday Celebration")
                                .font(.title2.bold())
                                .foregroundStyle(.white)
                            Text(config.dateLabel)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.9))
                        }
                        .padding(24)
                    }

                    if sent {
                        VStack(spacing: 10) {
                            Label("Wish sent!", systemImage: "sparkles")
                                .font(.headline)
                            Text("Thank you for celebrating with PixelMusic.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Link("View wishes on pixelmusic.me", destination: BirthdaySurpriseService.wishesPageURL)
                        }
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20))
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Send a wish")
                                .font(.headline)
                            TextField("Your name (optional)", text: $name)
                                .textFieldStyle(.roundedBorder)
                            TextField("Write a kind message…", text: $message, axis: .vertical)
                                .lineLimit(3...6)
                                .textFieldStyle(.roundedBorder)
                            if !statusMessage.isEmpty {
                                Text(statusMessage)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Button {
                                Task { await submitWish() }
                            } label: {
                                if sending {
                                    ProgressView().frame(maxWidth: .infinity)
                                } else {
                                    Label("Send wish", systemImage: "paperplane.fill").frame(maxWidth: .infinity)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(sending || message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                        .padding()
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Optional gift")
                            .font(.headline)
                        ForEach(gifts) { gift in
                            Button {
                                selectedGift = gift
                            } label: {
                                HStack {
                                    Text(gift.label)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                }
                                .padding()
                                .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                            }
                        }
                    }
                    .padding(.top, 4)
                }
                .padding(18)
            }
            .navigationTitle("Birthday Surprise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .task { config = await BirthdaySurpriseService.fetchSiteConfig() }
            .sheet(item: $selectedGift) { gift in
                DonateOptionsView(title: "Send a birthday gift", upiNote: "PixelMusic Birthday Gift", upiAmountInr: gift.amount)
            }
        }
    }

    private func submitWish() async {
        sending = true
        statusMessage = ""
        defer { sending = false }
        switch await BirthdaySurpriseService.sendWish(name: name, message: message) {
        case .sent:
            sent = true
        case .notConfigured:
            statusMessage = "Wishes endpoint is currently unavailable."
        case .rejected(let reason):
            statusMessage = "Could not accept wish (\(reason))."
        case .failed(let err):
            statusMessage = err
        }
    }
}

// MARK: - Streaming Provider & Order Sheets

struct StreamingProviderSheet: View {
    @ObservedObject private var config = StreamingConfigStore.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Online music sources") {
                    NavigationLink { ProviderOrderSheet() } label: {
                        Label("Provider priority order", systemImage: "arrow.up.arrow.down")
                    }
                    NavigationLink { MonochromeModuleView() } label: {
                        Label("Monochrome FLAC", systemImage: "waveform.badge.magnifyingglass")
                    }
                    NavigationLink { JioSaavnModuleView() } label: {
                        Label("JioSaavn AAC", systemImage: "bolt.horizontal.circle")
                    }
                    NavigationLink { InnerTubeXModuleView() } label: {
                        Label("YouTube Music (InnerTube)", systemImage: "play.rectangle.fill")
                    }
                    NavigationLink { AddonsSettingsView() } label: {
                        Label("HTTP Add-ons (\(config.installedAddons.count))", systemImage: "puzzlepiece.extension")
                    }
                }

                Section("Self-hosted & cloud") {
                    NavigationLink { NavidromeAccountView() } label: {
                        Label("Navidrome / OpenSubsonic", systemImage: "server.rack")
                    }
                    NavigationLink { JellyfinAccountView() } label: {
                        Label("Jellyfin Music", systemImage: "externaldrive.connected.to.line.below")
                    }
                    NavigationLink { GDriveAccountView() } label: {
                        Label("Google Drive", systemImage: "externaldrive.fill.badge.icloud")
                    }
                }

                Section("Website sign-in") {
                    NavigationLink { ProviderPage(account: .youtube) } label: {
                        Label("YouTube Music web", systemImage: "globe")
                    }
                    NavigationLink { ProviderPage(account: .spotify) } label: {
                        Label("Spotify web", systemImage: "globe")
                    }
                }
            }
            .navigationTitle("Streaming providers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

struct ProviderOrderSheet: View {
    @ObservedObject private var config = StreamingConfigStore.shared

    var body: some View {
        List {
            Section {
                ForEach(config.providerOrder) { provider in
                    HStack(spacing: 12) {
                        Image(systemName: provider.systemImage)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(provider.label).font(.headline)
                            Text(provider.subtitle).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { config.isEnabled(provider) },
                            set: { config.setEnabled(provider, enabled: $0) }
                        ))
                        .labelsHidden()
                    }
                }
                .onMove(perform: config.moveProvider)
            } header: {
                Text("Priority order")
            } footer: {
                Text("When playing a track without a cached stream URL, PixelMusic tries enabled providers from top to bottom. YouTube Music supplies discovery metadata while Monochrome, HTTP Add-ons, and JioSaavn resolve audio streams.")
            }
        }
        .navigationTitle("Provider order")
        .toolbar { EditButton() }
    }
}

// MARK: - Lossless / Module Detail Screens

struct MonochromeModuleView: View {
    @ObservedObject private var config = StreamingConfigStore.shared
    @State private var showMirrors = false
    @State private var probeText = ""
    @State private var testing = false

    var body: some View {
        Form {
            Section {
                Toggle("Enable Monochrome FLAC failover", isOn: Binding(
                    get: { config.monochromeEnabled },
                    set: { config.setMonochrome(enabled: $0) }
                ))
                Button("Configure custom mirrors") { showMirrors = true }
            } footer: {
                Text("Built-in mirrors: conductor.monochrome.st and tracks.monochrome.st. Dead mirrors automatically cool down so fallback to JioSaavn stays fast.")
            }

            Section("Active mirrors") {
                ForEach(MonochromeInstancePool.combinedInstances(customRaw: config.monochromeCustomMirrors), id: \.self) { host in
                    let st = AddonHealthTracker.stateOf("mono:\(host)")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(host).font(.footnote.monospaced())
                        Text(st.avgLatencyMs > 0 ? "Avg latency: \(st.avgLatencyMs) ms" : (st.lastError.isEmpty ? "Ready" : "Cooldown: \(st.lastError)"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("Test resolver") {
                Button("Test with 'Blinding Lights'") {
                    Task {
                        testing = true
                        defer { testing = false }
                        if let hit = await MonochromeInstancePool.resolve(
                            title: "Blinding Lights",
                            artists: ["The Weeknd"],
                            durationSeconds: 200,
                            customRaw: config.monochromeCustomMirrors
                        ) {
                            probeText = "Resolved: \(hit.qualityLabel) (\(hit.codec))"
                        } else {
                            probeText = "No mirror returned a direct FLAC URL right now."
                        }
                    }
                }
                .disabled(testing)
                if testing { ProgressView() }
                if !probeText.isEmpty { Text(probeText).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("Monochrome")
        .sheet(isPresented: $showMirrors) { MonochromeServersDialog() }
    }
}

struct MonochromeServersDialog: View {
    @ObservedObject private var config = StreamingConfigStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 160)
                        .font(.footnote.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Custom HiFi / Relay mirror URLs")
                } footer: {
                    Text("One https:// mirror URL per line (comma or semicolon also accepted). Built-in mirrors remain as fallback.")
                }
            }
            .navigationTitle("Monochrome mirrors")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        config.setMonochrome(enabled: config.monochromeEnabled, mirrors: text)
                        dismiss()
                    }
                }
            }
            .onAppear { text = config.monochromeCustomMirrors }
        }
    }
}

struct ArchiveTunePoolView: View {
    @EnvironmentObject private var store: LocalStore
    @State private var showDialog = false
    @State private var checking = false
    @State private var statusMessage = ""
    @State private var categories: [PoolCategoryStatus] = []

    var body: some View {
        Form {
            Section("Configuration") {
                LabeledContent("Pool URL", value: store.preferences.losslessPoolBaseURL)
                LabeledContent("API Key", value: KeychainSecret.read(account: ArchivePoolClient.apiKeyAccount).isEmpty ? "Not set" : "Saved in Keychain")
                Button("Edit pool URL & API key") { showDialog = true }
            }
            Section("Health & sources") {
                Button("Check /api/sources") {
                    Task {
                        checking = true
                        statusMessage = ""
                        defer { checking = false }
                        switch await ArchivePoolClient.fetchStatus(baseURL: store.preferences.losslessPoolBaseURL) {
                        case .success(let items):
                            categories = items
                            statusMessage = items.isEmpty ? "Connected (no categories returned)." : "Loaded \(items.count) source categories."
                        case .failure(let err):
                            categories = []
                            statusMessage = err.localizedDescription
                        }
                    }
                }
                .disabled(checking)
                if checking { ProgressView() }
                if !statusMessage.isEmpty { Text(statusMessage).font(.footnote).foregroundStyle(.secondary) }
                ForEach(categories) { cat in
                    LabeledContent(cat.label, value: "\(cat.alive)/\(cat.total) alive · \(cat.premium) premium")
                }
            }
        }
        .navigationTitle("ArchiveTune Pool")
        .sheet(isPresented: $showDialog) { PoolUrlDialog() }
    }
}

struct PoolUrlDialog: View {
    @EnvironmentObject private var store: LocalStore
    @Environment(\.dismiss) private var dismiss
    @State private var baseURL = ""
    @State private var apiKey = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Pool endpoint") {
                    TextField("https://archivepool.vercel.app", text: $baseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    SecureField("API read key (atp_…)", text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section {
                    Button("Clear saved API key", role: .destructive) {
                        KeychainSecret.clear(account: ArchivePoolClient.apiKeyAccount)
                        apiKey = ""
                    }
                } footer: {
                    Text("Keys are stored exclusively in the iOS Keychain and excluded from backups.")
                }
            }
            .navigationTitle("Pool configuration")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let cleaned = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
                        if cleaned.lowercased().hasPrefix("https://") {
                            store.updatePreferences { $0.losslessPoolBaseURL = cleaned }
                        }
                        if !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            KeychainSecret.save(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), account: ArchivePoolClient.apiKeyAccount)
                        }
                        dismiss()
                    }
                }
            }
            .onAppear {
                baseURL = store.preferences.losslessPoolBaseURL
                apiKey = KeychainSecret.read(account: ArchivePoolClient.apiKeyAccount)
            }
        }
    }
}

struct JioSaavnModuleView: View {
    @EnvironmentObject private var store: LocalStore
    @ObservedObject private var config = StreamingConfigStore.shared
    @AppStorage("explicitFilter") private var hideExplicit = false
    @State private var status = ""
    @State private var testing = false

    var body: some View {
        Form {
            Section {
                Toggle("Enable JioSaavn AAC", isOn: Binding(
                    get: { config.isEnabled(.jiosaavn) },
                    set: { config.setEnabled(.jiosaavn, enabled: $0) }
                ))
                Picker("Audio quality", selection: store.setting(\.streamingQuality)) {
                    ForEach(StreamingQuality.allCases) { Text($0.displayName).tag($0) }
                }
                Toggle("Hide explicit tracks in Search", isOn: $hideExplicit)
            }
            Section("Diagnostics") {
                Button("Test search connectivity") {
                    Task {
                        testing = true
                        defer { testing = false }
                        let hits = (try? await SaavnService.searchSongs(query: "Kesariya", limit: 3)) ?? []
                        status = hits.isEmpty ? "No results returned." : "Connected (\(hits.count) streams ready)."
                    }
                }
                .disabled(testing)
                if !status.isEmpty { Text(status).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("JioSaavn")
    }
}

struct InnerTubeXModuleView: View {
    @ObservedObject private var config = StreamingConfigStore.shared
    @State private var region = "IN"
    @State private var language = "en"
    @State private var testStatus = ""
    @State private var testing = false

    private let regions = ["IN", "US", "GB", "CA", "AU", "DE", "FR", "JP", "KR", "BR"]
    private let languages = ["en", "hi", "es", "fr", "de", "pt", "it", "ko", "ru", "zh-CN"]

    var body: some View {
        Form {
            Section("Client configuration") {
                Picker("Region (gl)", selection: $region) {
                    ForEach(regions, id: \.self) { Text($0).tag($0) }
                }
                Picker("Language (hl)", selection: $language) {
                    ForEach(languages, id: \.self) { Text($0).tag($0) }
                }
                Button("Save & clear InnerTube cache") {
                    config.setYouTubeLocale(region: region, language: language)
                    InnerTubeEngine.clearCache()
                    testStatus = "Saved \(region) / \(language)."
                }
            }
            Section("Connectivity") {
                Button("Test YouTube Music Charts browse") {
                    Task {
                        testing = true
                        defer { testing = false }
                        let shelves = await InnerTubeEngine.browseShelves(browseId: "FEmusic_charts", region: region, language: language)
                        let trackCount = shelves.reduce(0) { $0 + $1.tracks.count }
                        testStatus = shelves.isEmpty ? "Could not fetch shelves." : "Fetched \(shelves.count) shelves (\(trackCount) items)."
                    }
                }
                .disabled(testing)
                if testing { ProgressView() }
                if !testStatus.isEmpty { Text(testStatus).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("InnerTube (YT Music)")
        .onAppear {
            region = config.ytRegion
            language = config.ytLanguage
        }
    }
}

struct AppleTokensDialog: View {
    @Environment(\.dismiss) private var dismiss
    @State private var devToken = ""
    @State private var userToken = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("Developer Token (JWT)", text: $devToken)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Media User Token", text: $userToken)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } footer: {
                    Text("Stored only in the iOS Keychain and never exported in backups. Note: FairPlay DRM streams cannot be decoded by AVPlayer without Apple Music entitlement.")
                }
                Section {
                    Button("Clear Apple tokens", role: .destructive) {
                        KeychainSecret.clear(account: AppleMusicTokens.developerTokenAccount)
                        KeychainSecret.clear(account: AppleMusicTokens.mediaUserTokenAccount)
                        devToken = ""
                        userToken = ""
                    }
                }
            }
            .navigationTitle("Apple Music tokens")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        KeychainSecret.save(devToken.trimmingCharacters(in: .whitespacesAndNewlines), account: AppleMusicTokens.developerTokenAccount)
                        KeychainSecret.save(userToken.trimmingCharacters(in: .whitespacesAndNewlines), account: AppleMusicTokens.mediaUserTokenAccount)
                        dismiss()
                    }
                }
            }
            .onAppear {
                devToken = KeychainSecret.read(account: AppleMusicTokens.developerTokenAccount)
                userToken = KeychainSecret.read(account: AppleMusicTokens.mediaUserTokenAccount)
            }
        }
    }
}

// MARK: - Palette Regeneration, Sync Overlay & Carousel Canvas

struct PaletteRegenerateSheet: View {
    @EnvironmentObject private var store: LocalStore
    @Environment(\.dismiss) private var dismiss
    @State private var running = false
    @State private var done = 0
    @State private var total = 0
    @State private var status = "Clear cached colors and recompute dynamic tints from track artwork."

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "paintpalette.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(.tint)
                Text("Regenerate artwork palettes")
                    .font(.title3.bold())
                Text(status)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if running || total > 0 {
                    ProgressView(value: total > 0 ? Double(done) / Double(total) : 0)
                        .padding(.horizontal)
                    Text("\(done) / \(total)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Button(running ? "Regenerating…" : "Start regeneration") {
                    Task { await runRegeneration() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(running)
                Spacer()
            }
            .padding(24)
            .navigationTitle("Artwork palettes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    private func runRegeneration() async {
        running = true
        defer { running = false }
        ArtworkPaletteExtractor.clearCache()
        let tracks = store.libraryTracks.filter { $0.resolvedArtworkURL() != nil }
        total = tracks.count
        done = 0
        guard !tracks.isEmpty else {
            status = "Cache cleared. No tracks with artwork in your library."
            return
        }
        for track in tracks {
            if let artURL = track.resolvedArtworkURL() {
                if artURL.isFileURL, let img = UIImage(contentsOfFile: artURL.path) {
                    _ = ArtworkPaletteExtractor.dominantColor(for: img, cacheKey: artURL.absoluteString)
                } else if let (data, _) = try? await URLSession.shared.data(from: artURL),
                          let img = UIImage(data: data) {
                    _ = ArtworkPaletteExtractor.dominantColor(for: img, cacheKey: artURL.absoluteString)
                }
            }
            done += 1
        }
        status = "Rebuilt \(ArtworkPaletteExtractor.cachedCount) artwork color palettes."
    }
}

struct LibrarySyncOverlayView: View {
    @ObservedObject var state: LibrarySyncState = .shared

    var body: some View {
        if state.isSyncing {
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(state.label.isEmpty ? "Syncing library…" : state.label)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    if state.total > 0 {
                        Text("\(state.completed)/\(state.total)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                if state.total > 0 {
                    ProgressView(value: state.fraction)
                }
            }
            .padding(14)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.horizontal, 12)
        }
    }
}

struct CarouselCanvasOverlayView: View {
    let artworkURL: URL?
    @State private var phase: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ArtworkView(url: artworkURL, cornerRadius: 0)
                    .frame(width: geo.size.width * 1.35, height: geo.size.height * 1.35)
                    .blur(radius: 56)
                    .scaleEffect(1.06 + sin(phase) * 0.04)
                    .offset(x: cos(phase * 0.7) * 14, y: sin(phase * 0.5) * 14)
                    .opacity(0.45)
                LinearGradient(
                    colors: [Color.black.opacity(0.1), Color.black.opacity(0.55)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) {
                phase = .pi * 2
            }
        }
    }
}
