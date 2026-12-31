import XCTest
import SwiftUI
@testable import PixelMusicIOS

final class ScreenPresentationTests: XCTestCase {
    @MainActor
    func testSettingsPagesLayOutAtPhoneWidth() async {
        let store = LocalStore()
        let player = AudioPlayerEngine(store: store)
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            XCTFail("The simulator did not provide a window scene.")
            return
        }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 375, height: 812)
        window.isHidden = false
        defer { window.isHidden = true; window.rootViewController = nil }
        for page in PreferencePage.allCases {
            let ready = expectation(description: page.rawValue)
            ready.assertForOverFulfill = false
            let screen = NavigationStack {
                PreferenceDetail(page: page).onAppear { ready.fulfill() }
            }.environmentObject(store).environmentObject(player)
            let host = UIHostingController(rootView: screen)
            window.rootViewController = host
            host.view.layoutIfNeeded()
            await fulfillment(of: [ready], timeout: 3)
            XCTAssertTrue(host.view.window === window, page.rawValue)
            XCTAssertGreaterThan(host.view.bounds.height, 0, page.rawValue)
            XCTAssertFalse(host.view.subviews.isEmpty, page.rawValue)
            window.rootViewController = nil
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
