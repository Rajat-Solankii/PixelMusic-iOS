import SwiftUI

struct HomeView: View {
    @Binding var showWhatsNew: Bool
    @Binding var showSettings: Bool
    @Binding var showStats: Bool
    @Binding var showWrapped: Bool
    let onScrollDelta: (CGFloat) -> Void

    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.pixelScheme) private var scheme

    @State private var trendingTracks: [Track] = []
    @State private var browse = false
    @State private var isLoadingFeed = false
    @State private var lastScrollY: CGFloat = 0

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<21: return "Good evening"
        default: return "Late night listening"
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 24) {
                header
                Button { browse = true } label: {
                    Label("Your music and mixes", systemImage: "rectangle.stack.fill")
                        .font(.headline).padding(.horizontal, 16).padding(.vertical, 10)
                        .background(scheme.primaryContainer, in: Capsule()).foregroundColor(scheme.onPrimaryContainer)
                }.sheet(isPresented: $browse) { HomeCollections(picks: trendingTracks) }
                ForEach(store.preferences.homeSectionOrder) { section in
                    if !store.preferences.hiddenHomeSections.contains(section) {
                        switch section {
                        case .wrapped: wrappedCard
                        case .recentlyPlayed:
                            if !store.recentlyPlayedTracks.isEmpty { recentlyPlayedSection }
                        case .quickPicks: quickPicksSection
                        case .smartMix:
                            if !store.libraryTracks.isEmpty {
                                smartMixCard
                                MixComposer()
                            }
                        case .dailyMix: DailyMixShelf()
                        case .yourMix: FavoriteMixShelf()
                        }
                    }
                }

                Spacer(minLength: 160)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .background(
                GeometryReader { geo in
                    Color.clear.preference(key: ScrollOffsetPreferenceKey.self, value: geo.frame(in: .named("homeScroll")).minY)
                }
            )
        }
        .coordinateSpace(name: "homeScroll")
        .onPreferenceChange(ScrollOffsetPreferenceKey.self) { minY in
            let delta = lastScrollY - minY
            lastScrollY = minY
            onScrollDelta(delta)
        }
        .refreshable {
            await loadTrending(force: true)
        }
        .task {
            if trendingTracks.isEmpty {
                await loadTrending(force: false)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("PixelMusic")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(scheme.primary)
                Text(greeting)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(scheme.onSurface)
            }
            Spacer()

            Button {
                Haptics.tick()
                showStats = true
            } label: {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(scheme.onSurface)
                    .frame(width: 40, height: 40)
                    .background(scheme.surfaceContainer)
                    .clipShape(Circle())
            }
            .buttonStyle(RoundedPillPressStyle())

            Button {
                Haptics.tick()
                showWhatsNew = true
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "newspaper.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(scheme.onSurface)
                        .frame(width: 40, height: 40)
                        .background(scheme.surfaceContainer)
                        .clipShape(Circle())
                    if store.hasUnreadAnnouncements {
                        Circle()
                            .fill(scheme.primary)
                            .frame(width: 9, height: 9)
                            .offset(x: -2, y: 2)
                    }
                }
            }
            .buttonStyle(RoundedPillPressStyle())

            Button {
                Haptics.tick()
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(scheme.onSurface)
                    .frame(width: 40, height: 40)
                    .background(scheme.surfaceContainer)
                    .clipShape(Circle())
            }
            .buttonStyle(RoundedPillPressStyle())
        }
    }

    private var wrappedCard: some View {
        let stats = WrappedEngine.compute(events: store.listeningEvents, kind: .month)
        return Button {
            Haptics.confirm()
            showWrapped = true
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(scheme.primary)
                    Image(systemName: "sparkles")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(scheme.onPrimary)
                }
                .frame(width: 58, height: 58)

                VStack(alignment: .leading, spacing: 3) {
                    Text("PixelWrapped")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(scheme.onPrimaryContainer)
                    Text(stats.totalPlays > 0 ? "\(stats.totalMinutes) min · \(stats.activeDays) active days this month" : "Relive your listening as a shareable story")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(scheme.onPrimaryContainer.opacity(0.8))
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(scheme.onPrimaryContainer)
            }
            .padding(16)
            .background(
                LinearGradient(
                    colors: [scheme.primaryContainer, scheme.secondaryContainer],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(RoundedPillPressStyle())
    }

    private var recentlyPlayedSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeaderView(title: "Recently played")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(store.recentlyPlayedTracks.prefix(12)) { track in
                        Button {
                            Haptics.tick()
                            player.play(track: track, in: store.recentlyPlayedTracks)
                        } label: {
                            HStack(spacing: 10) {
                                ArtworkView(url: track.resolvedArtworkURL(), cornerRadius: 12)
                                    .frame(width: 44, height: 44)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(track.title)
                                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                                        .foregroundColor(scheme.onSurface)
                                        .lineLimit(1)
                                    Text(track.displayArtist)
                                        .font(.system(size: 11.5, design: .rounded))
                                        .foregroundColor(scheme.onSurfaceVariant)
                                        .lineLimit(1)
                                }
                                .frame(width: 118, alignment: .leading)
                            }
                            .padding(8)
                            .background(scheme.surfaceContainerLow)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(RoundedPillPressStyle())
                    }
                }
            }
        }
    }

    private var quickPicksSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeaderView(
                title: "Quick picks",
                subtitle: "Stream instantly in up to 320 kbps AAC",
                actionTitle: "Refresh",
                action: { Task { await loadTrending(force: true) } }
            )

            if isLoadingFeed && trendingTracks.isEmpty {
                HStack {
                    Spacer()
                    ProgressView("Loading tracks…")
                        .padding(.vertical, 24)
                    Spacer()
                }
            } else if trendingTracks.isEmpty {
                Text("Pull down to load online picks, or import local music in Library.")
                    .font(.system(size: 14, design: .rounded))
                    .foregroundColor(scheme.onSurfaceVariant)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(scheme.surfaceContainerLow)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            } else {
                VStack(spacing: 6) {
                    ForEach(trendingTracks.prefix(12)) { track in
                        TrackRowView(
                            track: track,
                            isCurrent: player.currentTrack?.id == track.id,
                            isPlaying: player.isPlaying
                        ) {
                            player.play(track: track, in: trendingTracks)
                        }
                    }
                }
            }
        }
    }

    private var smartMixCard: some View {
        Button {
            Haptics.confirm()
            let pool = store.libraryTracks.shuffled()
            if let first = pool.first {
                player.play(track: first, in: pool)
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Shuffle your library")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(scheme.onPrimary)
                    Text("\(store.libraryTracks.count) tracks ready to play")
                        .font(.system(size: 12.5, design: .rounded))
                        .foregroundColor(scheme.onPrimary.opacity(0.85))
                }
                Spacer()
                Image(systemName: "shuffle")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(scheme.onPrimary)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.18))
                    .clipShape(Circle())
            }
            .padding(16)
            .background(scheme.primary)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(RoundedPillPressStyle())
    }

    private func loadTrending(force: Bool) async {
        if isLoadingFeed && !force { return }
        isLoadingFeed = true
        defer { isLoadingFeed = false }
        let queries = ["top hits 2026", "trending songs", "arijit singh", "diljit dosanjh", "the weeknd"]
        let query = force ? (queries.randomElement() ?? "top hits") : "trending songs"
        if let tracks = try? await SaavnService.searchSongs(query: query, limit: 18) {
            trendingTracks = tracks
        }
    }
}

struct ScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
