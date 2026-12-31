import SwiftUI

struct SavedBand: Codable, Identifiable {
    var id = UUID()
    var name: String
    let gains: [Float]
    let bass: Double
}

struct PresetManager: View {
    @EnvironmentObject private var player: AudioPlayerEngine
    @EnvironmentObject private var store: LocalStore
    @AppStorage("customEQ") private var saved = Data()
    @State private var name = ""
    @State private var renameID: UUID?
    @State private var editing = false
    @State private var selected: UUID?
    private var presets: [SavedBand] {
        ((try? JSONDecoder().decode([SavedBand].self, from: saved)) ?? []).filter { $0.gains.count == 10 }
    }
    private func change(_ action: (inout [SavedBand]) -> Void) {
        var values = presets
        action(&values)
        if let updated = try? JSONEncoder().encode(values) { saved = updated }
    }
    var body: some View {
        List {
            Button("Save current sound") { renameID = nil; name = ""; editing = true }
            Section("Tap to apply · Swipe to rename") {
                ForEach(presets) { preset in
                    Button {
                        store.updatePreferences {
                            $0.eqBands = preset.gains
                            $0.bassBoost = preset.bass
                            $0.eqPresetId = "custom"
                        }
                        player.applyEQPreferences()
                        selected = preset.id
                    } label: {
                        HStack {
                            Text(preset.name)
                            Spacer()
                            if selected == preset.id { Image(systemName: "checkmark") }
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button("Rename") { renameID = preset.id; name = preset.name; editing = true }
                    }
                }
                .onMove { source, dest in change { $0.move(fromOffsets: source, toOffset: dest) } }
                .onDelete { offsets in change { $0.remove(atOffsets: offsets) } }
            }
        }
        .navigationTitle("Custom presets").toolbar { EditButton() }
        .alert(renameID == nil ? "New preset" : "Rename preset", isPresented: $editing) {
            TextField("Name", text: $name)
            Button("Save") {
                change { items in
                    if let renameID, let index = items.firstIndex(where: { $0.id == renameID }) {
                        items[index].name = name
                    } else {
                        items.append(SavedBand(name: name, gains: store.preferences.eqBands, bass: store.preferences.bassBoost))
                    }
                }
            }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) {}
        }
    }
}

extension LibraryCategory {
    static func ordered(_ value: String) -> [LibraryCategory] {
        var seen = Set<LibraryCategory>()
        return (value.split(separator: ",").compactMap { Self(rawValue: String($0)) } + allCases)
            .filter { seen.insert($0).inserted }
    }
}

struct LibraryOrderPage: View {
    @AppStorage("libraryOrder") private var order = ""
    var body: some View {
        List {
            ForEach(LibraryCategory.ordered(order)) { item in Text(item.label) }
                .onMove { source, destination in
                    var tabs = LibraryCategory.ordered(order)
                    tabs.move(fromOffsets: source, toOffset: destination)
                    order = tabs.map(\.rawValue).joined(separator: ",")
                }
            Button("Restore default order") { order = "" }
        }.environment(\.editMode, .constant(.active)).navigationTitle("Library tabs")
    }
}

struct LocalLyricsTools: View {
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.dismiss) private var dismiss
    @State private var rawText = ""
    @State private var error = false
    @AppStorage("lyricOffset") private var offset = 0.0
    var body: some View {
        NavigationStack {
            Form {
                Section("Timing") {
                    Text(String(format: "Offset %+.2f s", offset))
                    Slider(value: $offset, in: -5...5, step: 0.05)
                    Button("Reset timing") { offset = 0 }
                }
                Section {
                    TextEditor(text: $rawText).frame(minHeight: 140)
                    Button("Apply to current playback") {
                        let lines = LyricsService.parseLRC(rawText)
                        guard !lines.isEmpty else { error = true; return }
                        player.useProvidedLyrics(lines)
                        dismiss()
                    }.disabled(rawText.isEmpty)
                    if error { Text("No timed lines found. Use [mm:ss.xx] at the start of each line.") }
                } header: { Text("Paste your own timed LRC") } footer: { Text("These lines are cleared when the track changes.") }
            }.navigationTitle("Lyrics controls")
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}
