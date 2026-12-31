import XCTest
@testable import PixelMusicIOS

final class PixelMusicCoreTests: XCTestCase {

    func testDeepLinkParserHandlesWrappedAndListen() {
        XCTAssertEqual(DeepLinkParser.parse(URL(string: "https://pixelmusic.me/wrapped")!), .wrapped)
        XCTAssertEqual(DeepLinkParser.parse(URL(string: "https://www.pixelmusic.me/wrapped/")!), .wrapped)
        XCTAssertEqual(DeepLinkParser.parse(URL(string: "pixelmusic://wrapped")!), .wrapped)
        XCTAssertEqual(DeepLinkParser.parse(URL(string: "https://www.pixelmusic.me/listen?v=abc123")!), .listen(id: "abc123"))
        XCTAssertNil(DeepLinkParser.parse(URL(string: "https://evil.example/wrapped")!))
        XCTAssertNil(DeepLinkParser.parse(URL(string: "http://pixelmusic.me/wrapped")!))
    }

    func testHTMLUnescapeAndArtworkUpgrade() {
        XCTAssertEqual(SaavnService.unescapeHTML("Don&apos;t &amp; &#039;Stop&#039;"), "Don't & 'Stop'")
        XCTAssertEqual(
            SaavnService.upgradeArtworkURL("http://c.saavncdn.com/123/art-150x150.jpg"),
            "https://c.saavncdn.com/123/art-500x500.jpg"
        )
    }

    func testQualityURLBuilderRewritesBitrates() {
        let urls = SaavnService.buildQualityURLs(fromDecrypted: "http://aac.saavncdn.com/song_96.mp4")
        XCTAssertEqual(urls["96kbps"], "https://aac.saavncdn.com/song_96.mp4")
        XCTAssertEqual(urls["160kbps"], "https://aac.saavncdn.com/song_160.mp4")
        XCTAssertEqual(urls["320kbps"], "https://aac.saavncdn.com/song_320.mp4")
    }

    func testLRCAndTTMLParsing() {
        let lrc = "[00:05.50]Hello world\n[00:12.00]Second line"
        let parsedLRC = LyricsService.parseLRC(lrc)
        XCTAssertEqual(parsedLRC.count, 2)
        XCTAssertEqual(parsedLRC[0].text, "Hello world")
        XCTAssertEqual(parsedLRC[0].timeSeconds ?? 0, 5.5, accuracy: 0.01)

        let ttml = """
        <tt><body><div>
          <p begin="00:00:02.000">First line</p>
          <p begin="00:00:06.500"><span>Second</span> line</p>
        </div></body></tt>
        """
        let parsedTTML = LyricsService.parseTTML(ttml)
        XCTAssertNotNil(parsedTTML)
        XCTAssertTrue(parsedTTML?.isSynced == true)
        XCTAssertEqual(parsedTTML?.lines.count, 2)
        XCTAssertEqual(parsedTTML?.lines[1].text, "Second line")
        XCTAssertTrue(LyricsService.isValidISRC("USRC17607839"))
        XCTAssertFalse(LyricsService.isValidISRC("../bad"))
    }

    func testWrappedEngineAggregatesPlaysAndStreak() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let yesterday = cal.date(byAdding: .day, value: -1, to: today)!
        let events = [
            ListeningEvent(trackId: "a", title: "Song A", artist: "Artist 1", album: "Alb", artworkURL: nil, playedAt: today, listenedSeconds: 180),
            ListeningEvent(trackId: "a", title: "Song A", artist: "Artist 1", album: "Alb", artworkURL: nil, playedAt: yesterday, listenedSeconds: 180),
            ListeningEvent(trackId: "b", title: "Song B", artist: "Artist 2", album: "Alb2", artworkURL: nil, playedAt: today, listenedSeconds: 120)
        ]
        let stats = WrappedEngine.compute(events: events, kind: .allTime, now: today)
        XCTAssertEqual(stats.totalPlays, 3)
        XCTAssertEqual(stats.totalMinutes, 8)
        XCTAssertEqual(stats.activeDays, 2)
        XCTAssertEqual(stats.longestStreakDays, 2)
        XCTAssertEqual(stats.topSongs.first?.id, "a")
    }
}

