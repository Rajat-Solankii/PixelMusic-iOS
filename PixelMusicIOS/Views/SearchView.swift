import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.pixelScheme) private var scheme

    enum SearchBackend: String, CaseIterable, Identifiable {
        case jiosaavn = "JioSaavn"
        case youtubeMusic = "YouTube Music"
        var id: String { rawValue }
    }

    @AppStorage("explicitFilter") private var hideExplicit = false
    @State private var query = ""
    @State private var backend: SearchBackend = .jiosaavn
    @State private var ytFilter: InnerTubeSearchFilter = .songs
    @State private var onlineResults: [Track] = []
    @State private var collectionResults: [InnerTubeBrowseCollection] = []
    @State private var selectedCollection: InnerTubeBrowseCollection?
    @State private var isSearching = false
    @State private var searchTask: Task<Void, Never>?

    private var localMatches: [Track] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        return store.libraryTracks.filter { !hideExplicit || !$0.explicit }.filter {
            $0.title.localizedCaseInsensitiveContains(q) ||
            $0.displayArtist.localizedCaseInsensitiveContains(q) ||
            $0.displayAlbum.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                Text("Search")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundColor(scheme.onSurface)

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(scheme.onSurfaceVariant)
                    TextField("Songs, artists, albums…", text: $query)
                        .font(.system(size: 15.5, design: .rounded))
                        .submitLabel(.search)
                        .onSubmit {
                            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !trimmed.isEmpty {
                                store.addRecentSearch(trimmed)
                                runSearch(trimmed, immediate: true)
                            }
                        }
                    if !query.isEmpty {
                        Button {
                            query = ""
                            onlineResults = []
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(scheme.onSurfaceVariant)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .background(scheme.surfaceContainer)
                .clipShape(Capsule())

                Picker("Source", selection: $backend) {
                    ForEach(SearchBackend.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                if backend == .youtubeMusic {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(InnerTubeSearchFilter.allCases) { filter in
                                let selected = ytFilter == filter
                                Button {
                                    ytFilter = filter
                                    runSearch(query, immediate: true)
                                } label: {
                                    Text(filter.label)
                                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                        .foregroundColor(selected ? scheme.onPrimary : scheme.onSurface)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .background(selected ? scheme.primary : scheme.surfaceContainer)
                                        .clipShape(Capsule())
                                }
                            }
                        }
                    }
                }

                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    if !store.preferences.recentSearches.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeaderView(
                                title: "Recent searches",
                                actionTitle: "Clear",
                                action: { store.clearRecentSearches() }
                            )
                            ForEach(store.preferences.recentSearches, id: \.self) { recent in
                                Button {
                                    query = recent
                                    runSearch(recent, immediate: true)
                                } label: {
                                    HStack {
                                        Image(systemName: "clock.arrow.circlepath")
                                            .foregroundColor(scheme.onSurfaceVariant)
                                        Text(recent)
                                            .font(.system(size: 15, design: .rounded))
                                            .foregroundColor(scheme.onSurface)
                                        Spacer()
                                        Image(systemName: "arrow.up.left")
                                            .font(.system(size: 12))
                                            .foregroundColor(scheme.onSurfaceVariant)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 12)
                                    .background(scheme.surfaceContainerLow)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                }
                                .buttonStyle(RoundedPillPressStyle())
                            }
                        }
                    } else {
                        Text("Search any song or artist online, or find imported local files.")
                            .font(.system(size: 14.5, design: .rounded))
                            .foregroundColor(scheme.onSurfaceVariant)
                            .padding(.top, 16)
                    }
                } else {
                    if !localMatches.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionHeaderView(title: "In your library")
                            ForEach(localMatches.prefix(8)) { track in
                                TrackRowView(
                                    track: track,
                                    isCurrent: player.currentTrack?.id == track.id,
                                    isPlaying: player.isPlaying
                                ) {
                                    store.addRecentSearch(query)
                                    player.play(track: track, in: localMatches)
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        SectionHeaderView(title: backend == .youtubeMusic && !collectionResults.isEmpty ? ytFilter.label : "Online results")
                        if isSearching && onlineResults.isEmpty && collectionResults.isEmpty {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 24)
                        } else if backend == .youtubeMusic && (ytFilter == .albums || ytFilter == .artists || ytFilter == .playlists) && !collectionResults.isEmpty {
                            ForEach(collectionResults) { item in
                                Button {
                                    selectedCollection = item
                                } label: {
                                    HStack(spacing: 12) {
                                        ArtworkView(url: item.artworkURL.flatMap(URL.init), cornerRadius: item.kind == "artist" ? 24 : 12)
                                            .frame(width: 48, height: 48)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.title)
                                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                                .foregroundColor(scheme.onSurface)
                                                .lineLimit(1)
                                            Text(item.subtitle.isEmpty ? item.kind.capitalized : item.subtitle)
                                                .font(.system(size: 12.5, design: .rounded))
                                                .foregroundColor(scheme.onSurfaceVariant)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .foregroundColor(scheme.onSurfaceVariant)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(scheme.surfaceContainerLow)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                }
                                .buttonStyle(RoundedPillPressStyle())
                            }
                        } else if onlineResults.isEmpty {
                            Text("No online matches found.")
                                .font(.system(size: 14, design: .rounded))
                                .foregroundColor(scheme.onSurfaceVariant)
                                .padding(.vertical, 10)
                        } else {
                            ForEach(onlineResults) { track in
                                TrackRowView(
                                    track: track,
                                    isCurrent: player.currentTrack?.id == track.id,
                                    isPlaying: player.isPlaying
                                ) {
                                    store.addRecentSearch(query)
                                    player.play(track: track, in: onlineResults)
                                }
                            }
                        }
                    }
                }

                Spacer(minLength: 160)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .onChange(of: query) { newValue in
            runSearch(newValue, immediate: false)
        }
        .onChange(of: backend) { _ in
            runSearch(query, immediate: true)
        }
        .sheet(item: $selectedCollection) { item in
            InnerTubeCollectionSheet(collection: item)
        }
    }

    private func runSearch(_ raw: String, immediate: Bool) {
        searchTask?.cancel()
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            onlineResults = []
            collectionResults = []
            isSearching = false
            return
        }
        let activeBackend = backend
        let activeFilter = ytFilter
        searchTask = Task {
            if !immediate {
                try? await Task.sleep(for: .milliseconds(320))
            }
            if Task.isCancelled { return }
            isSearching = true
            switch activeBackend {
            case .jiosaavn:
                collectionResults = []
                let results = (try? await SaavnService.searchSongs(query: trimmed, limit: 22)) ?? []
                if Task.isCancelled { return }
                onlineResults = results.filter { !hideExplicit || !$0.explicit }
            case .youtubeMusic:
                let region = StreamingConfigStore.shared.ytRegion
                let lang = StreamingConfigStore.shared.ytLanguage
                if activeFilter == .albums || activeFilter == .artists || activeFilter == .playlists {
                    let collections = await InnerTubeEngine.searchCollections(query: trimmed, filter: activeFilter, region: region, language: lang)
                    if Task.isCancelled { return }
                    collectionResults = collections
                    onlineResults = collections.isEmpty
                        ? await InnerTubeEngine.search(query: trimmed, filter: .songs, region: region, language: lang)
                        : []
                } else {
                    collectionResults = []
                    let results = await InnerTubeEngine.search(query: trimmed, filter: activeFilter, region: region, language: lang)
                    if Task.isCancelled { return }
                    onlineResults = results.filter { !hideExplicit || !$0.explicit }
                }
            }
            isSearching = false
        }
    }
}

struct InnerTubeCollectionSheet: View {
    let collection: InnerTubeBrowseCollection

    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.dismiss) private var dismiss
    @State private var tracks: [Track] = []
    @State private var loading = true

    var body: some View {
        NavigationStack {
            List {
                if loading {
                    ProgressView("Loading tracks…")
                } else if tracks.isEmpty {
                    Text("No playable tracks found for this collection.")
                        .foregroundStyle(.secondary)
                } else {
                    Button {
                        if let first = tracks.first {
                            player.play(track: first, in: tracks)
                            dismiss()
                        }
                    } label: {
                        Label("Play all (\(tracks.count))", systemImage: "play.fill")
                    }
                    ForEach(tracks) { track in
                        Button {
                            player.play(track: track, in: tracks)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(track.title).font(.headline)
                                Text(track.displayArtist).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle(collection.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .task {
                let region = StreamingConfigStore.shared.ytRegion
                let lang = StreamingConfigStore.shared.ytLanguage
                tracks = await InnerTubeEngine.fetchCollectionTracks(browseId: collection.browseId, region: region, language: lang)
                loading = false
            }
        }
    }
}
