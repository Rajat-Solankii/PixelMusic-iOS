import SwiftUI

struct LibraryView: View {
    @Binding var showSettings: Bool
    @Binding var showStats: Bool
    let onScrollDelta: (CGFloat) -> Void

    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.pixelScheme) private var scheme

    @AppStorage("libraryOrder") private var orderOfTabs = ""
    @AppStorage("songOrder") private var order = "Added"
    @State private var category: LibraryCategory = .songs
    @State private var sourceFilter: LibrarySourceFilter = .all
    @State private var selecting = false
    @State private var importing = false
    @State private var showFileImporter = false
    @State private var showProviders = false
    @State private var builder = false
    @State private var showCreatePlaylist = false
    @State private var newPlaylistName = ""
    @State private var lastScrollY: CGFloat = 0

    private var filteredSongs: [Track] {
        switch order {
        case "Title": return sourceSongs.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case "Artist": return sourceSongs.sorted { $0.displayArtist.localizedStandardCompare($1.displayArtist) == .orderedAscending }
        case "Duration": return sourceSongs.sorted { $0.durationSeconds > $1.durationSeconds }
        default: return sourceSongs
        }
    }

    private var sourceSongs: [Track] {
        switch sourceFilter {
        case .all: return store.libraryTracks
        case .online: return store.libraryTracks.filter { $0.source == .online }
        case .local: return store.libraryTracks.filter { $0.source == .local }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    LibrarySyncOverlayView()
                    if importing { ProgressView("Importing audio…") }
                    categoryPills
                    actionBar
                    contentBody
                    Spacer(minLength: 160)
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .background(
                    GeometryReader { geo in
                        Color.clear.preference(key: ScrollOffsetPreferenceKey.self, value: geo.frame(in: .named("libScroll")).minY)
                    }
                )
            }
            .coordinateSpace(name: "libScroll")
            .onPreferenceChange(ScrollOffsetPreferenceKey.self) { minY in
                let delta = lastScrollY - minY
                lastScrollY = minY
                onScrollDelta(delta)
            }
            .background(scheme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: LocalImportService.supportedTypes,
                allowsMultipleSelection: true
            ) { result in
                if case .success(let urls) = result {
                    Task {
                        importing = true
                        LibrarySyncState.shared.begin(label: "Importing \(urls.count) file\(urls.count == 1 ? "" : "s")…", total: urls.count)
                        defer {
                            importing = false
                            LibrarySyncState.shared.end()
                        }
                        let imported = await LocalImportService.importFiles(from: urls)
                        LibrarySyncState.shared.update(completed: imported.count)
                        store.upsertTracks(imported)
                        if !imported.isEmpty { Haptics.confirm() }
                    }
                }
            }
            .sheet(isPresented: $builder) { PlaylistBuilder() }
            .alert("New Playlist", isPresented: $showCreatePlaylist) {
                TextField("Playlist name", text: $newPlaylistName)
                Button("Create") {
                    store.createPlaylist(name: newPlaylistName)
                    newPlaylistName = ""
                    Haptics.confirm()
                }
                Button("Cancel", role: .cancel) { newPlaylistName = "" }
            }
            .task {
                let existing = Set(store.libraryTracks.compactMap { $0.localFileName })
                let scanned = await LocalImportService.scanDocumentsMusicFolder(existingFileNames: existing)
                if !scanned.isEmpty {
                    store.upsertTracks(scanned)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("Library")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundColor(scheme.onSurface)
            Spacer()

            Button {
                Haptics.tick()
                showProviders = true
            } label: {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(scheme.onSurface)
                    .frame(width: 40, height: 40)
                    .background(scheme.surfaceContainer)
                    .clipShape(Circle())
            }
            .buttonStyle(RoundedPillPressStyle())
            .sheet(isPresented: $showProviders) { StreamingProviderSheet() }

            Button {
                Haptics.tick()
                showFileImporter = true
            } label: {
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(scheme.onSurface)
                    .frame(width: 40, height: 40)
                    .background(scheme.surfaceContainer)
                    .clipShape(Circle())
            }
            .buttonStyle(RoundedPillPressStyle())

            Button {
                Haptics.tick()
                showStats = true
            } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(scheme.onSurface)
                    .frame(width: 40, height: 40)
                    .background(scheme.surfaceContainer)
                    .clipShape(Circle())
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
        .padding(.horizontal, 4)
    }

    private var categoryPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LibraryCategory.ordered(orderOfTabs)) { item in
                    let selected = item == category
                    Button {
                        Haptics.tick()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                            category = item
                        }
                    } label: {
                        Text(item.label)
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                            .foregroundColor(selected ? scheme.onPrimary : scheme.onSurface)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(selected ? scheme.primary : scheme.surfaceContainerLow)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(RoundedPillPressStyle(pressedScale: 0.94))
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private var actionBar: some View {
        HStack(spacing: 8) {
            Button {
                Haptics.tick()
                let list = category == .favorites ? store.favoriteTracks :
                    (category == .offline || category == .folders ? store.libraryTracks.filter(\.isDownloadedOrLocal) : filteredSongs)
                let shuffled = list.shuffled()
                if let first = shuffled.first {
                    player.play(track: first, in: shuffled)
                }
            } label: {
                Label("Shuffle", systemImage: "shuffle")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundColor(scheme.onSurface)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(scheme.surfaceContainer)
                    .clipShape(Capsule())
            }
            .buttonStyle(RoundedPillPressStyle())

            Spacer()

            if category == .songs {
                Menu {
                    Picker("Sort by", selection: $order) {
                        ForEach(["Added", "Title", "Artist", "Duration"], id: \.self) { Text($0) }
                    }
                } label: { Image(systemName: "arrow.up.arrow.down").padding(8) }.accessibilityLabel("Sort songs")
                Button {
                    Haptics.tick()
                    sourceFilter = sourceFilter.next
                } label: {
                    Text(sourceFilter.label)
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundColor(scheme.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(scheme.primaryContainer.opacity(0.6))
                        .clipShape(Capsule())
                }
                .buttonStyle(RoundedPillPressStyle())
            }

            if (category == .playlists && !store.playlists.isEmpty) || (category == .albums && !store.libraryTracks.isEmpty) {
                Button { selecting = true } label: { Image(systemName: "checklist").padding(8) }
                    .accessibilityLabel("Select multiple collections")
                    .sheet(isPresented: $selecting) { CollectionSelection(albums: category == .albums) }
            }
            if category == .playlists {
                NavigationLink { PlaylistTransfer().toolbar(.visible, for: .navigationBar) } label: {
                    Image(systemName: "square.and.arrow.up.on.square").padding(8)
                }.accessibilityLabel("Import or export playlists")
                Menu {
                    Button("Empty playlist") { showCreatePlaylist = true }
                    Button("Build from description") { builder = true }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(scheme.onPrimary)
                        .frame(width: 36, height: 36)
                        .background(scheme.primary)
                        .clipShape(Circle())
                }
                .buttonStyle(RoundedPillPressStyle())
            }
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private var contentBody: some View {
        switch category {
        case .offline:
            let offline = store.libraryTracks.filter(\.isDownloadedOrLocal)
            if offline.isEmpty { Text("Import audio from Files to listen offline.") }
            SongRows(tracks: offline)
        case .folders:
            ForEach(TrackSource.allCases) { source in
                let items = store.libraryTracks.filter { $0.source == source && $0.isDownloadedOrLocal }
                let label = source == .local ? "Imported music" : "Downloads"
                NavigationLink { CollectionPage(title: label, tracks: items) } label: {
                    Label("\(label) (\(items.count))", systemImage: "folder.fill").padding()
                }
            }
        case .songs:
            if filteredSongs.isEmpty {
                emptyState(
                    icon: "music.note",
                    title: "No songs yet",
                    bodyText: "Tap the import button above to add MP3, FLAC, M4A, or WAV files, or play songs from Home & Search."
                )
            } else {
                VStack(spacing: 6) {
                    let songs = filteredSongs
                    ForEach(songs) { track in
                        TrackRowView(
                            track: track,
                            isCurrent: player.currentTrack?.id == track.id,
                            isPlaying: player.isPlaying
                        ) {
                            player.play(track: track, in: songs)
                        }
                    }
                }
            }

        case .albums:
            let albums = store.albumGroups
            if albums.isEmpty {
                emptyState(icon: "square.stack", title: "No albums", bodyText: "Played or imported tracks will appear grouped by album here.")
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 14) {
                    ForEach(albums) { album in
                        NavigationLink {
                            TrackCollectionDetailView(title: album.title, subtitle: album.artist, artworkURL: album.artworkURL, tracks: album.tracks)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                ArtworkView(url: album.artworkURL, cornerRadius: 20)
                                    .aspectRatio(1, contentMode: .fit)
                                Text(album.title)
                                    .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                                    .foregroundColor(scheme.onSurface)
                                    .lineLimit(1)
                                Text("\(album.artist) · \(album.tracks.count)")
                                    .font(.system(size: 12, design: .rounded))
                                    .foregroundColor(scheme.onSurfaceVariant)
                                    .lineLimit(1)
                            }
                            .padding(8)
                            .background(scheme.surfaceContainerLow)
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        }
                        .buttonStyle(RoundedPillPressStyle())
                    }
                }
            }

        case .artists:
            let artists = store.artistGroups
            if artists.isEmpty {
                emptyState(icon: "person.2.fill", title: "No artists", bodyText: "Artists from your library will appear here.")
            } else {
                VStack(spacing: 6) {
                    ForEach(artists) { artist in
                        NavigationLink {
                            ArtistPage(artist: artist)
                        } label: {
                            HStack(spacing: 12) {
                                ArtworkView(url: artist.artworkURL, cornerRadius: 24, placeholderIcon: "person.fill")
                                    .frame(width: 48, height: 48)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(artist.name)
                                        .font(.system(size: 15.5, weight: .semibold, design: .rounded))
                                        .foregroundColor(scheme.onSurface)
                                        .lineLimit(1)
                                    Text("\(artist.tracks.count) Song\(artist.tracks.count == 1 ? "" : "s")")
                                        .font(.system(size: 12.5, design: .rounded))
                                        .foregroundColor(scheme.onSurfaceVariant)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(scheme.onSurfaceVariant)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(scheme.surfaceContainerLow)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(RoundedPillPressStyle())
                    }
                }
            }

        case .playlists:
            if store.playlists.isEmpty {
                emptyState(icon: "music.note.list", title: "No playlists", bodyText: "Tap + to create your first playlist.")
            } else {
                VStack(spacing: 6) {
                    ForEach(store.playlists) { playlist in
                        let items = store.tracks(for: playlist)
                        NavigationLink {
                            TrackCollectionDetailView(
                                title: playlist.name,
                                subtitle: "\(items.count) songs",
                                artworkURL: items.first?.resolvedArtworkURL(),
                                tracks: items,
                                playlistID: playlist.id,
                                onDeletePlaylist: { store.deletePlaylist(playlist) }
                            )
                        } label: {
                            HStack(spacing: 12) {
                                ArtworkView(url: items.first?.resolvedArtworkURL(), cornerRadius: 14, placeholderIcon: "music.note.list")
                                    .frame(width: 48, height: 48)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(playlist.name)
                                        .font(.system(size: 15.5, weight: .semibold, design: .rounded))
                                        .foregroundColor(scheme.onSurface)
                                    Text("\(items.count) songs")
                                        .font(.system(size: 12.5, design: .rounded))
                                        .foregroundColor(scheme.onSurfaceVariant)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(scheme.onSurfaceVariant)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(scheme.surfaceContainerLow)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(RoundedPillPressStyle())
                    }
                }
            }

        case .favorites:
            let favs = store.favoriteTracks
            if favs.isEmpty {
                emptyState(icon: "heart", title: "No liked songs", bodyText: "Tap the heart button in the player or song menu to save favorites.")
            } else {
                VStack(spacing: 6) {
                    ForEach(favs) { track in
                        TrackRowView(
                            track: track,
                            isCurrent: player.currentTrack?.id == track.id,
                            isPlaying: player.isPlaying
                        ) {
                            player.play(track: track, in: favs)
                        }
                    }
                }
            }
        }
    }

    private func emptyState(icon: String, title: String, bodyText: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 32, weight: .semibold))
                .foregroundColor(scheme.primary)
                .frame(width: 64, height: 64)
                .background(scheme.primaryContainer.opacity(0.6))
                .clipShape(Circle())
            Text(title)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundColor(scheme.onSurface)
            Text(bodyText)
                .font(.system(size: 13.5, design: .rounded))
                .foregroundColor(scheme.onSurfaceVariant)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }
}

struct TrackCollectionDetailView: View {
    let title: String
    let subtitle: String
    let artworkURL: URL?
    let tracks: [Track]
    @EnvironmentObject private var store: LocalStore
    private var currentPlaylist: Playlist? { store.playlists.first { $0.id == playlistID } }
    private var currentSongs: [Track] { currentPlaylist.map { store.tracks(for: $0) } ?? tracks }
    var playlistID: UUID? = nil
    var onDeletePlaylist: (() -> Void)? = nil

    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.pixelScheme) private var scheme
    @State private var confirmDelete = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let tracks = currentSongs
        let title = currentPlaylist?.name ?? self.title
        let subtitle = currentPlaylist == nil ? self.subtitle : "\(tracks.count) songs"
        ScrollView {
            VStack(spacing: 16) {
                ArtworkView(url: artworkURL, cornerRadius: 24)
                    .frame(width: 190, height: 190)

                VStack(spacing: 4) {
                    Text(title)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(scheme.onSurface)
                    Text(subtitle)
                        .font(.system(size: 14, design: .rounded))
                        .foregroundColor(scheme.onSurfaceVariant)
                }

                HStack(spacing: 10) {
                    Button {
                        if let first = tracks.first { player.play(track: first, in: tracks) }
                    } label: {
                        Label("Play", systemImage: "play.fill")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundColor(scheme.onPrimary)
                            .padding(.horizontal, 26)
                            .padding(.vertical, 12)
                            .background(scheme.primary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(RoundedPillPressStyle())

                    Button {
                        let s = tracks.shuffled()
                        if let first = s.first { player.play(track: first, in: s) }
                    } label: {
                        Label("Shuffle", systemImage: "shuffle")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundColor(scheme.onSurface)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 12)
                            .background(scheme.surfaceContainer)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(RoundedPillPressStyle())
                }

                VStack(spacing: 6) {
                    ForEach(tracks) { track in
                        TrackRowView(
                            track: track,
                            isCurrent: player.currentTrack?.id == track.id,
                            isPlaying: player.isPlaying
                        ) {
                            player.play(track: track, in: tracks)
                        }
                    }
                }
                Spacer(minLength: 120)
            }
            .padding(16)
        }
        .background(scheme.background.ignoresSafeArea())
        .toolbar(.visible, for: .navigationBar)
        .navigationTitle(title)
        .confirmationDialog("Delete this playlist? Songs stay in your library.", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete playlist", role: .destructive) { onDeletePlaylist?(); dismiss() }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let playlistID {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink("Edit") { PlaylistEditor(id: playlistID) }
                }
            }
            if onDeletePlaylist != nil {
                ToolbarItem(placement: .destructiveAction) {
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Image(systemName: "trash")
                    }
                }
            }
        }
    }
}
