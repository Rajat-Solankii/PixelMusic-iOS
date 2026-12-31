import SwiftUI

struct CollectionSelection: View {
    let albums: Bool
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.dismiss) private var dismiss
    @State private var selected = Set<String>()
    @State private var naming = false
    @State private var name = ""
    struct Entry: Identifiable {
        let id: String
        let title: String
        let tracks: [Track]
    }

    var body: some View {
        let entries = albums
            ? store.albumGroups.map { Entry(id: $0.id, title: $0.title + " · " + $0.artist, tracks: $0.tracks) }
            : store.playlists.map { Entry(id: $0.id.uuidString, title: $0.name, tracks: store.tracks(for: $0)) }
        let songs = Self.union(entries.filter { selected.contains($0.id) })
        NavigationStack {
            List {
                ForEach(entries) { entry in
                    Button {
                        if selected.contains(entry.id) { selected.remove(entry.id) } else { selected.insert(entry.id) }
                    } label: {
                        HStack {
                            Image(systemName: selected.contains(entry.id) ? "checkmark.circle.fill" : "circle")
                            Text(entry.title)
                            Spacer()
                            Text("\(entry.tracks.count)").font(.caption)
                        }
                    }
                }
            }.navigationTitle(albums ? "Select albums" : "Select playlists")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button(selected.count == entries.count ? "Clear" : "All") {
                        selected = selected.count == entries.count ? [] : Set(entries.map(\.id))
                    }
                }
                ToolbarItem(placement: .bottomBar) {
                    Menu("\(songs.count) songs · Actions") {
                        Button("Play") {
                            if let first = songs.first { player.play(track: first, in: songs); dismiss() }
                        }
                        Button("Add to queue") { for song in songs { player.addToQueue(song) }; dismiss() }
                        Button("Create combined playlist") { naming = true }
                    }.disabled(songs.isEmpty)
                }
            }
            .alert("Combined playlist", isPresented: $naming) {
                TextField("Name", text: $name)
                Button("Create") { store.createPlaylist(name: name, initialTrackIds: songs.map(\.id)); dismiss() }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    static func union(_ entries: [Entry]) -> [Track] {
        var seen = Set<String>()
        return entries.flatMap(\.tracks).filter { seen.insert($0.id).inserted }
    }
}

struct ArtistPicker: View {
    let song: Track
    @EnvironmentObject private var store: LocalStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                let artists = store.artistGroups.filter { item in item.tracks.contains { $0.id == song.id } }
                if artists.isEmpty { Text("No matching artist in Library.") }
                ForEach(artists) { artist in NavigationLink(artist.name) { ArtistPage(artist: artist) } }
                NavigationLink("Artist credit settings") { ArtistRulesPage() }
            }.navigationTitle("Artists").toolbar { Button("Done") { dismiss() } }
        }
    }
}
