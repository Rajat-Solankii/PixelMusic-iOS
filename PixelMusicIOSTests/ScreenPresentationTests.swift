import XCTest
import SwiftUI
@testable import PixelMusicIOS

final class ScreenPresentationTests: XCTestCase {
    @MainActor
    func testSettingsPagesLayOutAtPhoneWidth() async {
        let store = LocalStore()
        let player = AudioPlayerEngine(store: store)
        for page in PreferencePage.allCases {
            autoreleasepool {
                let screen = NavigationStack { PreferenceDetail(page: page) }
                    .environmentObject(store).environmentObject(player)
                let host = UIHostingController(rootView: screen)
                host.view.frame = CGRect(x: 0, y: 0, width: 375, height: 812)
                host.view.setNeedsLayout()
                host.view.layoutIfNeeded()
                XCTAssertFalse(host.view.subviews.isEmpty, page.rawValue)
            }
        }
    }

    func testBackupSectionsExcludeHistoryAndQueues() {
        let event = ListeningEvent(trackId: "track", title: "Test", artist: "A", album: "B", artworkURL: nil, listenedSeconds: 20)
        let manifest = PixelMusicBackupManifest(schemaVersion: 1, exportedAt: Date(), appName: "PixelMusic-iOS",
            libraryTracks: [], playlists: [], favoriteIds: ["track"], listeningEvents: [event],
            queueHistory: [], preferences: UserPreferences())
        let selected = manifest.including(BackupSelection(history: false, queues: false))
        XCTAssertEqual(selected.favoriteIds, ["track"])
        XCTAssertTrue(selected.listeningEvents.isEmpty)
    }
}

final class PlaylistMatchingTests: XCTestCase {
    func testExactMatchAndReason() {
        let tracks = ["Snow", "Rain"].map { Track(id: $0, title: $0, artist: "Group", source: .local) }
        let result = PlaylistMatch.find(prompt: "my rain songs", library: tracks, liked: [], useRelatedWords: false)
        XCTAssertEqual(result.map(\.id), ["Rain"])
        XCTAssertEqual(result.first?.reasons, ["Matched rain"])
        let liked = PlaylistMatch.find(prompt: "liked", library: tracks, liked: ["Snow"], useRelatedWords: false)
        XCTAssertEqual(liked.map(\.id), ["Snow"])
    }
}
