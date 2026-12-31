import SwiftUI

enum ListeningRank: String, CaseIterable, Identifiable {
    case songs = "Songs", artists = "Artists", albums = "Albums"
    var id: String { rawValue }
}

struct ListeningGroup: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let events: [ListeningEvent]
    var minutes: Int { Int(events.reduce(0) { $0 + $1.listenedSeconds } / 60) }

    static func rank(_ history: [ListeningEvent], by kind: ListeningRank) -> [Self] {
        let groups = Dictionary(grouping: history) { event -> String in
            switch kind {
            case .songs: return event.trackId
            case .artists: return event.artist.lowercased()
            case .albums: return event.artist.lowercased() + "\u{1f}" + event.album.lowercased()
            }
        }
        return groups.compactMap { key, events -> Self? in
            guard let first = events.first else { return nil }
            let name = kind == .artists ? first.artist : (kind == .songs ? first.title : first.album)
            return Self(id: key, title: name.isEmpty ? "Unknown" : name,
                        subtitle: kind == .artists ? "" : first.artist, events: events)
        }.sorted { $0.events.count == $1.events.count ? $0.id < $1.id : $0.events.count > $1.events.count }
    }

    static func tracks(_ events: [ListeningEvent], from library: [Track]) -> [Track] {
        let lookup = Dictionary(library.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var seen = Set<String>()
        return events.sorted { $0.playedAt > $1.playedAt }.compactMap {
            seen.insert($0.trackId).inserted ? lookup[$0.trackId] : nil
        }
    }
}

struct ListeningInsights: View {
    @EnvironmentObject private var store: LocalStore
    @State private var days = 30
    private var events: [ListeningEvent] {
        guard days > 0, let start = Calendar.current.date(byAdding: .day, value: -days, to: Date()) else { return store.listeningEvents }
        return store.listeningEvents.filter { $0.playedAt >= start }
    }

    var body: some View {
        let data = WrappedEngine.compute(events: events, kind: .allTime)
        List {
            Picker("Period", selection: $days) {
                Text("7 days").tag(7)
                Text("30 days").tag(30)
                Text("Year").tag(365)
                Text("All").tag(0)
            }.pickerStyle(.segmented)
            if events.isEmpty {
                Text("Play a song for at least eight seconds and switch tracks to start your history.")
            } else {
                Section("Listening insights") {
                    LabeledContent("Minutes", value: "\(data.totalMinutes)")
                    LabeledContent("Songs", value: "\(data.uniqueSongs)")
                    LabeledContent("Active days", value: "\(data.activeDays)")
                    LabeledContent("Longest streak", value: "\(data.longestStreakDays) days")
                    LabeledContent("Peak hour", value: data.peakHourFormatted)
                    LabeledContent("Busiest day", value: data.loudestWeekday)
                }
                Section("Most listened") {
                    ForEach(ListeningRank.allCases) { kind in
                        NavigationLink(kind.rawValue) { MostListenedView(events: events, kind: kind) }
                    }
                }
                NavigationLink("Recently played") {
                    CollectionPage(title: "Recently played", tracks: ListeningGroup.tracks(events, from: store.libraryTracks))
                }
            }
        }.navigationTitle("Listening insights")
    }
}

struct MostListenedView: View {
    let events: [ListeningEvent]
    let kind: ListeningRank
    @EnvironmentObject private var store: LocalStore
    var body: some View {
        List(ListeningGroup.rank(events, by: kind)) { group in
            NavigationLink {
                CollectionPage(title: group.title, tracks: ListeningGroup.tracks(group.events, from: store.libraryTracks))
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(group.title).bold()
                    if !group.subtitle.isEmpty { Text(group.subtitle) }
                    Text("\(group.events.count) plays · \(group.minutes) min").font(.caption).foregroundStyle(.secondary)
                }
            }
        }.navigationTitle("Top " + kind.rawValue.lowercased())
    }
}

struct CollectionPage: View {
    let title: String
    let tracks: [Track]
    var body: some View {
        Group {
            if tracks.isEmpty {
                Text("No matching tracks in your library.").foregroundStyle(.secondary).navigationTitle(title)
            } else {
                TrackCollectionDetailView(title: title, subtitle: "\(tracks.count) songs",
                    artworkURL: tracks.first?.resolvedArtworkURL(), tracks: tracks)
            }
        }.toolbar(.visible, for: .navigationBar)
    }
}

struct ArtistPage: View {
    let artist: ArtistGroup
    var body: some View {
        List {
            ArtworkView(url: artist.artworkURL, cornerRadius: 32).frame(height: 224).listRowBackground(Color.clear)
            NavigationLink("All songs (\(artist.tracks.count))") { CollectionPage(title: artist.name, tracks: artist.tracks) }
            NavigationLink("Albums and singles") {
                let albums = Dictionary(grouping: artist.tracks, by: \.displayAlbum)
                List(albums.keys.sorted(), id: \.self) { album in
                    NavigationLink { CollectionPage(title: album, tracks: albums[album] ?? []) } label: {
                        Label(album, systemImage: "square.stack")
                    }
                }.navigationTitle("Albums and singles")
            }
            Section("Songs") { SongRows(tracks: artist.tracks) }
            Color.clear.frame(height: 120).listRowBackground(Color.clear)
        }.navigationTitle(artist.name).toolbar(.visible, for: .navigationBar)
    }
}

struct SongRows: View {
    let tracks: [Track]
    @EnvironmentObject private var player: AudioPlayerEngine
    var body: some View {
        ForEach(tracks) { track in
            TrackRowView(track: track, isCurrent: player.currentTrack?.id == track.id, isPlaying: player.isPlaying) {
                player.play(track: track, in: tracks)
            }.listRowInsets(EdgeInsets()).listRowSeparator(.hidden)
        }
    }
}

struct HomeCollections: View {
    let picks: [Track]
    @EnvironmentObject private var store: LocalStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                NavigationLink("Recently played") { CollectionPage(title: "Recently played", tracks: store.recentlyPlayedTracks) }
                NavigationLink("All quick picks") { CollectionPage(title: "Quick picks", tracks: picks) }
                NavigationLink("Smart Mix") {
                    ScrollView { MixComposer().padding() }.navigationTitle("Smart Mix")
                }.disabled(store.libraryTracks.isEmpty)
                NavigationLink("Daily mixes") {
                    let bundles = SmartMixEngine.buildDailyMixes(from: store.listeningEvents, library: store.libraryTracks)
                    List {
                        if bundles.isEmpty { Text("Your mixes appear after you listen to music in your library.") }
                        ForEach(bundles) { mix in
                            NavigationLink(mix.title + " · " + mix.subtitle) {
                                CollectionPage(title: mix.title, tracks: mix.tracks)
                            }
                        }
                    }.navigationTitle("Daily mixes")
                }
                NavigationLink("Listening insights") { ListeningInsights() }
                NavigationLink("Customize Home") { HomeEditor() }
            }.navigationTitle("Your music")
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}
