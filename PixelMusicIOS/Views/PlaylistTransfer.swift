import SwiftUI
import UniformTypeIdentifiers

struct PlaylistExchange: Codable {
    struct Song: Codable {
        let title: String
        let artist: String
        let album: String
    }
    let name: String
    let songs: [Song]

    init(name: String, tracks: [Track]) {
        self.name = name
        songs = tracks.map { Song(title: $0.title, artist: $0.artist, album: $0.album) }
    }

    func matches(in library: [Track]) -> [Track] {
        let grouped = Dictionary(grouping: library, by: \.normalizedSignature)
        var seen = Set<String>()
        return songs.compactMap { item -> Track? in
            let key = Track(id: "", title: item.title, artist: item.artist, source: .local).normalizedSignature
            guard let items = grouped[key], let match = items.first(where: { $0.album == item.album }) ?? items.first,
                  seen.insert(match.id).inserted else { return nil }
            return match
        }
    }
}

struct PlaylistTransfer: View {
    @EnvironmentObject private var store: LocalStore
    @State private var importing = false
    @State private var exchange: PlaylistExchange?
    @State private var output: URL?
    @State private var message = ""
    var body: some View {
        Form {
            Section {
                Button("Choose playlist JSON") { importing = true }
                if let exchange {
                    let matches = exchange.matches(in: store.libraryTracks)
                    Text(exchange.name).bold()
                    Text("\(matches.count) of \(exchange.songs.count) songs matched")
                    Button("Create playlist") {
                        store.createPlaylist(name: exchange.name, initialTrackIds: matches.map(\.id))
                        self.exchange = nil
                        message = "Saved in Library."
                    }.disabled(matches.isEmpty)
                }
            } header: { Text("Import") } footer: { Text("Choose a PixelMusic iOS playlist export. Only tracks already in your library are matched.") }
            Section("Export titles, artists and albums") {
                if store.playlists.isEmpty { Text("Create a playlist in Library first.") }
                ForEach(store.playlists) { playlist in
                    Button(playlist.name) {
                        do {
                            let file = FileManager.default.temporaryDirectory.appendingPathComponent("Playlist-\(playlist.id).json")
                            let value = PlaylistExchange(name: playlist.name, tracks: store.tracks(for: playlist))
                            try JSONEncoder().encode(value).write(to: file, options: .atomic)
                            output = file
                            message = ""
                        } catch { output = nil; message = error.localizedDescription }
                    }
                }
                if let output { ShareLink("Share playlist JSON", item: output) }
            }
            if !message.isEmpty { Text(message) }
        }.navigationTitle("Playlist transfer")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 5_000_000 else { throw CocoaError(.fileReadTooLarge) }
                let value = try JSONDecoder().decode(PlaylistExchange.self, from: Data(contentsOf: url))
                guard !value.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw CocoaError(.fileReadCorruptFile) }
                exchange = value
                message = ""
            } catch { exchange = nil; message = error.localizedDescription }
        }
    }
}