final class LibraryRegressionTests: XCTestCase {
    func testEmptyWrapped() {
        let recap = WrappedEngine.compute(events: [], kind: .allTime)
        XCTAssertEqual(recap.totalSessions, 0)
        XCTAssertEqual(recap.totalMinutes, 0)
        XCTAssertFalse(recap.availableCards.contains(.topSong))
    }

    func testLibraryMixOnlyUsesLibraryAndDeduplicates() async {
        let tracks = [
            Track(id: "1", title: "Chill", artist: "Test", source: .local),
            Track(id: "2", title: "CHILL!", artist: "Test", source: .local),
            Track(id: "3", title: "Other", artist: "Test", source: .local)
        ]
        let result = await SmartMixEngine.generateMix(mood: .chill, targetCount: 10,
            includeDiscovery: false, library: tracks, events: [])
        XCTAssertEqual(result.count, 2)
        XCTAssertTrue(result.allSatisfy { tracks.contains($0) })
        XCTAssertEqual(BackupService.findDuplicates(in: tracks).count, 1)
    }

    func testPresetSizesAndLocalPaths() {
        XCTAssertTrue(EqualizerPreset.all.allSatisfy { $0.gains.count == 10 })
        XCTAssertNil(LocalDirectories.fileURL(in: .music, fileName: ".."))
        XCTAssertNil(LocalDirectories.fileURL(in: .music, fileName: "../state.json"))
    }
}

final class ScreenDataTests: XCTestCase {
    func testAlbumRankingsKeepArtistsSeparate() {
        let history = ["A", "B", "A"].map {
            ListeningEvent(trackId: $0, title: "Test", artist: $0, album: "Live", artworkURL: nil, listenedSeconds: 60)
        }
        let groups = ListeningGroup.rank(history, by: .albums)
        XCTAssertEqual(groups.map(\.minutes), [2, 1])
        XCTAssertEqual(groups.first?.subtitle, "A")
        let library = [Track(id: "A", title: "Test", artist: "A", source: .local)]
        XCTAssertEqual(ListeningGroup.tracks(history, from: library), library)
    }

    func testArtistSplitting() {
        XCTAssertEqual(ArtistRules.names("Alex, Alex feat. Sam & Lee", punctuation: ",&", words: "feat.", excluded: "lee"), ["Alex", "Sam"])
    }

    func testShowSequenceSurvivesMissingFiles() {
        let show = LocalShow(name: "My show", category: "Talk", episodes: ["2", "3", "1"])
        let files = ["1", "2"].map { Track(id: $0, title: $0, artist: "Test", source: .local) }
        XCTAssertEqual(show.tracks(in: files).map(\.id), ["2", "1"])
    }
}

final class ShortcutAndTransferTests: XCTestCase {
    func testWidgetRoutes() {
        for tab in [AppTab.search, .explore, .library] {
            XCTAssertEqual(DeepLinkParser.parse(URL(string: "pixelmusic://" + tab.rawValue)!), .tab(tab))
        }
        XCTAssertNil(DeepLinkParser.parse(URL(string: "https://example.com/library")!))
    }

    func testTabOrderPreservesAllTabs() {
        let result = LibraryCategory.ordered("offline,unknown,offline,songs")
        XCTAssertEqual(result.first, .offline)
        XCTAssertEqual(result.count, LibraryCategory.allCases.count)
        XCTAssertEqual(Set(result), Set(LibraryCategory.allCases))
    }

    func testTransferOmitsFileLocationsAndMatchesByAlbum() throws {
        let one = Track(id: "a", title: "Test", artist: "Example", album: "A", source: .local)
        let two = Track(id: "b", title: "Test", artist: "Example", album: "B", localFileName: "private.wav", source: .local)
        let data = try JSONEncoder().encode(PlaylistExchange(name: "Demo", tracks: [two, two]))
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("private.wav"))
        let restored = try JSONDecoder().decode(PlaylistExchange.self, from: data)
        XCTAssertEqual(restored.matches(in: [one, two]), [two])
    }
}
