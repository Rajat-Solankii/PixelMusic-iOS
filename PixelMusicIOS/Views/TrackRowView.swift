import SwiftUI

struct TrackRowView: View {
    let track: Track
    var isCurrent: Bool = false
    var isPlaying: Bool = false
    var onTap: () -> Void

    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.pixelScheme) private var scheme
    @AppStorage("compactRows") private var compact = false
    @AppStorage("autoExpand") private var autoExpand = false
    @State private var deleteFile = false
    @State private var info = false
    @State private var showPlaylistPicker = false

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(url: track.resolvedArtworkURL(), cornerRadius: 12)
                .frame(width: compact ? 36 : 48, height: compact ? 36 : 48)
                .overlay(
                    Group {
                        if isCurrent {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.black.opacity(0.35))
                            Image(systemName: isPlaying ? "waveform" : "pause.fill")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white)
                        }
                    }
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(isCurrent ? scheme.primary : scheme.onSurface)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    if track.isDownloadedOrLocal {
                        Image(systemName: track.source == .local ? "internaldrive.fill" : "arrow.down.circle.fill")
                            .font(.system(size: 10))
                            .foregroundColor(scheme.primary)
                    }
                    Text(track.displayArtist)
                        .font(.system(size: 12.5, weight: .regular, design: .rounded))
                        .foregroundColor(scheme.onSurfaceVariant)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            if player.activeDownloads.contains(track.id) {
                ProgressView()
                    .scaleEffect(0.75)
            }

            Menu {
                Button { info = true } label: { Label("Song information and sharing", systemImage: "info.circle") }
                Button {
                    player.playNext(track)
                    Haptics.tick()
                } label: {
                    Label("Play next", systemImage: "text.line.first.and.arrowtriangle.forward")
                }

                Button {
                    player.addToQueue(track)
                    Haptics.tick()
                } label: {
                    Label("Add to queue", systemImage: "text.append")
                }

                Button {
                    store.toggleFavorite(track)
                    Haptics.tick()
                } label: {
                    Label(
                        store.isFavorite(track.id) ? "Remove from Liked" : "Like song",
                        systemImage: store.isFavorite(track.id) ? "heart.slash" : "heart"
                    )
                }

                Button {
                    showPlaylistPicker = true
                } label: {
                    Label("Add to playlist", systemImage: "plus.rectangle.on.rectangle")
                }

                if track.source == .online && !track.isDownloadedOrLocal {
                    Button {
                        Task { await player.downloadTrack(track) }
                    } label: {
                        Label("Download offline", systemImage: "arrow.down.circle")
                    }
                }

                if track.source == .local {
                    Button(role: .destructive) {
                        deleteFile = true
                    } label: {
                        Label("Delete local file", systemImage: "trash")
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(scheme.onSurfaceVariant)
                    .frame(width: 34, height: 34)
                    .background(scheme.surfaceContainerHigh.opacity(0.6))
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, compact ? 4 : 8)
        .background(isCurrent ? scheme.primaryContainer.opacity(0.45) : scheme.surfaceContainerLow)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture {
            Haptics.tick()
            onTap()
            if autoExpand { player.isPlayerExpanded = true }
        }
        .confirmationDialog("Delete this audio file from PixelMusic and its playlists?", isPresented: $deleteFile, titleVisibility: .visible) {
            Button("Delete local file", role: .destructive) { store.removeTrack(track) }
        }
        .sheet(isPresented: $info) { SongInspector(song: track) }
        .sheet(isPresented: $showPlaylistPicker) {
            AddToPlaylistSheet(track: track)
        }
    }
}

struct AddToPlaylistSheet: View {
    let track: Track
    @EnvironmentObject private var store: LocalStore
    @Environment(\.pixelScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    HStack(spacing: 10) {
                        TextField("New playlist name", text: $newName)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(scheme.surfaceContainer)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                        Button("Create") {
                            let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            store.createPlaylist(name: trimmed, initialTrackIds: [track.id])
                            newName = ""
                            Haptics.confirm()
                            dismiss()
                        }
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(scheme.onPrimary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(scheme.primary)
                        .clipShape(Capsule())
                    }

                    if store.playlists.isEmpty {
                        Text("No playlists yet. Create one above.")
                            .font(.system(size: 14, design: .rounded))
                            .foregroundColor(scheme.onSurfaceVariant)
                            .padding(.top, 28)
                    } else {
                        ForEach(store.playlists) { playlist in
                            Button {
                                store.addTrack(track, to: playlist.id)
                                Haptics.confirm()
                                dismiss()
                            } label: {
                                HStack {
                                    Image(systemName: "music.note.list")
                                        .foregroundColor(scheme.primary)
                                        .frame(width: 36, height: 36)
                                        .background(scheme.primaryContainer.opacity(0.6))
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(playlist.name)
                                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                                            .foregroundColor(scheme.onSurface)
                                        Text("\(playlist.trackIds.count) songs")
                                            .font(.system(size: 12, design: .rounded))
                                            .foregroundColor(scheme.onSurfaceVariant)
                                    }
                                    Spacer()
                                    if playlist.trackIds.contains(track.id) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(scheme.primary)
                                    }
                                }
                                .padding(12)
                                .background(scheme.surfaceContainerLow)
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            }
                            .buttonStyle(RoundedPillPressStyle())
                        }
                    }
                }
                .padding(16)
            }
            .background(scheme.background.ignoresSafeArea())
            .navigationTitle("Add to Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
