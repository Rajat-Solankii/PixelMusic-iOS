import SwiftUI
import AVFoundation

extension LocalStore {
    func setting<T>(_ path: WritableKeyPath<UserPreferences, T>) -> Binding<T> {
        Binding(get: { self.preferences[keyPath: path] }, set: { value in
            self.updatePreferences { $0[keyPath: path] = value }
        })
    }
}

enum PreferencePage: String, Identifiable, CaseIterable {
    case account = "Accounts", library = "Library", appearance = "Appearance", now = "Now playing"
    case playback = "Playback", behavior = "Behavior", backup = "Backup and restore"
    case storage = "Smart storage", device = "Device capabilities", about = "About PixelMusic"
    case artist = "Artist settings", experimental = "Experimental", home = "Customize Home"
    case palette = "Palette", bar = "Navigation bar", radius = "Corner radius", blur = "Blur settings"
    case layout = "Player layout", sound = "Equalizer", transition = "Edit transition", downloads = "Downloads"
    case matching = "Playlist suggestions"
    case lossless = "Lossless sources"
    case widgets = "Widget Studio"
    case licenses = "Licenses", setup = "Setup", content = "Content", developer = "Diagnostics"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .account: return "person.crop.circle"
        case .library: return "music.note.list"
        case .appearance, .palette: return "paintpalette"
        case .now, .layout: return "play.square"
        case .playback, .sound, .transition: return "waveform"
        case .storage, .downloads: return "internaldrive"
        case .device: return "iphone"
        case .backup: return "arrow.clockwise.icloud"
        case .artist: return "music.mic"
        case .home: return "house"
        case .experimental, .developer: return "wrench.and.screwdriver"
        case .about, .licenses: return "info.circle"
        default: return "slider.horizontal.3"
        }
    }
}

struct SettingsView: View {
    @Binding var showWrapped: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    private let groups: [(String, [PreferencePage])] = [
        ("Music", [.account, .library, .content, .matching, .storage, .backup]),
        ("Personalize", [.appearance, .home, .now, .behavior, .widgets]),
        ("Audio", [.playback, .sound, .lossless, .device]),
        ("App", [.experimental, .developer, .setup, .about])
    ]
    var body: some View {
        NavigationStack {
            List {
                if search.isEmpty {
                    ForEach(groups.indices, id: \.self) { i in
                        Section(groups[i].0) { links(groups[i].1) }
                    }
                    Button("Open PixelWrapped") {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { showWrapped = true }
                    }
                } else {
                    links(PreferencePage.allCases.filter { $0.rawValue.localizedCaseInsensitiveContains(search) })
                }
            }.navigationTitle("Settings").searchable(text: $search, prompt: "Find a setting")
            .toolbar { Button("Done") { dismiss() } }
        }
    }
    private func links(_ pages: [PreferencePage]) -> some View {
        ForEach(pages) { page in
            NavigationLink { PreferenceDetail(page: page) } label: { Label(page.rawValue, systemImage: page.icon) }
        }
    }
}

struct PreferenceDetail: View {
    let page: PreferencePage
    @EnvironmentObject private var store: LocalStore
    @Environment(\.pixelScheme) private var scheme
    @AppStorage("semanticSearch") private var semantic = true
    @AppStorage("compactRows") private var compact = false
    @AppStorage("playerBlur") private var blur = 56.0
    @AppStorage("lookupLocalLyrics") private var lookupLocal = false
    @AppStorage("explicitFilter") private var hideExplicit = false
    @AppStorage("enableMixer") private var mixer = false
    @AppStorage("autoExpand") private var autoExpand = false
    @State private var showEgg = false
    @State private var showDonate = false
    @State private var showUpdate = false
    @State private var showCrashLogs = false
    @State private var showBirthday = false
    @State private var showPaletteRegen = false
    @State private var showProviders = false

    var body: some View {
        Group {
            switch page {
            case .lossless: LosslessPage()
            case .widgets: WidgetStudioPage()
            case .home: HomeEditor()
            case .backup: LibraryTools()
            case .sound: SoundEditor()
            case .account: AccountPage()
            case .artist: ArtistRulesPage()
            case .storage: StoragePage()
            case .downloads: CollectionPage(title: "Downloads", tracks: store.libraryTracks.filter { $0.source == .online && $0.isDownloadedOrLocal })
            case .setup: SetupFlow()
            case .palette, .bar, .radius, .layout, .blur: Form { appearance }
            case .device, .developer, .about, .licenses: Form { info }
            default: Form { options }
            }
        }.navigationTitle(page.rawValue).navigationBarTitleDisplayMode(.inline)
    }

    private func link(_ item: PreferencePage) -> some View {
        NavigationLink { PreferenceDetail(page: item) } label: { Label(item.rawValue, systemImage: item.icon) }
    }

