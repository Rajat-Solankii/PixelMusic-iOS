import SwiftUI

struct LocalShow: Identifiable, Codable, Equatable {
    var id = UUID()
    let name: String
    let category: String
    let episodes: [String]

    func tracks(in library: [Track]) -> [Track] {
        let index = Dictionary(library.map { ($0.id, $0) }, uniquingKeysWith: { old, _ in old })
        return episodes.compactMap { index[$0] }
    }
}

struct PodcastHomePage: View {
    @EnvironmentObject private var store: LocalStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("podcastShows") private var data = Data()
    @State private var adding = false
    @State private var remove: LocalShow?
    private var shows: [LocalShow] { (try? JSONDecoder().decode([LocalShow].self, from: data)) ?? [] }
    private func save(_ items: [LocalShow]) {
        if let encoded = try? JSONEncoder().encode(items) { data = encoded }
    }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { adding = true } label: { Label("Add a show from Library", systemImage: "plus.circle.fill") }
                    NavigationLink("Search shows and episodes") { PodcastSearchPage(shows: shows) }
                } footer: {
                    Text("Organize episodes you imported from Files. Removing a show keeps its audio in Library.")
                }
                if !shows.isEmpty {
                    Section("Categories") {
                        ForEach(Set(shows.map(\.category)).sorted(), id: \.self) { category in
                            NavigationLink(category) {
                                List(shows.filter { $0.category == category }) { show in
                                    showLink(show)
                                }.navigationTitle(category)
                            }
                        }
                    }
                    Section("Your shows") {
                        ForEach(shows) { show in
                            showLink(show).swipeActions {
                                Button("Remove", role: .destructive) { remove = show }
                            }
                        }
                    }
                }
            }.navigationTitle("Podcasts")
            .toolbar { Button("Done") { dismiss() } }
            .sheet(isPresented: $adding) { NewShowPage { save(shows + [$0]) } }
            .alert("Remove show?", isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } }), presenting: remove) { show in
                Button("Remove", role: .destructive) { save(shows.filter { $0.id != show.id }) }
                Button("Cancel", role: .cancel) {}
            }
        }
    }
    private func showLink(_ show: LocalShow) -> some View {
        NavigationLink { CollectionPage(title: show.name, tracks: show.tracks(in: store.libraryTracks)) } label: {
            Label(show.name, systemImage: "mic.fill")
        }
    }
}

struct NewShowPage: View {
    var save: (LocalShow) -> Void
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: LocalStore
    @State private var title = ""
    @State private var category = ""
    @State private var selection: [String] = []
    @State private var query = ""
    var body: some View {
        NavigationStack {
            Form {
                TextField("Show title", text: $title)
                TextField("Category", text: $category)
                Section("Select episodes in play order") {
                    TextField("Filter files", text: $query)
                    let tracks = store.libraryTracks.filter { $0.source == .local && (query.isEmpty || $0.title.localizedCaseInsensitiveContains(query)) }
                    if tracks.isEmpty { Text("Import episodes in Library first.") }
                    ForEach(tracks) { episode in
                        Button {
                            if selection.contains(episode.id) { selection.removeAll { $0 == episode.id } }
                            else { selection.append(episode.id) }
                        } label: {
                            HStack {
                                Text(episode.title)
                                Spacer()
                                if let i = selection.firstIndex(of: episode.id) { Text("\(i + 1)").bold() }
                            }
                        }
                    }
                }
            }.navigationTitle("New show")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let group = category.trimmingCharacters(in: .whitespacesAndNewlines)
                        save(LocalShow(name: title, category: group.isEmpty ? "Other" : group, episodes: selection))
                        dismiss()
                    }.disabled(selection.isEmpty || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct PodcastSearchPage: View {
    let shows: [LocalShow]
    @State private var text = ""
    @EnvironmentObject private var store: LocalStore
    var body: some View {
        List {
            ForEach(shows) { show in
                let matches = show.tracks(in: store.libraryTracks).filter {
                    text.isEmpty || show.name.localizedCaseInsensitiveContains(text) || $0.title.localizedCaseInsensitiveContains(text)
                }
                if !matches.isEmpty { Section(show.name) { SongRows(tracks: matches) } }
            }
        }.navigationTitle("Search podcasts").searchable(text: $text)
    }
}
