import Foundation
import AVFoundation
import UniformTypeIdentifiers
import UIKit

enum LocalImportService {
    static let supportedTypes: [UTType] = {
        var types: [UTType] = [.audio, .mp3, .mpeg4Audio, .wav, .aiff]
        if let flac = UTType(filenameExtension: "flac") { types.append(flac) }
        if let alac = UTType(filenameExtension: "m4a") { types.append(alac) }
        return types
    }()

    static func importFiles(from urls: [URL]) async -> [Track] {
        var imported: [Track] = []
        for url in urls {
            if let track = await importSingleFile(url) {
                imported.append(track)
            }
        }
        return imported
    }

    /// Scans Documents/Music so files copied via Finder / Files app also appear automatically.
    static func scanDocumentsMusicFolder(existingFileNames: Set<String>) async -> [Track] {
        let dir = LocalDirectories.url(for: .music)
        let fm = FileManager.default
        let audioExts = Set(["mp3", "m4a", "aac", "flac", "wav", "alac", "aiff", "caf"])
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return []
        }
        var found: [Track] = []
        for url in files {
            let ext = url.pathExtension.lowercased()
            let fileName = url.lastPathComponent
            guard audioExts.contains(ext), !existingFileNames.contains(fileName) else { continue }
            if let track = await buildTrack(fromCopiedURL: url, fileName: fileName) {
                found.append(track)
            }
        }
        return found
    }

    private static func importSingleFile(_ sourceURL: URL) async -> Track? {
        let hasScope = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if hasScope { sourceURL.stopAccessingSecurityScopedResource() }
        }

        let fm = FileManager.default
        guard sourceURL.isFileURL,
              (try? sourceURL.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
              let type = UTType(filenameExtension: sourceURL.pathExtension), type.conforms(to: .audio) else { return nil }
        let destDir = LocalDirectories.url(for: .music)
        if sourceURL.deletingLastPathComponent().standardizedFileURL.path == destDir.standardizedFileURL.path {
            return await buildTrack(fromCopiedURL: sourceURL, fileName: sourceURL.lastPathComponent)
        }
        let ext = sourceURL.pathExtension.isEmpty ? "m4a" : sourceURL.pathExtension
        let stem = sourceURL.deletingPathExtension().lastPathComponent
        let sanitizedStem = stem.replacingOccurrences(of: "/", with: "-")
        var fileName = "\(sanitizedStem).\(ext)"
        var destURL = destDir.appendingPathComponent(fileName)
        if fm.fileExists(atPath: destURL.path) {
            fileName = "\(sanitizedStem)-\(UUID().uuidString.prefix(6)).\(ext)"
            destURL = destDir.appendingPathComponent(fileName)
        }

        do {
            try fm.copyItem(at: sourceURL, to: destURL)
        } catch {
            return nil
        }
        return await buildTrack(fromCopiedURL: destURL, fileName: fileName)
    }

    private static func buildTrack(fromCopiedURL url: URL, fileName: String) async -> Track? {
        let asset = AVURLAsset(url: url)
        let duration = (try? await asset.load(.duration))?.seconds ?? 0
        let metadata = (try? await asset.load(.commonMetadata)) ?? []

        var title = url.deletingPathExtension().lastPathComponent
        var artist = "Local File"
        var album = ""
        var artFileName: String? = nil

        for item in metadata {
            guard let key = item.commonKey else { continue }
            switch key {
            case .commonKeyTitle:
                if let val = try? await item.load(.stringValue), !val.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    title = val
                }
            case .commonKeyArtist:
                if let val = try? await item.load(.stringValue), !val.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    artist = val
                }
            case .commonKeyAlbumName:
                if let val = try? await item.load(.stringValue), !val.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    album = val
                }
            case .commonKeyArtwork:
                if let data = try? await item.load(.dataValue),
                   let image = UIImage(data: data),
                   let jpeg = image.jpegData(compressionQuality: 0.85) {
                    let name = "local_\(UUID().uuidString.prefix(12)).jpg"
                    if let target = LocalDirectories.fileURL(in: .artwork, fileName: name) {
                        try? jpeg.write(to: target, options: .atomic)
                        artFileName = name
                    }
                }
            default:
                break
            }
        }

        return Track(
            id: "local_\(fileName)",
            title: title,
            artist: artist,
            album: album,
            durationSeconds: duration.isFinite && duration > 0 ? duration : 0,
            localFileName: fileName,
            localArtworkFileName: artFileName,
            source: .local
        )
    }
}
