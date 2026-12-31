import SwiftUI
import AVFoundation

@MainActor
final class LocalDeck: ObservableObject {
    @Published var song: Track?
    @Published var playing = false
    @Published var rate: Float = 1
    @Published var error = ""
    private var audio: AVAudioPlayer?
    var volume: Float = 1 { didSet { audio?.volume = volume } }

    func load(_ track: Track) {
        stop()
        song = nil
        audio = nil
        error = ""
        guard let url = track.resolvedPlaybackURL(quality: .veryHigh), url.isFileURL else { error = "File unavailable."; return }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.enableRate = true
            player.rate = rate
            player.volume = volume
            player.numberOfLoops = -1
            guard player.prepareToPlay() else { error = "Cannot open this file."; return }
            audio = player
            song = track
        } catch { self.error = error.localizedDescription }
    }

    func setRate(_ speed: Float) { rate = speed; audio?.rate = speed }
    func toggle() {
        guard let audio else { return }
        if playing { audio.pause(); playing = false } else { playing = audio.play() }
    }
    func stop() { audio?.stop(); playing = false }
}

struct DeckMixer: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @StateObject private var a = LocalDeck()
    @StateObject private var b = LocalDeck()
    @State private var blend: Float = 0.5
    @State private var picker: Int?
    @State private var search = ""
    private var files: [Track] {
        store.libraryTracks.filter { $0.source == .local && $0.isDownloadedOrLocal &&
            (search.isEmpty || ($0.title + " " + $0.artist).localizedCaseInsensitiveContains(search)) }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 26) {
                    Text("Mix two imported audio files. Each deck loops until paused.").font(.subheadline)
                    HStack(alignment: .top, spacing: 14) { deck(a, 0); deck(b, 1) }
                    HStack { Text("A"); Slider(value: $blend, in: 0...1).accessibilityLabel("Crossfader"); Text("B") }
                    Button("Centre mix") { blend = 0.5 }
                }.padding()
            }.navigationTitle("DJ Space")
            .toolbar { Button("Done") { dismiss() } }
            .sheet(isPresented: Binding(get: { picker != nil }, set: { if !$0 { picker = nil } })) {
                NavigationStack {
                    List {
                        if files.isEmpty { Text("No matching audio. Import files in Library.") }
                        ForEach(files) { track in
                            Button(track.title + " · " + track.displayArtist) {
                                (picker == 0 ? a : b).load(track)
                                picker = nil
                            }
                        }
                    }.searchable(text: $search).navigationTitle("Choose a file")
                    .toolbar { Button("Cancel") { picker = nil } }
                }
            }
        }
        .onAppear { applyBlend() }
        .onChange(of: blend) { _ in applyBlend() }
        .onChange(of: phase) { if $0 != .active { a.stop(); b.stop() } }
        .onDisappear { a.stop(); b.stop() }
    }
    private func applyBlend() {
        a.volume = cos(blend * .pi / 2)
        b.volume = sin(blend * .pi / 2)
    }
    private func deck(_ deck: LocalDeck, _ index: Int) -> some View {
        VStack(spacing: 12) {
            Text(index == 0 ? "Deck A" : "Deck B").font(.headline)
            ArtworkView(url: deck.song?.resolvedArtworkURL(), cornerRadius: 80).frame(width: 110, height: 110).clipShape(Circle())
            Button(deck.song?.title ?? "Choose file") { search = ""; picker = index }.lineLimit(2).frame(height: 52)
            if !deck.error.isEmpty { Text(deck.error).font(.caption) }
            Button(deck.playing ? "Pause" : "Play") {
                if player.isPlaying { player.pause() }
                deck.toggle()
            }.buttonStyle(.borderedProminent).disabled(deck.song == nil)
            Text(String(format: "%.2f×", deck.rate)).monospacedDigit()
            Slider(value: Binding(get: { deck.rate }, set: { deck.setRate($0) }), in: 0.5...1.5, step: 0.01)
                .accessibilityLabel("Playback speed")
        }.padding(10).frame(maxWidth: .infinity).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 22))
    }
}
