import XCTest
@testable import PixelMusicIOS

final class Wave1ParityTests: XCTestCase {
    override func setUp() {
        super.setUp()
        AddonHealthTracker.reset()
    }

    func testHealthTrackerCooldownAndRecovery() {
        let key = "mono:https://example.test"
        XCTAssertTrue(AddonHealthTracker.isAvailable(key, nowMs: 1_000))
        AddonHealthTracker.recordFailure(key, reason: "timeout", nowMs: 1_000)
        XCTAssertFalse(AddonHealthTracker.isAvailable(key, nowMs: 5_000))
        XCTAssertTrue(AddonHealthTracker.isAvailable(key, nowMs: 20_000))
        AddonHealthTracker.recordSuccess(key, latencyMs: 120)
        XCTAssertEqual(AddonHealthTracker.stateOf(key).failures, 0)
        XCTAssertEqual(AddonHealthTracker.stateOf(key).avgLatencyMs, 120)
    }

    func testTrackMatcherRanksExactAndStrictMatches() {
        let candidates = [
            AddonTrackCandidate(id: "1", title: "Random Song", artists: ["Nobody"], durationMs: 240_000),
            AddonTrackCandidate(id: "2", title: "Blinding Lights (Official Audio)", artists: ["The Weeknd"], durationMs: 200_000, isrc: "USUG11904206", isHiRes: true)
        ]
        let ranked = AddonTrackMatcher.rankCandidates(
            wantedTitle: "Blinding Lights",
            wantedArtists: ["The Weeknd"],
            wantedDurationMs: 200_000,
            wantedIsrc: "USUG11904206",
            candidates: candidates,
            strictMatch: true
        )
        XCTAssertEqual(ranked.first?.candidate.id, "2")
    }

    func testMonochromeManifestParsingDirectAndBase64() {
        let directJSON = """
        {"data":{"OriginalTrackUrl":"https://cdn.example.test/song.flac","bitDepth":24,"sampleRate":96000}}
        """.data(using: .utf8)!
        let direct = MonochromeInstancePool.parseHifiTrackManifest(data: directJSON)
        XCTAssertEqual(direct?.url.absoluteString, "https://cdn.example.test/song.flac")
        XCTAssertEqual(direct?.bitDepth, 24)
        XCTAssertEqual(direct?.sampleRate, 96_000)

        let bts = #"{"mimeType":"audio/flac","codecs":"flac","urls":["https://cdn.example.test/bts.flac"]}"#
        let b64 = Data(bts.utf8).base64EncodedString()
        let wrapped = """
        {"data":{"manifestMimeType":"application/vnd.tidal.bts","manifest":"\(b64)","bitDepth":16,"sampleRate":44100}}
        """.data(using: .utf8)!
        let parsedBTS = MonochromeInstancePool.parseHifiTrackManifest(data: wrapped)
        XCTAssertEqual(parsedBTS?.url.absoluteString, "https://cdn.example.test/bts.flac")
        XCTAssertEqual(parsedBTS?.codec, "FLAC")
    }

    func testHttpAddonManifestAndTracksParsing() {
        let manifest = """
        {
          "id": "demo-hires",
          "name": "Demo Hi-Res",
          "version": "1.2.0",
          "resources": ["search", "stream"],
          "settings": [
            {"key": "quality", "type": "select", "label": "Quality", "default": "flac", "options": ["flac", "mp3"]}
          ]
        }
        """.data(using: .utf8)!
        let addon = HttpAddonService.parseManifest(data: manifest, baseURL: "https://addon.example.test/manifest.json")
        XCTAssertEqual(addon?.id, "demo-hires")
        XCTAssertEqual(addon?.sourceURL, "https://addon.example.test")
        XCTAssertEqual(addon?.settingValues["quality"], "flac")
        XCTAssertFalse(HttpAddonService.isSafeURL("https://evil.test/https://other.test/a.flac"))

        let tracks = """
        {"tracks":[{"id":"t1","title":"Song One","artists":[{"name":"Artist A"}],"duration":185,"quality":"FLAC"}]}
        """.data(using: .utf8)!
        let parsed = HttpAddonService.parseTracksPayload(tracks)
        XCTAssertEqual(parsed.count, 1)
        XCTAssertEqual(parsed.first?.durationMs, 185_000)
        XCTAssertTrue(parsed.first?.isHiRes == true)
    }

