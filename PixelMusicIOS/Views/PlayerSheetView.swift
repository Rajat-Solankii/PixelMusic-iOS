import SwiftUI
import AVKit
import UIKit

struct PlayerSheetView: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.pixelScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    @AppStorage("playerBlur") private var playerBlur = 56.0
    @State private var isScrubbing = false
    @State private var scrubValue: Double = 0
    @State private var chooseArtist = false
    @State private var lyricTools = false
    @State private var showLyrics = false
    @State private var info = false
    @State private var showFormat = false
    @State private var showQueue = false
    @State private var showSleepTimer = false
    @State private var showPlaylistPicker = false

    private var accent: Color { Color(uiColor: player.dominantColor) }
    private var layout: PlayerLayoutStyle { store.preferences.playerLayout }

    var body: some View {
        ZStack {
            atmosphereBackground
            if let track = player.currentTrack {
                VStack(spacing: layout == .kinetic ? 14 : 18) {
                    topBar(track: track)
                    Spacer(minLength: 4)

                    if showLyrics {
                        LyricsPanelView(track: track, accent: accent)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        artworkHero(track: track)
                    }

                    Spacer(minLength: 4)
                    titleAndActions(track: track)
                    scrubberAndBadge(track: track)
                    transportControls
                    secondaryPillBar(track: track)
                }
                .padding(.horizontal, 22)
                .padding(.top, 12)
                .padding(.bottom, 22)
            }
        }
        .sheet(isPresented: $chooseArtist) { if let song = player.currentTrack { ArtistPicker(song: song) } }
        .sheet(isPresented: $lyricTools) { LocalLyricsTools() }
        .sheet(isPresented: $info) { if let song = player.currentTrack { SongInspector(song: song) } }
        .sheet(isPresented: $showFormat) {
            NavigationStack { SoundEditor() }
        }
        .sheet(isPresented: $showQueue) {
            QueueSheetView()
        }
        .sheet(isPresented: $showPlaylistPicker) {
            if let track = player.currentTrack {
                AddToPlaylistSheet(track: track)
            }
        }
        .confirmationDialog("Sleep timer", isPresented: $showSleepTimer, titleVisibility: .visible) {
            Button("15 minutes") { player.setSleepTimer(minutes: 15) }
            Button("30 minutes") { player.setSleepTimer(minutes: 30) }
            Button("45 minutes") { player.setSleepTimer(minutes: 45) }
            Button("60 minutes") { player.setSleepTimer(minutes: 60) }
            if player.sleepTimerRemainingSeconds != nil {
                Button("Turn off timer", role: .destructive) { player.setSleepTimer(minutes: nil) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    /// Mirrors Android's FullPlayerAtmosphereBackground: softer blend in light mode, deeper in dark mode.
    private var atmosphereBackground: some View {
        ZStack {
            (scheme.isDark ? Color(hex: 0x090D14) : scheme.primaryContainer)
                .ignoresSafeArea()

            if let artURL = player.currentTrack?.resolvedArtworkURL() {
                ArtworkView(url: artURL, cornerRadius: 0)
                    .ignoresSafeArea()
                    .blur(radius: playerBlur)
                    .scaleEffect(1.25)
                    .opacity(scheme.isDark ? 0.62 : 0.24)
            }

            if scheme.isDark {
                LinearGradient(
                    colors: [Color.black.opacity(0.22), Color.clear, Color.black.opacity(0.76)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            } else {
                scheme.primaryContainer.opacity(0.36)
                    .ignoresSafeArea()
            }
        }
    }

    private func topBar(track: Track) -> some View {
        HStack(spacing: 10) {
            Button {
                Haptics.tick()
                player.isPlayerExpanded = false
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(scheme.onSurface)
                    .frame(width: 40, height: 40)
                    .background(scheme.surfaceContainerHigh.opacity(0.7))
                    .clipShape(Circle())
            }
            .buttonStyle(RoundedPillPressStyle())

            VStack(spacing: 1) {
                Text("Now Playing")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(scheme.onSurface)
                if let rem = player.sleepTimerRemainingSeconds {
                    Text("Sleep in \(TimeFormatter.mmss(Double(rem)))")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundColor(accent)
                }
            }

            Spacer()

            AirPlayButton()
                .frame(width: 40, height: 40)
                .background(scheme.surfaceContainerHigh.opacity(0.7))
                .clipShape(Circle())

            Button {
                Haptics.tick()
                showQueue = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(scheme.onSurface)
                    .frame(width: 40, height: 40)
                    .background(scheme.surfaceContainerHigh.opacity(0.7))
                    .clipShape(Circle())
            }
            .buttonStyle(RoundedPillPressStyle())
        }
    }

    private func artworkHero(track: Track) -> some View {
        let corner: CGFloat = layout == .kinetic ? 32 : (layout == .classic ? 18 : 26)
        return GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ArtworkView(url: track.resolvedArtworkURL(), cornerRadius: corner)
                .frame(width: side, height: side)
                .scaleEffect(player.isPlaying ? 1.0 : 0.94)
                .animation(.spring(response: 0.42, dampingFraction: 0.78), value: player.isPlaying)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxHeight: 360)
    }

    private func titleAndActions(track: Track) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .font(.system(size: layout == .kinetic ? 24 : 21, weight: .bold, design: .rounded))
                    .foregroundColor(scheme.onSurface)
                    .lineLimit(1)
                Text(track.displayArtist)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundColor(scheme.onSurfaceVariant)
                    .lineLimit(1)
            }
            Spacer()

            Button {
                Haptics.tick()
                withAnimation(.easeInOut(duration: 0.2)) {
                    showLyrics.toggle()
                }
            } label: {
                Image(systemName: showLyrics ? "quote.bubble.fill" : "quote.bubble")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(showLyrics ? scheme.onPrimary : scheme.onSurface)
                    .frame(width: 40, height: 40)
                    .background(showLyrics ? accent : scheme.surfaceContainerHigh.opacity(0.75))
                    .clipShape(Circle())
            }
            .buttonStyle(RoundedPillPressStyle())

            Menu {
                Button("View artists") { chooseArtist = true }
                Button("Lyrics controls") { lyricTools = true }
                Button { info = true } label: { Label("Song information and sharing", systemImage: "info.circle") }
                Button { showFormat = true } label: {
                    Label("Stream info and equalizer", systemImage: "slider.horizontal.3")
                }
                Button { showPlaylistPicker = true } label: {
                    Label("Add to playlist", systemImage: "plus.rectangle.on.rectangle")
                }
                Button { showSleepTimer = true } label: {
                    Label("Sleep timer", systemImage: "moon.zzz")
                }
                if track.source == .online && !track.isDownloadedOrLocal {
                    Button {
                        Task { await player.downloadTrack(track) }
                    } label: {
                        Label("Download offline", systemImage: "arrow.down.circle")
                    }
                }
                if let shareURL = URL(string: "https://www.pixelmusic.me/listen?v=\(track.id.replacingOccurrences(of: "saavn_", with: ""))"), track.source == .online {
                    ShareLink(item: shareURL) {
                        Label("Share link", systemImage: "square.and.arrow.up")
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(scheme.onSurface)
                    .frame(width: 40, height: 40)
                    .background(scheme.surfaceContainerHigh.opacity(0.75))
                    .clipShape(Circle())
            }
        }
    }

    private func scrubberAndBadge(track: Track) -> some View {
        let maxDur = max(player.duration, 1)
        return VStack(spacing: 6) {
            Slider(
                value: Binding(
                    get: { isScrubbing ? scrubValue : min(player.currentTime, maxDur) },
                    set: { newVal in scrubValue = newVal }
                ),
                in: 0...maxDur,
                onEditingChanged: { editing in
                    isScrubbing = editing
                    if !editing {
                        player.seek(to: scrubValue)
                    }
                }
            )
            .tint(accent)

            HStack {
                Text(TimeFormatter.mmss(isScrubbing ? scrubValue : player.currentTime))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(scheme.onSurfaceVariant)
                Spacer()
                Text(player.currentFormatInfo?.badgeText ?? "Loading…")
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .foregroundColor(scheme.onSurface)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(scheme.surfaceContainerHigh.opacity(0.68))
                    .clipShape(Capsule())
                Spacer()
                Text(TimeFormatter.mmss(player.duration))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(scheme.onSurfaceVariant)
            }
        }
    }

    private var transportControls: some View {
        HStack(spacing: layout == .expressive ? 14 : 26) {
            Button {
                Haptics.tick()
                player.previous()
            } label: {
                Image(systemName: "backward.end.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(layout == .expressive ? .white : scheme.onSurface)
                    .frame(width: layout == .expressive ? 80 : 54, height: layout == .expressive ? 68 : 54)
                    .background(layout == .expressive ? accent : Color.clear)
                    .clipShape(Capsule())
            }
            .buttonStyle(RoundedPillPressStyle())

            Button {
                Haptics.tick()
                player.togglePlayPause()
            } label: {
                ZStack {
                    if player.isBuffering {
                        ProgressView()
                            .tint(scheme.isDark ? scheme.onPrimary : .black)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundColor(layout == .expressive ? scheme.onPrimaryContainer : .white)
                    }
                }
                .frame(width: layout == .expressive ? 92 : 76, height: layout == .expressive ? 68 : 76)
                .background(layout == .expressive ? scheme.primaryContainer : accent)
                .clipShape(Circle())
            }
            .buttonStyle(RoundedPillPressStyle())

            Button {
                Haptics.tick()
                player.next()
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(layout == .expressive ? .white : scheme.onSurface)
                    .frame(width: layout == .expressive ? 80 : 54, height: layout == .expressive ? 68 : 54)
                    .background(layout == .expressive ? accent : Color.clear)
                    .clipShape(Capsule())
            }
            .buttonStyle(RoundedPillPressStyle())
        }
    }

    private func secondaryPillBar(track: Track) -> some View {
        let isFav = store.isFavorite(track.id)
        return HStack(spacing: 4) {
            Button {
                player.toggleShuffle()
            } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(player.isShuffleEnabled ? accent : scheme.onSurface)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(player.isShuffleEnabled ? accent.opacity(0.18) : Color.clear)
                    .clipShape(Capsule())
            }

            Button {
                player.cycleRepeatMode()
            } label: {
                Image(systemName: player.repeatMode.systemImage)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(player.repeatMode != .off ? accent : scheme.onSurface)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(player.repeatMode != .off ? accent.opacity(0.18) : Color.clear)
                    .clipShape(Capsule())
            }

            Button {
                Haptics.tick()
                store.toggleFavorite(track)
            } label: {
                Image(systemName: isFav ? "heart.fill" : "heart")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(isFav ? accent : scheme.onSurface)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(isFav ? accent.opacity(0.18) : Color.clear)
                    .clipShape(Capsule())
            }
        }
        .padding(5)
        .background(scheme.surfaceContainerHigh.opacity(0.75))
        .clipShape(Capsule())
    }
}

struct LyricsPanelView: View {
    @AppStorage("lyricOffset") private var lyricOffset = 0.0
    let track: Track
    let accent: Color
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.pixelScheme) private var scheme

    private func karaoke(_ line: LyricsLine, active: Bool) -> Text {
        guard active, !line.words.isEmpty else { return Text(line.text) }
        return line.words.reduce(Text("")) { text, word in
            text + Text(word.text + " ").foregroundColor(player.currentTime + lyricOffset >= word.startSeconds ? accent : scheme.onSurfaceVariant)
        }
    }

    private var activeIndex: Int? {
        guard let lyrics = player.currentLyrics, lyrics.isSynced else { return nil }
        let t = player.currentTime + lyricOffset
        return lyrics.lines.lastIndex { ($0.timeSeconds ?? .infinity) <= t + 0.15 }
    }

    var body: some View {
        Group {
            if player.isLoadingLyrics {
                ProgressView("Finding lyrics…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let lyrics = player.currentLyrics, !lyrics.lines.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(lyrics.isSynced ? "Synced via \(lyrics.provider)" : "Plain lyrics · \(lyrics.provider)")
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                .foregroundColor(scheme.onSurfaceVariant)
                                .padding(.bottom, 4)

                            ForEach(lyrics.lines) { line in
                                let isActive = line.id == activeIndex
                                karaoke(line, active: isActive)
                                    .font(.system(size: isActive ? 22 : 17.5, weight: isActive ? .bold : .medium, design: .rounded))
                                    .foregroundColor(isActive ? scheme.onSurface : scheme.onSurfaceVariant.opacity(lyrics.isSynced ? 0.58 : 0.9))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(line.id)
                                    .onTapGesture {
                                        if let ts = line.timeSeconds {
                                            Haptics.tick()
                                            player.seek(to: max(0, ts - lyricOffset))
                                        }
                                    }
                            }
                            Spacer(minLength: 40)
                        }
                        .padding(.vertical, 12)
                    }
                    .onChange(of: activeIndex) { newIdx in
                        if let newIdx {
                            withAnimation(.easeInOut(duration: 0.35)) {
                                proxy.scrollTo(newIdx, anchor: .center)
                            }
                        }
                    }
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "text.quote")
                        .font(.system(size: 28))
                        .foregroundColor(scheme.onSurfaceVariant)
                    Text("No lyrics found for this track.")
                        .font(.system(size: 14.5, design: .rounded))
                        .foregroundColor(scheme.onSurfaceVariant)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.horizontal, 12)
        .background(scheme.surfaceContainerLow.opacity(0.45))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

struct QueueSheetView: View {
    @EnvironmentObject private var queueStore: LocalStore
    @State private var saving = false
    @State private var playlistName = ""
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.pixelScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(player.queue.enumerated()), id: \.offset) { index, track in
                    HStack(spacing: 12) {
                        ArtworkView(url: track.resolvedArtworkURL(), cornerRadius: 10)
                            .frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title)
                                .font(.system(size: 14.5, weight: index == player.currentIndex ? .bold : .medium, design: .rounded))
                                .foregroundColor(index == player.currentIndex ? scheme.primary : scheme.onSurface)
                                .lineLimit(1)
                            Text(track.displayArtist)
                                .font(.system(size: 12, design: .rounded))
                                .foregroundColor(scheme.onSurfaceVariant)
                                .lineLimit(1)
                        }
                        Spacer()
                        if index == player.currentIndex {
                            Image(systemName: "waveform")
                                .foregroundColor(scheme.primary)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        Haptics.tick()
                        player.play(track: track)
                    }
                }
                .onDelete { offsets in
                    for idx in offsets.sorted(by: >) {
                        player.removeFromQueue(at: idx)
                    }
                }
                .onMove { source, destination in
                    player.moveQueueItem(from: source, to: destination)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Next up")
            .toolbar {
                ToolbarItem(placement: .bottomBar) {
                    Button("Save queue as playlist") { saving = true }.disabled(player.queue.isEmpty)
                }
            }
            .alert("Save queue", isPresented: $saving) {
                TextField("Playlist name", text: $playlistName)
                Button("Save") {
                    var seen = Set<String>()
                    let tracks = player.queue.filter { seen.insert($0.id).inserted }
                    queueStore.upsertTracks(tracks)
                    queueStore.createPlaylist(name: playlistName, initialTrackIds: tracks.map(\.id))
                    playlistName = ""
                }.disabled(playlistName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Cancel", role: .cancel) {}
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Clear") {
                        player.clearQueueKeepingCurrent()
                    }
                    .disabled(player.queue.count <= 1)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.prioritizesVideoDevices = false
        picker.tintColor = UIColor.label
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
