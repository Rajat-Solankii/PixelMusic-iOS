import SwiftUI

struct SettingsView: View {
    @Binding var showWrapped: Bool
    @EnvironmentObject private var store: LocalStore
    @Environment(\.pixelScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    @State private var downloadsBytes: Int64 = 0
    @State private var localBytes: Int64 = 0

    var body: some View {
        NavigationStack {
            Form {
                Section("Personalize") {
                    NavigationLink("Customize Home") { HomeEditor() }
                    NavigationLink("Equalizer and transitions") { SoundEditor() }
                    NavigationLink("Library backup and duplicates") { LibraryTools() }
                }
                Section("Appearance") {
                    Picker("Theme", selection: binding(\.themeMode)) {
                        ForEach(AppThemeMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    Picker("Palette", selection: binding(\.palette)) {
                        ForEach(AppPalette.allCases) { palette in
                            Text(palette.label).tag(palette)
                        }
                    }
                    Toggle("Frosted Glass Blur", isOn: binding(\.frostedGlassEnabled))
                }

                Section("Navigation Bar") {
                    Picker("NavBar Style", selection: binding(\.navBarStyle)) {
                        ForEach(NavBarStyle.allCases) { style in
                            Text(style.label).tag(style)
                        }
                    }
                    Toggle("Compact Mode", isOn: binding(\.navBarCompactMode))
                    if store.preferences.navBarStyle == .expressivePill {
                        Toggle("Collapse on Scroll", isOn: binding(\.navBarCollapseOnScroll))
                        Toggle("Always Collapsed", isOn: binding(\.navBarAlwaysCollapsed))
                    }
                }

                Section("Now Playing") {
                    Picker("Player Layout", selection: binding(\.playerLayout)) {
                        ForEach(PlayerLayoutStyle.allCases) { style in
                            Text(style.label).tag(style)
                        }
                    }
                }

                Section("Audio & Streaming") {
                    Picker("Streaming Quality", selection: binding(\.streamingQuality)) {
                        ForEach(StreamingQuality.allCases) { q in
                            Text(q.displayName).tag(q)
                        }
                    }
                    Toggle("Auto-Queue Similar Tracks", isOn: binding(\.autoQueueEnabled))
                }

                Section("Storage") {
                    LabeledContent("Imported local music", value: formatBytes(localBytes))
                    LabeledContent("Offline downloads", value: formatBytes(downloadsBytes))
                    Button("Clear offline downloads", role: .destructive) {
                        store.clearDownloads()
                        refreshSizes()
                    }
                }

                Section("Recap") {
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            showWrapped = true
                        }
                    } label: {
                        Label("Open PixelWrapped", systemImage: "sparkles")
                    }
                }

                Section("About") {
                    LabeledContent("App", value: "PixelMusic iOS")
                    LabeledContent("Version", value: "1.0.0")
                    if let url = URL(string: "https://www.pixelmusic.me") {
                        Link("pixelmusic.me", destination: url)
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear(perform: refreshSizes)
        }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<UserPreferences, T>) -> Binding<T> {
        Binding(
            get: { store.preferences[keyPath: keyPath] },
            set: { newValue in
                store.updatePreferences { $0[keyPath: keyPath] = newValue }
            }
        )
    }

    private func refreshSizes() {
        downloadsBytes = LocalDirectories.folderSizeBytes(.downloads)
        localBytes = LocalDirectories.folderSizeBytes(.music)
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}
