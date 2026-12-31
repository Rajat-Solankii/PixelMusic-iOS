import SwiftUI

struct ReviewRules: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @AppStorage("keepLiked") private var keepLiked = true
    @AppStorage("keepPlaylists") private var keepPlaylists = true
    @AppStorage("unusedDays") private var days = 30
    @State private var approve = false
    @State private var error = ""

    private var candidates: [Track] {
        let since = Date().addingTimeInterval(-Double(days) * 86400)
        let recent = Set(store.listeningEvents.filter { $0.playedAt >= since }.map(\.trackId))
        let playlists = Set(store.playlists.flatMap(\.trackIds))
        return store.libraryTracks.filter { track in
            guard track.source == .online, track.id != player.currentTrack?.id,
                  !recent.contains(track.id), !(keepLiked && store.isFavorite(track.id)),
                  !(keepPlaylists && playlists.contains(track.id)),
                  let url = LocalDirectories.downloadedURL(forTrackId: track.id),
                  let time = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { return false }
            return time < since
        }
    }

    var body: some View {
        let files = candidates
        Form {
            Section("Review rules") {
                Stepper("Unused for \(days) days", value: $days, in: 7...180, step: 1)
                Toggle("Keep liked songs", isOn: $keepLiked)
                Toggle("Keep playlist tracks", isOn: $keepPlaylists)
            }
            Section("Matching downloads") {
                if files.isEmpty { Text("No matching downloads.") }
                ForEach(files) { song in Text(song.title) }
                if !files.isEmpty {
                    Button("Move \(files.count) to Trash", role: .destructive) { approve = true }
                }
                if !error.isEmpty { Text(error) }
            }
        }.navigationTitle("Cleanup rules")
        .confirmationDialog("Move these downloaded copies to Trash?", isPresented: $approve, titleVisibility: .visible) {
            Button("Move to Trash", role: .destructive) {
                do {
                    for track in files { try DownloadTrash.move(track) }
                } catch { self.error = error.localizedDescription }
                store.objectWillChange.send()
            }
        }
    }
}

enum DownloadTrash {
    static var directory: URL {
        LocalDirectories.url(for: .state).appendingPathComponent("DownloadTrash", isDirectory: true)
    }
    static func move(_ song: Track) throws {
        guard song.source == .online, let file = LocalDirectories.downloadedURL(forTrackId: song.id) else { return }
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        try manager.moveItem(at: file, to: directory.appendingPathComponent(file.lastPathComponent))
    }
}

struct DownloadTrashPage: View {
    @EnvironmentObject private var store: LocalStore
    @State private var urls: [URL] = []
    @State private var error = ""
    @State private var confirm = false
    private func refresh() {
        urls = ((try? FileManager.default.contentsOfDirectory(at: DownloadTrash.directory, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "m4a" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    var body: some View {
        List {
            Section {
                if urls.isEmpty { Text("Trash is empty.") }
                ForEach(urls, id: \.self) { file in
                    let track = store.libraryTracks.first { LocalDirectories.safeDownloadName(forTrackId: $0.id) == file.lastPathComponent }
                    VStack(alignment: .leading) {
                        Text(track?.title ?? file.lastPathComponent)
                        Button("Restore") {
                            do {
                                let to = LocalDirectories.url(for: .downloads).appendingPathComponent(file.lastPathComponent)
                                try FileManager.default.moveItem(at: file, to: to)
                                store.objectWillChange.send()
                                refresh()
                            } catch { self.error = error.localizedDescription }
                        }
                    }
                }
            } footer: { Text("Items still use storage until you empty Trash. Restoring never overwrites a newer download.") }
            Button("Empty Trash", role: .destructive) { confirm = true }.disabled(urls.isEmpty)
            if !error.isEmpty { Text(error) }
        }.navigationTitle("Download Trash").onAppear { refresh() }
        .confirmationDialog("Permanently delete all trashed downloads?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Delete permanently", role: .destructive) {
                do { for url in urls { try FileManager.default.removeItem(at: url) } }
                catch { self.error = error.localizedDescription }
                refresh()
            }
        }
    }
}