    @ViewBuilder private var options: some View {
        switch page {
        case .appearance:
            Picker("Theme", selection: store.setting(\.themeMode)) {
                ForEach(AppThemeMode.allCases) { Text($0.label).tag($0) }
            }
            Picker("Language", selection: store.setting(\.language)) {
                ForEach(AppLanguage.allCases) { Text($0.label).tag($0) }
            }
            link(.palette); link(.bar); link(.blur); link(.home)
            Button("Regenerate artwork palettes") { showPaletteRegen = true }
                .sheet(isPresented: $showPaletteRegen) { PaletteRegenerateSheet() }
        case .library:
            NavigationLink("Reorder library tabs") { LibraryOrderPage() }
            Toggle("Compact song rows", isOn: $compact)
            NavigationLink("Import or export playlists") { PlaylistTransfer() }
            link(.artist); link(.downloads); link(.backup)
        case .now:
            link(.layout); link(.blur)
            Toggle("Open player when selecting a song", isOn: $autoExpand)
        case .behavior:
            Toggle("Compact navigation", isOn: store.setting(\.navBarCompactMode))
            Toggle("Collapse on scroll", isOn: store.setting(\.navBarCollapseOnScroll))
            Toggle("Always collapsed", isOn: store.setting(\.navBarAlwaysCollapsed))
            Toggle("Auto-queue similar tracks", isOn: store.setting(\.autoQueueEnabled))
        case .matching:
            Toggle("Related English words", isOn: $semantic)
            Text("Library → Playlists → + → Build from description matches local metadata. It can also use related words from the on-device English embedding when available.")
        case .content:
            Toggle("Look up lyrics for imported songs online", isOn: $lookupLocal)
            Toggle("Hide explicit results in Search", isOn: $hideExplicit)
            Button("Clear recent searches", role: .destructive) { store.clearRecentSearches() }
            link(.artist)
        case .playback:
            Picker("Streaming quality", selection: store.setting(\.streamingQuality)) {
                ForEach(StreamingQuality.allCases) { Text($0.displayName).tag($0) }
            }
            Toggle("Auto-queue similar tracks", isOn: store.setting(\.autoQueueEnabled))
            Button("Streaming providers & priority") { showProviders = true }
                .sheet(isPresented: $showProviders) { StreamingProviderSheet() }
            link(.transition); link(.sound); link(.lossless)
        case .transition:
            Text("Crossfade on track changes · \(Int(store.preferences.crossfadeSeconds)) seconds")
            Slider(value: store.setting(\.crossfadeSeconds), in: 0...10, step: 1)
            Text("Applies when switching between playing tracks outside the local equalizer.").font(.footnote)
        case .experimental:
            Toggle("Show DJ Space in Explore", isOn: $mixer)
            Text("Mix two files from your offline library.").font(.footnote)
        default: EmptyView()
        }
    }

