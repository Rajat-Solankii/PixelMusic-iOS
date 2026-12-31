import Foundation
import Combine
import SwiftUI

struct GDriveItem: Identifiable, Equatable {
    let id: String
    let name: String
    let mimeType: String
    let sizeBytes: Int64
    let thumbnailURL: String?

    var isFolder: Bool {
        mimeType == "application/vnd.google-apps.folder"
    }
}

enum GDriveClient {
    static let accessTokenAccount = "gdrive_access_token"
    static let driveAPIBase = "https://www.googleapis.com/drive/v3"

    static let audioMimeTypes: [String] = [
        "audio/mpeg", "audio/mp3", "audio/flac", "audio/wav", "audio/x-wav",
        "audio/mp4", "audio/x-m4a", "audio/aac", "audio/ogg",
        "audio/opus", "audio/x-aiff", "audio/alac", "audio/aiff",
        "audio/x-flac", "audio/vnd.wave"
    ]

    static func streamURL(fileId: String) -> URL? {
        URL(string: "\(driveAPIBase)/files/\(fileId)?alt=media")
    }

    static func audioQuery(folderId: String) -> String {
        let escaped = folderId.replacingOccurrences(of: "'", with: "\\'")
        let mimeClause = audioMimeTypes.map { "mimeType='\($0)'" }.joined(separator: " or ")
        return "'\(escaped)' in parents and (\(mimeClause)) and trashed=false"
    }

    static func foldersQuery(parentId: String = "root") -> String {
        let escaped = parentId.replacingOccurrences(of: "'", with: "\\'")
        return "'\(escaped)' in parents and mimeType='application/vnd.google-apps.folder' and trashed=false"
    }

