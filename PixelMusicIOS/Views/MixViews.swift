import SwiftUI

struct MixComposer: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.pixelScheme) private var scheme
    @State private var mood = SmartMixMood.chill
    @State private var count = 20
    @State private var busy = false
    @State private var mix: [Track] = []
    @State private var saved = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Smart Mix", systemImage: "sparkles").font(.title2.bold())
            Text("Choose a mood for your library. Other favourites fill any gaps.")
                .font(.subheadline).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 132))], alignment: .leading) {
                ForEach(SmartMixMood.allCases) { option in
                    Button {
                        mood = option
                        mix = []
                    } label: {
                        Label(option.label, systemImage: option.systemImage)
                            .font(.subheadline.bold()).padding(10)
                            .foregroundColor(option == mood ? scheme.onPrimary : scheme.onSurface)
                            .background(option == mood ? scheme.primary : scheme.background, in: Capsule())
                    }.accessibilityAddTraits(option == mood ? .isSelected : [])
                }
            }
            Stepper("Up to \(count) tracks", value: $count, in: 5...50, step: 5)
                .onChange(of: count) { _ in mix = [] }
            HStack {
                Button("Play mix") {
                    busy = true
                    Task {
                        defer { busy = false }
                        mix = await SmartMixEngine.generateMix(mood: mood, targetCount: count,
                            includeDiscovery: false, library: store.libraryTracks, events: store.listeningEvents)
                        saved = false
                        if let first = mix.first { player.play(track: first, in: mix) }
                    }
                }.buttonStyle(.borderedProminent)
                if !mix.isEmpty {
                    Button(saved ? "Saved" : "Save \(mix.count) tracks") {
                        store.createPlaylist(name: mood.label + " mix", initialTrackIds: mix.map(\.id))
                        saved = true
                    }.disabled(saved)
                }
            }
        }.disabled(busy)
        .padding(18).background(scheme.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 24))
    }
}

struct DailyMixShelf: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine

    var body: some View {
        let mixes = SmartMixEngine.buildDailyMixes(from: store.listeningEvents, library: store.libraryTracks)
        if !mixes.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeaderView(title: "Daily mixes")
                ForEach(mixes) { mix in
                    Button {
                        if let first = mix.tracks.first { player.play(track: first, in: mix.tracks) }
                    } label: {
                        HStack {
                            Image(systemName: "play.circle.fill").font(.largeTitle)
                            VStack(alignment: .leading) {
                                Text(mix.title).bold()
                                Text(mix.subtitle).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(mix.tracks.count)").monospacedDigit()
                        }
                    }
                }
            }
        }
    }
}

struct FavoriteMixShelf: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine

    var body: some View {
        let tracks = store.favoriteTracks
        if !tracks.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeaderView(title: "Your mix")
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack {
                        ForEach(Array(tracks.prefix(16))) { track in
                            Button { player.play(track: track, in: tracks) } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Image(systemName: "heart.fill")
                                    Text(track.title).bold().lineLimit(2)
                                    Text(track.displayArtist).font(.caption).lineLimit(1)
                                }.frame(width: 135, height: 102, alignment: .leading)
                                    .padding().background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20))
                            }
                        }
                    }
                }
            }
        }
    }
}
