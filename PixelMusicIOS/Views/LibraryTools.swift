import SwiftUI
import UniformTypeIdentifiers

struct LibraryTools: View {
    @EnvironmentObject private var store: LocalStore
    @State private var selection = BackupSelection()
    @State private var exportURL: URL?
    @State private var busy = false
    @State private var importing = false
    @State private var message = ""

    var body: some View {
        List {
            Section {
                NavigationLink("Choose backup and restore sections") {
                    Form {
                        Text("Track metadata is always included. Choose the other sections to export or merge.")
                        Toggle("Playlists", isOn: $selection.playlists)
                        Toggle("Liked songs", isOn: $selection.favorites)
                        Toggle("Listening history", isOn: $selection.history)
                        Toggle("Saved queues", isOn: $selection.queues)
                    }.navigationTitle("Backup sections").onAppear { exportURL = nil }
                }
                Button("Prepare metadata backup") {
                    busy = true
                    Task {
                        defer { busy = false }
                        exportURL = await BackupService.exportBackupFile(from: store, selection: selection)
                        message = exportURL == nil ? "Could not create backup." : ""
                    }
                }
                if let exportURL {
                    ShareLink("Save or share backup", item: exportURL)
                }
                Button("Merge backup from Files") { importing = true }
                if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
            } footer: {
                Text("Backups contain private library metadata and selected sections. Keep audio files separately. Merging keeps existing items and settings.")
            }
            Section("Possible duplicates") {
                let groups = BackupService.findDuplicates(in: store.libraryTracks)
                if groups.isEmpty { Text("No duplicate titles and artists found.") }
                ForEach(groups) { group in
                    DisclosureGroup(group.tracks.first?.title ?? group.signature) {
                        ForEach(group.tracks) { track in
                            LabeledContent(track.displayArtist, value: track.localFileName ?? track.id)
                        }
                    }
                }
            }
        }
        .navigationTitle("Library tools")
        .disabled(busy)
        .overlay { if busy { ProgressView("Processing backup…").padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16)) } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            busy = true
            Task {
                defer { busy = false }
                do {
                    let url = try result.get()
                    let restored = await BackupService.restoreBackup(from: url, into: store, replaceExisting: false, selection: selection)
                    message = try restored.get()
                    exportURL = nil
                } catch { message = error.localizedDescription }
            }
        }
    }
}

struct SoundEditor: View {
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine

    private func change(_ edit: (inout UserPreferences) -> Void) {
        store.updatePreferences(edit)
        player.applyEQPreferences()
    }

    var body: some View {
        Form {
            if let info = player.currentFormatInfo {
                Section("Now playing") {
                    LabeledContent("Source", value: info.sourceLabel)
                    LabeledContent("Format", value: info.badgeText)
                    LabeledContent("Container", value: info.container)
                    LabeledContent("Engine", value: info.engineLabel)
                    if !info.isOffline {
                        Picker("Quality", selection: Binding(get: { store.preferences.streamingQuality },
                                                             set: { player.switchQuality(to: $0) })) {
                            ForEach(StreamingQuality.allCases) { Text($0.displayName).tag($0) }
                        }
                    }
                }
            }
            Section {
                Toggle("10-band equalizer", isOn: Binding(get: { store.preferences.eqEnabled }, set: { enabled in
                    change { $0.eqEnabled = enabled }
                    if player.currentTrack?.isDownloadedOrLocal == true {
                        player.switchQuality(to: store.preferences.streamingQuality)
                    }
                }))
                if store.preferences.eqEnabled {
                    NavigationLink("Custom presets") { PresetManager() }
                    Picker("Preset", selection: Binding(get: { store.preferences.eqPresetId }, set: { id in
                        guard let preset = EqualizerPreset.all.first(where: { $0.id == id }) else { return }
                        change { $0.eqPresetId = id; $0.eqBands = preset.gains; $0.bassBoost = 0 }
                    })) {
                        Text("Custom").tag("custom")
                        ForEach(EqualizerPreset.all) { Text($0.name).tag($0.id) }
                    }
                    ForEach(EqualizerPreset.labels.indices, id: \.self) { index in
                        band(index)
                    }
                    LabeledContent("Bass boost") {
                        Slider(value: Binding(get: { store.preferences.bassBoost }, set: { gain in
                            change { $0.bassBoost = gain; $0.eqPresetId = "custom" }
                        }), in: 0...1)
                    }
                }
            } footer: { Text("Equalization applies to imported and downloaded audio.") }
            Section("Track changes") {
                Text("Crossfade · \(Int(store.preferences.crossfadeSeconds)) s")
                Slider(value: Binding(get: { store.preferences.crossfadeSeconds }, set: { value in
                    store.updatePreferences { $0.crossfadeSeconds = value }
                }), in: 0...10, step: 1)
            }
        }.navigationTitle("Sound")
    }

    private func band(_ i: Int) -> some View {
        let gain = Binding<Float>(get: { store.preferences.eqBands[i] }, set: { value in
            change { $0.eqBands[i] = value; $0.eqPresetId = "custom" }
        })
        return HStack {
            Text(EqualizerPreset.labels[i]).frame(width: 40, alignment: .leading)
            Slider(value: gain, in: -12...12, step: 1)
                .accessibilityLabel(EqualizerPreset.labels[i] + " Hz")
            Text("\(Int(gain.wrappedValue)) dB").monospacedDigit().frame(width: 60)
        }
    }
}

struct HomeEditor: View {
    @EnvironmentObject private var store: LocalStore

    var body: some View {
        List {
            Section("Drag to reorder") {
                ForEach(store.preferences.homeSectionOrder) { item in
                    Toggle(isOn: Binding(get: { !store.preferences.hiddenHomeSections.contains(item) }, set: { visible in
                        store.updatePreferences { prefs in
                            prefs.hiddenHomeSections.removeAll { $0 == item }
                            if !visible { prefs.hiddenHomeSections.append(item) }
                        }
                    })) { Label(item.label, systemImage: item.systemImage) }
                }.onMove { source, destination in
                    store.updatePreferences { $0.homeSectionOrder.move(fromOffsets: source, toOffset: destination) }
                }
            }
            Button("Restore default layout") {
                store.updatePreferences { $0.hiddenHomeSections = []; $0.homeSectionOrder = HomeSectionId.defaultOrder }
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Customize Home")
    }
}
