import SwiftUI

struct SetupFlow: View {
    @EnvironmentObject private var store: LocalStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("setupFinished") private var finished = false
    @AppStorage("compactRows") private var compact = false
    @State private var importing = false
    @State private var result = ""
    var body: some View {
        List {
            Section {
                Image(systemName: "waveform.circle.fill").font(.system(size: 72)).foregroundStyle(.tint)
                Text("Make PixelMusic yours").font(.title.bold())
                Text("Pick a look and bring your music with you. You can change these choices later in Settings.")
            }.listRowSeparator(.hidden)
            Section("Appearance") {
                NavigationLink("Colour palette") { PreferenceDetail(page: .palette) }
                NavigationLink("Navigation style") { PreferenceDetail(page: .bar) }
                Toggle("Compact library", isOn: $compact)
            }
            Section("Library") {
                Button("Import audio from Files") { importing = true }
                if !result.isEmpty { Text(result) }
                NavigationLink("Restore a backup") { LibraryTools() }
            }
            Button("Finish setup") { finished = true; dismiss() }.buttonStyle(.borderedProminent)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: LocalImportService.supportedTypes, allowsMultipleSelection: true) { response in
            switch response {
            case .success(let files):
                Task {
                    let tracks = await LocalImportService.importFiles(from: files)
                    store.upsertTracks(tracks)
                    result = "Imported \(tracks.count) of \(files.count) files."
                }
            case .failure(let error): result = error.localizedDescription
            }
        }
    }
}

struct StoragePage: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @State private var confirm = false
    @State private var downloaded: Int64 = 0
    @State private var imported: Int64 = 0
    @State private var selected: Track?
    @State private var failure = ""
    private func measure() {
        Task {
            let sizes = await Task.detached(priority: .utility) {
                (LocalDirectories.folderSizeBytes(.downloads), LocalDirectories.folderSizeBytes(.music))
            }.value
            downloaded = sizes.0
            imported = sizes.1
        }
    }
    var body: some View {
        List {
            Section {
                LabeledContent("Imported audio", value: ByteCountFormatter.string(fromByteCount: imported, countStyle: .file))
                LabeledContent("Downloads", value: ByteCountFormatter.string(fromByteCount: downloaded, countStyle: .file))
                NavigationLink("Cleanup rules") { ReviewRules() }
                NavigationLink("Download Trash") { DownloadTrashPage() }
                NavigationLink("Review duplicates") { LibraryTools() }
                NavigationLink("Browse downloads") { PreferenceDetail(page: .downloads) }
            }
            Section("Move downloaded copies to Trash") {
                ForEach(store.libraryTracks.filter { $0.source == .online && $0.isDownloadedOrLocal }) { song in
                    Button(song.title, role: .destructive) { selected = song; confirm = true }
                        .disabled(song.id == player.currentTrack?.id)
                }
                Button("Move all downloads to Trash", role: .destructive) { selected = nil; confirm = true }
                    .disabled(downloaded == 0 || player.currentTrack?.isDownloadedOrLocal == true)
                if !failure.isEmpty { Text(failure) }
            }
        }
        .onAppear { measure() }
        .confirmationDialog("Move downloaded audio to Trash? Imported files will stay.", isPresented: $confirm, titleVisibility: .visible) {
            Button("Move to Trash", role: .destructive) {
                failure = ""
                do {
                    let songs = selected.map { [$0] } ?? store.libraryTracks.filter { $0.source == .online && $0.isDownloadedOrLocal }
                    for song in songs where song.id != player.currentTrack?.id { try DownloadTrash.move(song) }
                } catch { failure = error.localizedDescription }
                store.objectWillChange.send()
                measure()
            }
        }
    }
}

enum ArtistRules {
    static func names(_ input: String, punctuation: String, words: String, excluded: String) -> [String] {
        let ignored = Set(excluded.split(separator: "\n").map { $0.lowercased() })
        var value = input
        for word in words.split(separator: "\n") {
            value = value.replacingOccurrences(of: " \(word) ", with: "\n", options: .caseInsensitive)
        }
        let parts = value.components(separatedBy: CharacterSet(charactersIn: punctuation + "\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        var seen = Set<String>()
        return parts.filter { !$0.isEmpty && !ignored.contains($0.lowercased()) && seen.insert($0.lowercased()).inserted }
    }
}

struct ArtistRulesPage: View {
    @AppStorage("splitArtists") private var split = false
    @AppStorage("punctuation") private var punctuation = ",;&"
    @AppStorage("artistWords") private var words = "feat.\nft."
    @AppStorage("ignoredArtists") private var ignored = ""
    @State private var sample = "Mira, Jo feat. Kai"
    var body: some View {
        Form {
            Toggle("Split artist credits", isOn: $split)
            if split {
                editor("Delimiter characters", $punctuation, "Each character acts as a separator.")
                editor("Word delimiters", $words, "Enter one word per line. Words must have spaces on both sides.")
                editor("Filtered names", $ignored, "Enter one complete artist name per line to hide it from the Artists tab.")
                Section("Preview") {
                    TextField("Artist credit", text: $sample)
                    Text(ArtistRules.names(sample, punctuation: punctuation, words: words, excluded: ignored).joined(separator: " · "))
                }
            }
        }
    }
    private func editor(_ title: String, _ text: Binding<String>, _ hint: String) -> some View {
        NavigationLink(title) {
            Form {
                Text(hint)
                TextEditor(text: text).frame(minHeight: 130).autocorrectionDisabled().textInputAutocapitalization(.never)
            }.navigationTitle(title)
        }
    }
}
