import SwiftUI
import SafariServices

enum MusicAccount: String, CaseIterable, Identifiable {
    case youtube = "YouTube Music", spotify = "Spotify", tidal = "TIDAL", deezer = "Deezer", qobuz = "Qobuz", apple = "Apple Music"
    var id: String { rawValue }
    var site: URL {
        switch self {
        case .youtube: return URL(string: "https://music.youtube.com")!
        case .spotify: return URL(string: "https://accounts.spotify.com")!
        case .tidal: return URL(string: "https://listen.tidal.com")!
        case .deezer: return URL(string: "https://www.deezer.com/login")!
        case .qobuz: return URL(string: "https://play.qobuz.com/login")!
        case .apple: return URL(string: "https://music.apple.com")!
        }
    }
}

struct AccountBrowser: UIViewControllerRepresentable {
    let account: MusicAccount
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: account.site)
    }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

struct ProviderPage: View {
    let account: MusicAccount
    @State private var browser = false
    var body: some View {
        Form {
            Section {
                Label(account.rawValue, systemImage: "person.crop.circle").font(.title.bold())
                Text(account.site.host ?? "").font(.subheadline).foregroundStyle(.secondary)
                Button("Open \(account.rawValue) in Safari") { browser = true }
            } footer: {
                Text("Website access only. Signing in here does not connect your account or sync playlists and playback with PixelMusic.")
            }
            NavigationLink("Import a playlist from Files") { PlaylistTransfer() }
        }.navigationTitle(account.rawValue)
        .sheet(isPresented: $browser) { AccountBrowser(account: account) }
    }
}

struct LosslessPage: View {
    @EnvironmentObject private var store: LocalStore
    @ObservedObject private var config = StreamingConfigStore.shared
    @State private var showAppleTokens = false

    var body: some View {
        List {
            Section("Streaming modules") {
                NavigationLink { ProviderOrderSheet() } label: {
                    Label("Provider priority order", systemImage: "arrow.up.arrow.down")
                }
                NavigationLink { MonochromeModuleView() } label: {
                    Label(config.monochromeEnabled ? "Monochrome FLAC (On)" : "Monochrome FLAC", systemImage: "waveform.badge.magnifyingglass")
                }
                NavigationLink { ArchiveTunePoolView() } label: {
                    Label("ArchiveTune Pool", systemImage: "cylinder.split.1x2")
                }
                NavigationLink { JioSaavnModuleView() } label: {
                    Label("JioSaavn AAC", systemImage: "bolt.horizontal.circle")
                }
                NavigationLink { InnerTubeXModuleView() } label: {
                    Label("InnerTube (YouTube Music)", systemImage: "play.rectangle.fill")
                }
                NavigationLink { AddonsSettingsView() } label: {
                    Label("HTTP Add-ons (\(config.installedAddons.count))", systemImage: "puzzlepiece.extension")
                }
                Button { showAppleTokens = true } label: {
                    Label(AppleMusicTokens.hasTokens ? "Apple Music tokens (Saved)" : "Apple Music tokens", systemImage: "key.fill")
                }
            }

            Section {
                let tracks = store.libraryTracks.filter { track in
                    guard let file = track.localFileName else { return false }
                    return ["flac", "alac", "wav", "aiff", "aif"].contains((file as NSString).pathExtension.lowercased())
                }
                NavigationLink("Local FLAC, ALAC, WAV and AIFF (\(tracks.count))") {
                    CollectionPage(title: "Local files", tracks: tracks)
                }
            } footer: { Text("Grouped by file extension. Actual resolution depends on the recording and audio output.") }
            Section("Provider websites") {
                ForEach([MusicAccount.tidal, .deezer, .qobuz, .apple]) { account in
                    NavigationLink(account.rawValue) { ProviderPage(account: account) }
                }
            }
        }
        .sheet(isPresented: $showAppleTokens) { AppleTokensDialog() }
    }
}