    @ViewBuilder private var appearance: some View {
        switch page {
        case .palette:
            ForEach(AppPalette.allCases) { item in
                let colors = PixelColorScheme.resolve(palette: item, colorScheme: scheme.isDark ? .dark : .light)
                Button { store.updatePreferences { $0.palette = item } } label: {
                    HStack {
                        ForEach([colors.primary, colors.primaryContainer, colors.tertiary], id: \.self) { color in
                            Circle().fill(color).frame(width: 26, height: 26)
                        }
                        Text(item.label)
                        Spacer()
                        if store.preferences.palette == item { Image(systemName: "checkmark.circle.fill") }
                    }.padding(.vertical, 10)
                }
            }
        case .bar:
            ForEach(NavBarStyle.allCases) { item in
                Button { store.updatePreferences { $0.navBarStyle = item } } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        Label(item.label, systemImage: store.preferences.navBarStyle == item ? "checkmark.circle.fill" : "circle")
                        barSample(item)
                        Text(item.subtitle).font(.footnote).foregroundStyle(.secondary)
                    }.padding(.vertical, 8)
                }
            }
            link(.radius); link(.behavior)
        case .radius:
            barSample(.floatingBar)
            Text("Floating corners · \(Int(store.preferences.navBarCornerRadius)) pt")
            Slider(value: store.setting(\.navBarCornerRadius), in: 0...32, step: 1)
            Button("Reset") { store.updatePreferences { $0.navBarCornerRadius = 28 } }
        case .layout:
            ForEach(PlayerLayoutStyle.allCases) { layout in
                Button { store.updatePreferences { $0.playerLayout = layout } } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        Label(layout.label, systemImage: store.preferences.playerLayout == layout ? "checkmark.circle.fill" : "circle")
                        HStack(spacing: 20) {
                            ArtworkView(url: store.recentlyPlayedTracks.first?.resolvedArtworkURL(), cornerRadius: layout == .classic ? 6 : 20)
                                .frame(width: 74, height: 74)
                            Image(systemName: "backward.fill")
                            Image(systemName: layout == .kinetic ? "play.fill" : "play.circle.fill").font(.largeTitle)
                            Image(systemName: "forward.fill")
                        }
                        Text(layout.subtitle).font(.footnote).foregroundStyle(.secondary)
                    }.padding(.vertical, 8)
                }
            }
        case .blur:
            Toggle("Frosted navigation", isOn: store.setting(\.frostedGlassEnabled))
            ArtworkView(url: store.recentlyPlayedTracks.first?.resolvedArtworkURL()).frame(height: 130)
                .blur(radius: blur / 3).clipped()
            Text("Player background blur · \(Int(blur)) pt")
            Slider(value: $blur, in: 0...80)
        default: EmptyView()
        }
    }

    private func barSample(_ style: NavBarStyle) -> some View {
        HStack {
            HStack {
                ForEach(AppTab.allCases.filter { style != .expressivePill || $0 != .search }) { tab in
                    Image(systemName: tab.systemImage).frame(maxWidth: .infinity)
                }
            }.padding().background(scheme.primaryContainer, in: RoundedRectangle(cornerRadius: style == .fullWidth ? 0 : store.preferences.navBarCornerRadius))
            if style == .expressivePill { Image(systemName: "magnifyingglass").padding().background(scheme.primaryContainer, in: Circle()) }
        }.foregroundColor(scheme.onPrimaryContainer)
    }

    @ViewBuilder private var info: some View {
        switch page {
        case .device:
            let session = AVAudioSession.sharedInstance()
            LabeledContent("Device", value: UIDevice.current.model)
            LabeledContent("iOS", value: UIDevice.current.systemVersion)
            LabeledContent("Audio output", value: session.currentRoute.outputs.map(\.portName).joined(separator: ", "))
            LabeledContent("Sample rate", value: "\(Int(session.sampleRate)) Hz")
            LabeledContent("Output channels", value: "\(session.outputNumberOfChannels)")
            AirPlayButton().frame(height: 46)
        case .developer:
            LabeledContent("Bundle", value: Bundle.main.bundleIdentifier ?? "")
            LabeledContent("Library entries", value: "\(store.libraryTracks.count)")
            LabeledContent("Listening events", value: "\(store.listeningEvents.count)")
            LabeledContent("Saved queues", value: "\(store.queueHistory.count)")
            Button("Crash & diagnostic logs (\(CrashLogStore.shared.entries.count))") { showCrashLogs = true }
                .sheet(isPresented: $showCrashLogs) { CrashReportSheet() }
            Button("Check for updates") { showUpdate = true }
                .sheet(isPresented: $showUpdate) { AppUpdateSheet() }
        case .licenses:
            Text("This iOS build uses Apple system frameworks and no third-party Swift packages.")
            Link("Android project license", destination: URL(string: "https://github.com/ianshulyadav/PixelMusic/blob/main/LICENSE")!)
            Link("Android third-party notices", destination: URL(string: "https://github.com/ianshulyadav/PixelMusic/blob/main/THIRD_PARTY_NOTICES.md")!)
        case .about:
            Button { withAnimation(.spring()) { showEgg.toggle() } } label: {
                VStack(spacing: 14) {
                    Image(systemName: showEgg ? "sparkles" : "waveform").font(.system(size: 58)).rotationEffect(.degrees(showEgg ? 360 : 0))
                    Text(showEgg ? "Made for music lovers" : "PixelMusic").font(.title.bold())
                }.frame(maxWidth: .infinity).padding()
            }
            .fullScreenCover(isPresented: $showEgg) { PulseGame() }
            LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
            Button("Check for updates") { showUpdate = true }
                .sheet(isPresented: $showUpdate) { AppUpdateSheet() }
            Button("Support PixelMusic (UPI / Ko-fi)") { showDonate = true }
                .sheet(isPresented: $showDonate) { DonateOptionsView() }
            Button("Birthday Surprise") { showBirthday = true }
                .sheet(isPresented: $showBirthday) { BirthdaySurpriseView() }
            Link("PixelMusic website", destination: URL(string: "https://www.pixelmusic.me")!)
            NavigationLink("What changed in this build") {
                List {
                    Section("Library") { Text("Edit metadata and covers, combine playlists, and match songs from a description.") }
                    Section("Playback") { Text("Save EQ presets, adjust lyric timing and mix two local tracks in DJ Space.") }
                    Section("Personalization") { Text("Preview widget shortcuts, reorder Library tabs and customize the player.") }
                    Section("Testing") { Text("This unsigned testing build requires signing for the app and widget before device installation.") }
                }.navigationTitle("Release notes")
            }
            NavigationLink("Data and privacy") {
                List {
                    Text("Imported audio is copied into the app. Deleting a local track removes that copy.")
                    Text("Search and discovery contact online services. Track information can be sent to lyrics providers during playback, including for imported songs if you enable online lookup in Content.")
                    Text("ListenBrainz history sharing is optional. Provider websites open in Safari and do not link to your PixelMusic library.")
                    Text("Backups may contain file names, streaming addresses, playlists and listening history. Keep them private.")
                }.navigationTitle("Data and privacy")
            }
            link(.licenses); link(.device)
        default: EmptyView()
        }
    }
}
