import SwiftUI
import NaturalLanguage

struct PlaylistMatch: Identifiable {
    var id: String { track.id }
    let track: Track
    let reasons: [String]
    let score: Int

    static func find(prompt: String, library: [Track], liked: Set<String>, useRelatedWords: Bool) -> [Self] {
        let excluded: Set<String> = ["my", "the", "a", "and", "with", "for", "some", "make", "of", "by", "me", "songs", "music", "playlist", "tracks"]
        let words = Set(prompt.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty && !excluded.contains($0) }.prefix(24))
        let model = useRelatedWords ? NLEmbedding.wordEmbedding(for: .english) : nil
        var related = Set<String>()
        if let model {
            for word in words where model.contains(word) {
                related.formUnion(model.neighbors(for: word, maximumCount: 4).map { $0.0 })
            }
        }
        related.subtract(words)
        var matches: [Self] = []
        for track in library {
            if Task.isCancelled { break }
            let text = [track.title, track.artist, track.album, track.year ?? ""].joined(separator: " ").lowercased()
            let tokens = Set(text.components(separatedBy: CharacterSet.alphanumerics.inverted))
            let direct = words.intersection(tokens)
            let similar = related.intersection(tokens)
            var why: [String] = []
            if !direct.isEmpty { why.append("Matched " + direct.sorted().joined(separator: ", ")) }
            if !similar.isEmpty { why.append("Related words: " + similar.sorted().joined(separator: ", ")) }
            let favorite = liked.contains(track.id) && !words.isDisjoint(with: ["liked", "favorites", "favourites"])
            if favorite { why.append("In your liked songs") }
            guard !why.isEmpty else { continue }
            matches.append(Self(track: track, reasons: why, score: direct.count * 4 + similar.count + (favorite ? 4 : 0)))
        }
        return matches.sorted { $0.score == $1.score ? $0.id < $1.id : $0.score > $1.score }
    }
}

struct PlaylistBuilder: View {
    @EnvironmentObject private var store: LocalStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("semanticSearch") private var semantic = true
    @State private var request = ""
    @State private var name = ""
    @State private var results: [PlaylistMatch] = []
    @State private var chosen = Set<String>()
    @State private var running = false
    @State private var didSearch = false
    @State private var job: Task<Void, Never>?
    @State private var limit = 25

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Artist, title, year or liked songs", text: $request, axis: .vertical)
                    Stepper("Up to \(limit) tracks", value: $limit, in: 5...100, step: 5)
                    Toggle("Include related English words", isOn: $semantic)
                    Button("Find songs") { build() }.disabled(running || request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } footer: { Text("Matches your library on this device. Related words use the system language model when available.") }
                if running { ProgressView("Matching your library…") }
                if didSearch && !running && results.isEmpty { Text("No matches. Try an artist or album in your library.") }
                if !results.isEmpty {
                    TextField("Playlist name", text: $name)
                    ForEach(results) { result in
                        DisclosureGroup {
                            Text(result.reasons.joined(separator: "\n")).font(.footnote)
                        } label: {
                            Button {
                                if chosen.contains(result.id) { chosen.remove(result.id) } else { chosen.insert(result.id) }
                            } label: {
                                Label(result.track.title + " · " + result.track.displayArtist,
                                      systemImage: chosen.contains(result.id) ? "checkmark.circle.fill" : "circle")
                            }.buttonStyle(.borderless)
                        }
                    }
                }
            }
            .navigationTitle("Playlist builder")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save \(chosen.count)") {
                        let ids = results.map(\.id).filter { chosen.contains($0) }
                        store.createPlaylist(name: name, initialTrackIds: ids)
                        dismiss()
                    }.disabled(running || chosen.isEmpty || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }.onDisappear { job?.cancel() }
        }
    }

    private func build() {
        let prompt = request, library = store.libraryTracks, liked = store.favoriteIds, expand = semantic
        running = true
        results = []
        chosen = []
        job = Task {
            let found = await Task.detached(priority: .userInitiated) {
                PlaylistMatch.find(prompt: prompt, library: library, liked: liked, useRelatedWords: expand)
            }.value
            guard !Task.isCancelled else { return }
            results = Array(found.prefix(limit))
            chosen = Set(results.map(\.id))
            name = prompt
            running = false
            didSearch = true
        }
    }
}
