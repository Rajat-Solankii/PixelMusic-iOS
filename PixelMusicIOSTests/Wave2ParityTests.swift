import XCTest
@testable import PixelMusicIOS

final class Wave2ParityTests: XCTestCase {
    func testQQMusicCryptoRoundTripAndXOR() {
        let payload = #"{"comm":{"ct":24},"req":{}}"#
        let encrypted = QQMusicCrypto.encryptRequest(payload)
        XCTAssertNotNil(encrypted)
        XCTAssertEqual(QQMusicCrypto.decryptRequest(encrypted!), payload)

        let raw = Data("HelloQQ!".utf8)
        let xorKey: [UInt8] = [0x8a, 0x45, 0x9f, 0x15, 0x58, 0x33, 0x22, 0x0f, 0x1f, 0x4f, 0x81, 0x85, 0x97, 0x33, 0x59, 0x90, 0x00, 0x2f, 0x3f, 0x4b, 0x88]
        let obfuscated = Data(raw.enumerated().map { $0.element ^ xorKey[$0.offset % xorKey.count] })
        XCTAssertEqual(QQMusicCrypto.decryptResponse(obfuscated), "HelloQQ!")
    }

    func testGDriveQueryAndResponseParsing() {
        let q = GDriveClient.audioQuery(folderId: "abc'123")
        XCTAssertTrue(q.contains("abc\\'123"))
        XCTAssertTrue(q.contains("audio/flac"))
        XCTAssertEqual(GDriveClient.streamURL(fileId: "file42")?.absoluteString, "https://www.googleapis.com/drive/v3/files/file42?alt=media")

        let json = """
        {"files":[{"id":"f1","name":"track.flac","mimeType":"audio/flac","size":"2048"}]}
        """.data(using: .utf8)!
        let parsed = GDriveClient.parseItems(data: json)
        XCTAssertEqual(parsed.count, 1)
        XCTAssertFalse(parsed[0].isFolder)
        XCTAssertEqual(parsed[0].sizeBytes, 2048)
    }

    func testInnerTubeCollectionsParsing() {
        let root: [String: Any] = [
            "contents": [
                "musicTwoRowItemRenderer": [
                    "title": ["runs": [["text": "After Hours"]]],
                    "subtitle": ["runs": [["text": "Album • The Weeknd"]]],
                    "navigationEndpoint": ["browseEndpoint": ["browseId": "MPREb_abc123"]],
                    "thumbnails": [["url": "//lh3.googleusercontent.com/cover"]]
                ]
            ]
        ]
        let collections = InnerTubeEngine.parseCollections(from: root)
        XCTAssertEqual(collections.count, 1)
        XCTAssertEqual(collections.first?.kind, "album")
        XCTAssertEqual(collections.first?.browseId, "MPREb_abc123")
        XCTAssertEqual(collections.first?.artworkURL, "https://lh3.googleusercontent.com/cover")
    }

    func testLocalizedBundlesContainExpectedStrings() {
        XCTAssertEqual(PixelStrings.localized("lyrics", fallback: "fallback", language: .es), "Letras")
        XCTAssertEqual(PixelStrings.localized("lyrics", fallback: "fallback", language: .fr), "Paroles")
        XCTAssertEqual(PixelStrings.localized("lyrics", fallback: "fallback", language: .de), "Songtext")
    }
}
