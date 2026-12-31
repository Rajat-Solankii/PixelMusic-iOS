import Foundation
import CryptoKit

/// Port of Android `QQMusicSecurity.kt` (`musics.fcg` AES-128-GCM request encryption and cyclic XOR response decryption).
enum QQMusicCrypto {
    private static let aesKeyBytes: [UInt8] = [
        0xbd, 0x03, 0x58, 0x70, 0xd5, 0xaf, 0xa4, 0x13,
        0x34, 0x54, 0xaf, 0x08, 0x36, 0xf5, 0xe1, 0xcf
    ]

    private static let xorKey: [UInt8] = [
        0x8a, 0x45, 0x9f, 0x15, 0x58,
        0x33, 0x22, 0x0f, 0x1f, 0x4f,
        0x81, 0x85, 0x97, 0x33, 0x59,
        0x90, 0x00, 0x2f, 0x3f, 0x4b,
        0x88
    ]

    /// Format: Base64(Nonce[12] + Ciphertext + Tag[16])
    static func encryptRequest(_ plaintext: String) -> String? {
        let key = SymmetricKey(data: Data(aesKeyBytes))
        guard let sealed = try? AES.GCM.seal(Data(plaintext.utf8), using: key),
              let combined = sealed.combined else {
            return nil
        }
        return combined.base64EncodedString()
    }

    static func decryptRequest(_ base64Combined: String) -> String? {
        guard let data = Data(base64Encoded: base64Combined) else { return nil }
        let key = SymmetricKey(data: Data(aesKeyBytes))
        guard let box = try? AES.GCM.SealedBox(combined: data),
              let plaintext = try? AES.GCM.open(box, using: key) else {
            return nil
        }
        return String(data: plaintext, encoding: .utf8)
    }

    static func decryptResponse(_ encrypted: Data) -> String {
        var out = [UInt8](repeating: 0, count: encrypted.count)
        for (idx, byte) in encrypted.enumerated() {
            out[idx] = byte ^ xorKey[idx % xorKey.count]
        }
        return String(decoding: out, as: UTF8.self)
    }
}