    static func parseItems(data: Data) -> [GDriveItem] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let files = root["files"] as? [[String: Any]] else {
            return []
        }
        return files.compactMap { row in
            guard let id = row["id"] as? String,
                  let name = row["name"] as? String,
                  let mime = row["mimeType"] as? String else {
                return nil
            }
            let size = (row["size"] as? String).flatMap(Int64.init) ?? 0
            return GDriveItem(
                id: id,
                name: name,
                mimeType: mime,
                sizeBytes: size,
                thumbnailURL: row["thumbnailLink"] as? String
            )
        }
    }

    static func listFolders(parentId: String = "root", token: String) async -> Result<[GDriveItem], Error> {
        await list(query: foldersQuery(parentId: parentId), token: token)
    }

    static func listAudioFiles(folderId: String = "root", token: String) async -> Result<[GDriveItem], Error> {
        await list(query: audioQuery(folderId: folderId), token: token)
    }

    static func downloadAudioToLibrary(item: GDriveItem, token: String) async -> Result<Track, Error> {
        guard let url = streamURL(fileId: item.id) else {
            return .failure(NSError(domain: "GDrive", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid Drive file URL."]))
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 30
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        do {
            let (tempURL, resp) = try await URLSession.shared.download(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
                return .failure(NSError(domain: "GDrive", code: code, userInfo: [NSLocalizedDescriptionKey: "Drive download returned HTTP \(code)."]))
            }
            let safeName = "gdrive_\(item.id)_\(item.name)".replacingOccurrences(of: "/", with: "_")
            guard let dest = LocalDirectories.fileURL(in: .music, fileName: safeName) else {
                return .failure(NSError(domain: "GDrive", code: 500, userInfo: [NSLocalizedDescriptionKey: "Could not create local destination."]))
            }
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(at: tempURL, to: dest)
            let title = (item.name as NSString).deletingPathExtension
            let track = Track(
                id: "gdrive_\(item.id)",
                title: title.isEmpty ? item.name : title,
                artist: "Google Drive",
                album: "Cloud Library",
                artworkURL: item.thumbnailURL,
                localFileName: safeName,
                source: .local
            )
            return .success(track)
        } catch {
            return .failure(error)
        }
    }

    private static func list(query: String, token: String) async -> Result<[GDriveItem], Error> {
        guard var comps = URLComponents(string: "\(driveAPIBase)/files") else {
            return .failure(NSError(domain: "GDrive", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid Drive endpoint."]))
        }
        comps.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "fields", value: "nextPageToken,files(id,name,mimeType,size,modifiedTime,thumbnailLink)"),
            URLQueryItem(name: "pageSize", value: "100"),
            URLQueryItem(name: "orderBy", value: "name")
        ]
        guard let url = comps.url else {
            return .failure(NSError(domain: "GDrive", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid Drive query URL."]))
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
                return .failure(NSError(domain: "GDrive", code: code, userInfo: [NSLocalizedDescriptionKey: "Google Drive returned HTTP \(code). Check token validity."]))
            }
            return .success(parseItems(data: data))
        } catch {
            return .failure(error)
        }
    }
}

struct GDriveAccountView: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @State private var tokenInput = ""
    @State private var hasToken = !KeychainSecret.read(account: GDriveClient.accessTokenAccount).isEmpty
    @State private var folderStack: [(id: String, name: String)] = [("root", "My Drive")]
    @State private var folders: [GDriveItem] = []
    @State private var audioFiles: [GDriveItem] = []
    @State private var loading = false
    @State private var downloadingId: String?
    @State private var message = ""

    private var currentFolder: (id: String, name: String) {
        folderStack.last ?? ("root", "My Drive")
    }

    var body: some View {
        Form {
            if !hasToken {
                Section {
                    SecureField("OAuth 2.0 Bearer access token", text: $tokenInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Connect Google Drive") {
                        let cleaned = tokenInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !cleaned.isEmpty, KeychainSecret.save(cleaned, account: GDriveClient.accessTokenAccount) else {
                            message = "Could not store token in Keychain."
                            return
                        }
                        tokenInput = ""
                        hasToken = true
                        Task { await loadCurrentFolder() }
                    }
                    .disabled(tokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
                } header: {
                    Text("Google Drive REST v3")
                } footer: {
                    Text("Provide a drive.readonly OAuth access token. Stored exclusively in iOS Keychain and excluded from backups. Imported tracks play offline in your Library.")
                }
            } else {
                Section("Connected · \(currentFolder.name)") {
                    if folderStack.count > 1 {
                        Button("Back to \(folderStack[folderStack.count - 2].name)") {
                            folderStack.removeLast()
                            Task { await loadCurrentFolder() }
                        }
                    }
                    Button("Refresh") { Task { await loadCurrentFolder() } }
                    Button("Disconnect", role: .destructive) {
                        KeychainSecret.clear(account: GDriveClient.accessTokenAccount)
                        hasToken = false
                        folders = []
                        audioFiles = []
                        folderStack = [("root", "My Drive")]
                    }
                    if loading { ProgressView() }
                    if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
                }

                if !folders.isEmpty {
                    Section("Folders") {
                        ForEach(folders) { folder in
                            Button {
                                folderStack.append((folder.id, folder.name))
                                Task { await loadCurrentFolder() }
                            } label: {
                                Label(folder.name, systemImage: "folder.fill")
                            }
                        }
                    }
                }

                Section("Audio files (\(audioFiles.count))") {
                    if audioFiles.isEmpty && !loading {
                        Text("No audio files in this folder.").foregroundStyle(.secondary)
                    } else {
                        ForEach(audioFiles) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).font(.subheadline.weight(.semibold))
                                    Text(ByteCountFormatter.string(fromByteCount: item.sizeBytes, countStyle: .file))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if downloadingId == item.id {
                                    ProgressView()
                                } else {
                                    Button("Import & Play") {
                                        Task { await importAndPlay(item) }
                                    }
                                    .buttonStyle(.bordered)
                                    .font(.caption)
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Google Drive")
        .task {
            if hasToken && folders.isEmpty && audioFiles.isEmpty {
                await loadCurrentFolder()
            }
        }
    }

    private func loadCurrentFolder() async {
        let token = KeychainSecret.read(account: GDriveClient.accessTokenAccount)
        guard !token.isEmpty else { return }
        loading = true
        message = ""
        defer { loading = false }

        async let fRes = GDriveClient.listFolders(parentId: currentFolder.id, token: token)
        async let aRes = GDriveClient.listAudioFiles(folderId: currentFolder.id, token: token)
        let (fr, ar) = await (fRes, aRes)
        switch fr {
        case .success(let list): folders = list
        case .failure(let err): message = err.localizedDescription
        }
        switch ar {
        case .success(let list): audioFiles = list
        case .failure(let err): if message.isEmpty { message = err.localizedDescription }
        }
    }

    private func importAndPlay(_ item: GDriveItem) async {
        let token = KeychainSecret.read(account: GDriveClient.accessTokenAccount)
        guard !token.isEmpty else { return }
        downloadingId = item.id
        message = ""
        defer { downloadingId = nil }
        switch await GDriveClient.downloadAudioToLibrary(item: item, token: token) {
        case .success(let track):
            store.upsertTrack(track)
            player.play(track: track)
        case .failure(let err):
            message = err.localizedDescription
        }
    }
}
