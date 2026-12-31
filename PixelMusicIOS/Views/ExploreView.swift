import SwiftUI

struct ExploreView: View {
    let onScrollDelta: (CGFloat) -> Void

    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.pixelScheme) private var scheme

    private let moods = ["Trending", "Lo-Fi", "Workout", "Chill", "Romantic", "Punjabi", "Hip-Hop", "Indie"]
    @State private var selectedMood = "Trending"
    @State private var moodTracks: [Track] = []
    @State private var spotlightTracks: [Track] = []
    @State private var ytShelves: [ExploreShelf] = []
    @AppStorage("enableMixer") private var mixerEnabled = false
    @State private var showMixer = false
    @State private var showProviders = false
    @State private var podcasts = false
    @State private var openFeed = false
    @State private var isLoading = false
    @State private var lastScrollY: CGFloat = 0

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                Text("Explore")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundColor(scheme.onSurface)

                HStack {
                    Button { podcasts = true } label: { Label("Podcasts", systemImage: "mic.fill") }
                        .sheet(isPresented: $podcasts) { PodcastHomePage() }
                    Button { showProviders = true } label: { Label("Sources", systemImage: "antenna.radiowaves.left.and.right") }
                        .sheet(isPresented: $showProviders) { StreamingProviderSheet() }
                    if mixerEnabled {
                        Button { showMixer = true } label: { Label("DJ Space", systemImage: "dial.medium") }
                            .sheet(isPresented: $showMixer) { DeckMixer() }
                    }
                }.buttonStyle(.bordered)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(moods, id: \.self) { mood in
                            let selected = mood == selectedMood
                            Button {
                                guard selectedMood != mood else { return }
                                Haptics.tick()
                                selectedMood = mood
                                Task { await loadMood(mood) }
                            } label: {
                                Text(mood)
                                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                                    .foregroundColor(selected ? scheme.onPrimary : scheme.onSurface)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 9)
                                    .background(selected ? scheme.primary : scheme.surfaceContainer)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(RoundedPillPressStyle())
                        }
                    }
                }

                if !spotlightTracks.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeaderView(title: "Featured carousel")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(spotlightTracks.prefix(8)) { track in
                                    Button {
                                        Haptics.tick()
                                        player.play(track: track, in: spotlightTracks)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 8) {
                                            ArtworkView(url: track.resolvedArtworkURL(), cornerRadius: 22)
                                                .frame(width: 156, height: 156)
                                            Text(track.title)
                                                .font(.system(size: 14.5, weight: .bold, design: .rounded))
                                                .foregroundColor(scheme.onSurface)
                                                .lineLimit(1)
                                            Text(track.displayArtist)
                                                .font(.system(size: 12, design: .rounded))
                                                .foregroundColor(scheme.onSurfaceVariant)
                                                .lineLimit(1)
                                        }
                                        .frame(width: 156, alignment: .leading)
                                    }
                                    .buttonStyle(RoundedPillPressStyle())
                                }
                            }
                        }
                    }
                    .padding(12)
                    .background(
                        CarouselCanvasOverlayView(artworkURL: spotlightTracks.first?.resolvedArtworkURL())
                            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    )
                }

                ForEach(ytShelves.prefix(3)) { shelf in
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeaderView(title: shelf.title, subtitle: shelf.sourceLabel)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(shelf.tracks.prefix(12)) { track in
                                    Button {
                                        Haptics.tick()
                                        player.play(track: track, in: shelf.tracks)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 6) {
                                            ArtworkView(url: track.resolvedArtworkURL(), cornerRadius: 16)
                                                .frame(width: 126, height: 126)
                                            Text(track.title)
                                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                                .foregroundColor(scheme.onSurface)
                                                .lineLimit(1)
                                            Text(track.displayArtist)
                                                .font(.system(size: 11, design: .rounded))
                                                .foregroundColor(scheme.onSurfaceVariant)
                                                .lineLimit(1)
                                        }
                                        .frame(width: 126, alignment: .leading)
                                    }
                                    .buttonStyle(RoundedPillPressStyle())
                                }
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    SectionHeaderView(title: selectedMood, subtitle: "Curated online mix", actionTitle: "View all", action: { openFeed = true })
                        .sheet(isPresented: $openFeed) {
                            NavigationStack {
                                CollectionPage(title: selectedMood, tracks: moodTracks)
                                    .toolbar { Button("Done") { openFeed = false } }
                            }
                        }
                    if isLoading && moodTracks.isEmpty {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 28)
                    } else if moodTracks.isEmpty {
                        VStack(spacing: 14) {
                            Label("No tracks available", systemImage: "wifi.exclamationmark").font(.headline)
                            Button("Try again") { Task { await loadMood(selectedMood) } }.buttonStyle(.bordered)
                            let offline = store.libraryTracks.filter(\.isDownloadedOrLocal)
                            if !offline.isEmpty {
                                Text("Available offline").font(.headline)
                                SongRows(tracks: offline)
                            }
                        }.frame(maxWidth: .infinity)
                    } else {
                        VStack(spacing: 6) {
                            ForEach(moodTracks) { track in
                                TrackRowView(
                                    track: track,
                                    isCurrent: player.currentTrack?.id == track.id,
                                    isPlaying: player.isPlaying
                                ) {
                                    player.play(track: track, in: moodTracks)
                                }
                            }
                        }
                    }
                }

                Spacer(minLength: 160)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .background(
                GeometryReader { geo in
                    Color.clear.preference(key: ScrollOffsetPreferenceKey.self, value: geo.frame(in: .named("exploreScroll")).minY)
                }
            )
        }
        .coordinateSpace(name: "exploreScroll")
        .onPreferenceChange(ScrollOffsetPreferenceKey.self) { minY in
            let delta = lastScrollY - minY
            lastScrollY = minY
            onScrollDelta(delta)
        }
        .task {
            if moodTracks.isEmpty {
                await loadMood(selectedMood)
            }
            if spotlightTracks.isEmpty {
                spotlightTracks = (try? await SaavnService.searchSongs(query: "new releases hits", limit: 12)) ?? []
            }
            if ytShelves.isEmpty {
                let region = StreamingConfigStore.shared.ytRegion
                let lang = StreamingConfigStore.shared.ytLanguage
                ytShelves = await InnerTubeEngine.browseShelves(browseId: "FEmusic_charts", region: region, language: lang)
            }
        }
    }

    private func loadMood(_ mood: String) async {
        isLoading = true
        moodTracks = []
        defer { if mood == selectedMood { isLoading = false } }
        let query = mood == "Trending" ? "top hits songs" : "\(mood) songs"
        if let tracks = try? await SaavnService.searchSongs(query: query, limit: 20), mood == selectedMood, !Task.isCancelled {
            moodTracks = tracks
        }
    }
}
