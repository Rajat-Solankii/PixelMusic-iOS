import SwiftUI

struct RootView: View {
    @Binding var pendingDeepLink: DeepLinkDestination?

    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.colorScheme) private var systemColorScheme

    @AppStorage("setupFinished") private var setupFinished = false
    @State private var setup = false
    @State private var selectedTab: AppTab = .home
    @State private var isCollapsedByScroll = false
    @State private var scrollAccumulator: CGFloat = 0
    @State private var showWhatsNew = false
    @State private var showSettings = false
    @State private var showStats = false
    @State private var showWrapped = false

    private var effectiveColorScheme: ColorScheme {
        switch store.preferences.themeMode {
        case .system: return systemColorScheme
        case .light: return .light
        case .dark: return .dark
        }
    }

    private var scheme: PixelColorScheme {
        PixelColorScheme.resolve(palette: store.preferences.palette, colorScheme: effectiveColorScheme)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            scheme.background.ignoresSafeArea()

            Group {
                switch selectedTab {
                case .home:
                    HomeView(
                        showWhatsNew: $showWhatsNew,
                        showSettings: $showSettings,
                        showStats: $showStats,
                        showWrapped: $showWrapped,
                        onScrollDelta: handleScrollDelta
                    )
                case .explore:
                    ExploreView(onScrollDelta: handleScrollDelta)
                case .search:
                    SearchView()
                case .library:
                    LibraryView(
                        showSettings: $showSettings,
                        showStats: $showStats,
                        onScrollDelta: handleScrollDelta
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            BottomChromeView(
                selectedTab: $selectedTab,
                isCollapsedByScroll: isCollapsedByScroll,
                onExpandPillTap: { isCollapsedByScroll = false }
            )
        }
        .environment(\.pixelScheme, scheme)
        .preferredColorScheme(
            store.preferences.themeMode == .system ? nil : effectiveColorScheme
        )
        .fullScreenCover(isPresented: $player.isPlayerExpanded) {
            PlayerSheetView()
                .environment(\.pixelScheme, scheme)
        }
        .sheet(isPresented: $setup) {
            NavigationStack { SetupFlow() }.interactiveDismissDisabled()
        }
        .onAppear {
            if !setupFinished && store.libraryTracks.isEmpty && pendingDeepLink == nil { setup = true }
            else { setupFinished = true }
        }
        .sheet(isPresented: $showWhatsNew) {
            WhatsNewSheetView()
                .environment(\.pixelScheme, scheme)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(showWrapped: $showWrapped)
                .environment(\.pixelScheme, scheme)
        }
        .sheet(isPresented: $showStats) {
            StatsSheetView(showWrapped: $showWrapped)
                .environment(\.pixelScheme, scheme)
        }
        .fullScreenCover(isPresented: $showWrapped) {
            WrappedHubView()
                .environment(\.pixelScheme, scheme)
        }
        .alert("Playback", isPresented: Binding(
            get: { player.errorMessage != nil },
            set: { if !$0 { player.errorMessage = nil } }
        )) {
            Button("OK") { player.errorMessage = nil }
        } message: {
            Text(player.errorMessage ?? "")
        }
        .onChange(of: setupFinished) { if $0 { setup = false } }
        .onChange(of: selectedTab) { _ in
            isCollapsedByScroll = false
            scrollAccumulator = 0
        }
        .onChange(of: pendingDeepLink) { link in
            guard let link else { return }
            setup = false
            pendingDeepLink = nil
            handleDeepLink(link)
        }
        .task {
            let items = await AnnouncementsService.fetchAnnouncements()
            if !items.isEmpty { store.setAnnouncements(items) }
        }
    }

    private func handleScrollDelta(_ delta: CGFloat) {
        guard store.preferences.navBarStyle == .expressivePill,
              store.preferences.navBarCollapseOnScroll,
              !store.preferences.navBarAlwaysCollapsed,
              player.currentTrack != nil else { return }
        // Ignore tiny jitter; mirror Android's hysteresis threshold.
        guard abs(delta) < 120 else { return }
        scrollAccumulator += delta
        if scrollAccumulator > 48 {
            if !isCollapsedByScroll { isCollapsedByScroll = true }
            scrollAccumulator = 0
        } else if scrollAccumulator < -48 {
            if isCollapsedByScroll { isCollapsedByScroll = false }
            scrollAccumulator = 0
        }
    }

    private func handleDeepLink(_ link: DeepLinkDestination) {
        switch link {
        case .tab(let tab):
            player.isPlayerExpanded = false
            showStats = false
            showSettings = false
            showWhatsNew = false
            showWrapped = false
            selectedTab = tab
        case .wrapped:
            player.isPlayerExpanded = false
            showWrapped = true
        case .listen(let id):
            Task {
                if let results = try? await SaavnService.searchSongs(query: id, limit: 3),
                   let first = results.first {
                    player.play(track: first, in: results)
                    player.isPlayerExpanded = true
                }
            }
        }
    }
}
