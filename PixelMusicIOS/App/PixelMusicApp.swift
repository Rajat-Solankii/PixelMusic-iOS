import SwiftUI

@main
struct PixelMusicApp: App {
    @StateObject private var store: LocalStore
    @StateObject private var player: AudioPlayerEngine
    @State private var pendingDeepLink: DeepLinkDestination? = nil

    init() {
        let localStore = LocalStore()
        _store = StateObject(wrappedValue: localStore)
        _player = StateObject(wrappedValue: AudioPlayerEngine(store: localStore))
    }

    var body: some Scene {
        WindowGroup {
            RootView(pendingDeepLink: $pendingDeepLink)
                .environmentObject(store)
                .environmentObject(player)
                .onOpenURL { url in
                    if let parsed = DeepLinkParser.parse(url) {
                        pendingDeepLink = parsed
                    }
                }
        }
    }
}