    func testInnerTubeSearchAndShelfParsing() {
        let payload: [String: Any] = [
            "contents": [
                "musicCarouselShelfRenderer": [
                    "header": ["musicCarouselShelfBasicHeaderRenderer": ["title": ["runs": [["text": "Top Charts"]]]]],
                    "contents": [
                        [
                            "musicResponsiveListItemRenderer": [
                                "playlistItemData": ["videoId": "vid123"],
                                "flexColumns": [
                                    ["musicResponsiveListItemFlexColumnRenderer": ["text": ["runs": [["text": "Starboy"]]]]],
                                    ["musicResponsiveListItemFlexColumnRenderer": ["text": ["runs": [["text": "The Weeknd • 3:50"]]]]]
                                ],
                                "thumbnails": [["url": "//lh3.googleusercontent.com/art=w500"]]
                            ]
                        ]
                    ]
                ]
            ]
        ]
        let shelves = InnerTubeEngine.parseShelves(from: payload)
        XCTAssertEqual(shelves.count, 1)
        XCTAssertEqual(shelves.first?.tracks.first?.id, "yt_vid123")
        XCTAssertEqual(shelves.first?.tracks.first?.durationSeconds, 230)
        XCTAssertEqual(shelves.first?.tracks.first?.artworkURL, "https://lh3.googleusercontent.com/art=w500")
    }

    func testNavidromeAndJellyfinURLBuilders() {
        let md5 = NavidromeClient.md5Hex("secret" + "salt123")
        XCTAssertEqual(md5.count, 32)
        let subStream = NavidromeClient.streamURL(serverURL: "https://navi.example.com/", username: "alex", password: "secret", songId: "42")
        XCTAssertNotNil(subStream)
        XCTAssertTrue(subStream!.absoluteString.contains("/rest/stream.view?"))
        XCTAssertTrue(subStream!.absoluteString.contains("id=42"))

        let jfStream = JellyfinClient.streamURL(serverURL: "https://jf.example.com/", itemId: "abc", token: "tok123")
        XCTAssertEqual(jfStream?.absoluteString, "https://jf.example.com/Audio/abc/stream?static=true&api_key=tok123")
    }

    func testAppUpdateSemverAndBirthdayDateLogic() {
        XCTAssertEqual(AppUpdateService.compareVersions("v1.2.0", "1.1.9"), .orderedDescending)
        XCTAssertEqual(AppUpdateService.compareVersions("1.0.0", "1.0"), .orderedSame)
        XCTAssertEqual(AppUpdateService.compareVersions("1.0.0", "2.0.0-beta"), .orderedAscending)

        let autoConfig = BirthdaySiteConfig.parse(mode: "auto", date: "12-14")
        let dec14 = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 14))!
        let dec15 = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 15))!
        XCTAssertTrue(autoConfig.isActive(on: dec14))
        XCTAssertFalse(autoConfig.isActive(on: dec15))
        XCTAssertTrue(BirthdaySiteConfig.parse(mode: "on", date: "12-14").isActive(on: dec15))
        XCTAssertFalse(BirthdaySiteConfig.parse(mode: "off", date: "12-14").isActive(on: dec14))
        XCTAssertTrue(BirthdaySurpriseService.isTrustedURL("https://www.pixelmusic.me/api/wishes"))
        XCTAssertFalse(BirthdaySurpriseService.isTrustedURL("https://evil.example/api/wishes"))
    }

    func testCrashLogBufferEnforcesLimit() {
        let existing = (0..<40).map { CrashLogEntry(category: "test", message: "msg \($0)", iosVersion: "18.0") }
        let newest = CrashLogEntry(category: "playback", message: "latest", iosVersion: "18.0")
        let updated = CrashLogStore.appendToBuffer(existing, entry: newest, limit: 40)
        XCTAssertEqual(updated.count, 40)
        XCTAssertEqual(updated.first?.message, "latest")
    }
}
