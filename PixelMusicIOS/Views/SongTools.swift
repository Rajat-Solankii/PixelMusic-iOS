import SwiftUI

struct PlaylistEditor: View {
    let id: UUID
    @EnvironmentObject private var store: LocalStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var ids: [String] = []
    @State private var picker = false
    @State private var loaded = false

    var body: some View {
        List {
            TextField("Playlist name", text: $name)
            Button("Add songs") { picker = true }
            Section("Drag to reorder") {
                ForEach(ids, id: \.self) { key in
                    Text(store.track(withId: key)?.title ?? "Unavailable song")
                }.onMove { ids.move(fromOffsets: $0, toOffset: $1) }
                .onDelete { ids.remove(atOffsets: $0) }
            }
            Color.clear.frame(height: 130).listRowBackground(Color.clear)
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Edit playlist")
        .toolbar {
            Button("Save") {
                store.updatePlaylist(id: id, name: name, tracks: ids)
                dismiss()
            }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .onAppear {
            guard !loaded, let playlist = store.playlists.first(where: { $0.id == id }) else { return }
            name = playlist.name
            var seen = Set<String>()
            ids = playlist.trackIds.filter { seen.insert($0).inserted }
            loaded = true
        }
        .sheet(isPresented: $picker) { LibraryPicker(ids: $ids) }
    }
}

struct LibraryPicker: View {
    @Binding var ids: [String]
    @EnvironmentObject private var store: LocalStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    var body: some View {
        NavigationStack {
            List(store.libraryTracks.filter { query.isEmpty || ($0.title + " " + $0.artist).localizedCaseInsensitiveContains(query) }) { song in
                Button {
                    if ids.contains(song.id) { ids.removeAll { $0 == song.id } } else { ids.append(song.id) }
                } label: {
                    HStack {
                        ArtworkView(url: song.resolvedArtworkURL()).frame(width: 44, height: 44)
                        VStack(alignment: .leading) { Text(song.title); Text(song.displayArtist).font(.caption) }
                        Spacer()
                        Image(systemName: ids.contains(song.id) ? "checkmark.circle.fill" : "circle")
                    }
                }
            }.navigationTitle("Choose songs").searchable(text: $query)
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

struct SongInspector: View {
    @State var song: Track
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.dismiss) private var dismiss
    @State private var crop = false
    @State private var pendingImage: UIImage?
    @State private var saveError = false
    @State private var editing = false
    @State private var sharing = false

    var body: some View {
        NavigationStack {
            Form {
                ArtworkView(url: song.resolvedArtworkURL(), cornerRadius: 24)
                    .frame(width: 180, height: 180).frame(maxWidth: .infinity).listRowBackground(Color.clear)
                if editing {
                    Section("Edit library metadata") {
                        Button("Change cover artwork") { crop = true }
                        if let pendingImage { Image(uiImage: pendingImage).resizable().frame(width: 90, height: 90) }
                        if saveError { Text("Artwork could not be saved.") }
                        TextField("Title", text: $song.title)
                        TextField("Artist", text: $song.artist)
                        TextField("Album", text: $song.album)
                        Toggle("Explicit", isOn: $song.explicit)
                        Button("Save to library") {
                            song.title = song.title.trimmingCharacters(in: .whitespacesAndNewlines)
                            if let pendingImage {
                                let file = "cover-\(UUID().uuidString).jpg"
                                guard let url = LocalDirectories.fileURL(in: .artwork, fileName: file),
                                      let data = pendingImage.jpegData(compressionQuality: 0.9) else { saveError = true; return }
                                do { try data.write(to: url, options: .atomic) }
                                catch { saveError = true; return }
                                song.localArtworkFileName = file
                                self.pendingImage = nil
                                saveError = false
                            }
                            store.upsertTracks([song])
                            for index in player.queue.indices where player.queue[index].id == song.id {
                                player.queue[index] = song
                            }
                            editing = false
                        }.disabled(song.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                } else {
                    Section {
                        Text(song.title).font(.title2.bold())
                        LabeledContent("Artist", value: song.displayArtist)
                        LabeledContent("Album", value: song.displayAlbum)
                        LabeledContent("Duration", value: song.formattedDuration)
                        LabeledContent("Source", value: song.source.label)
                        LabeledContent("Available offline", value: song.isDownloadedOrLocal ? "Yes" : "No")
                        Button("Edit details") { editing = true }
                        Button("Share song card") { sharing = true }
                    }
                    Section("In your library") {
                        if let artist = store.artistGroups.first(where: { $0.tracks.contains(where: { $0.id == song.id }) }) {
                            NavigationLink("View artist") { ArtistPage(artist: artist) }
                        }
                        if let album = store.albumGroups.first(where: { $0.tracks.contains(where: { $0.id == song.id }) }) {
                            NavigationLink("View album") { CollectionPage(title: album.title, tracks: album.tracks) }
                        }
                    }
                }
            }.navigationTitle("Song information").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .sheet(isPresented: $crop) { CoverEditor(image: $pendingImage) }
            .sheet(isPresented: $sharing) { SongCardStudio(song: song) }
        }
    }
}

struct SongCardStudio: View {
    let song: Track
    @Environment(\.dismiss) private var dismiss
    @State private var color = Color.indigo
    @State private var note = ""
    @State private var rendered: UIImage?
    @State private var sharing = false

    private var card: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("PIXELMUSIC", systemImage: "waveform").font(.headline)
            Spacer()
            Text(note.isEmpty ? song.title : note).font(.system(size: 34, weight: .heavy, design: .rounded))
                .lineLimit(6).minimumScaleFactor(0.5)
            if !note.isEmpty { Text(song.title).bold().lineLimit(2) }
            Text(song.displayArtist).font(.headline)
        }
        .padding(28).frame(width: 302, height: 376, alignment: .leading)
        .foregroundColor(.white)
        .background(LinearGradient(colors: [color, .black], startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 26))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                card
                ColorPicker("Card colour", selection: $color, supportsOpacity: false).padding()
                TextField("Add your own caption", text: $note, axis: .vertical).textFieldStyle(.roundedBorder).padding()
                Button("Share image") {
                    let renderer = ImageRenderer(content: card)
                    renderer.scale = 3
                    rendered = renderer.uiImage
                    sharing = rendered != nil
                }.buttonStyle(.borderedProminent)
            }.navigationTitle("Share studio")
            .toolbar { Button("Close") { dismiss() } }
            .sheet(isPresented: $sharing) { if let rendered { ShareActivitySheet(items: [rendered]) } }
        }
    }
}
