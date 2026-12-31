import SwiftUI

struct WhatsNewSheetView: View {
    @EnvironmentObject private var store: LocalStore
    @Environment(\.pixelScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @AppStorage("inboxDefault") private var initialTab = "Team"
    @State private var current = ""
    @State private var isRefreshing = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 6) {
                    Picker("What's new", selection: $current) {
                        Text("Team").tag("Team")
                        Text("Songs").tag("Songs")
                    }.pickerStyle(.segmented).padding(.bottom, 12)
                    if current == "Songs" {
                        Text("Recently added to your library").font(.headline)
                        let songs = Array(store.libraryTracks.sorted { $0.addedAt > $1.addedAt }.prefix(50))
                        if songs.isEmpty { Text("Import your first song in Library.") }
                        SongRows(tracks: songs)
                    } else if store.announcements.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "newspaper")
                                .font(.system(size: 32))
                                .foregroundColor(scheme.primary)
                            Text("All caught up")
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundColor(scheme.onSurface)
                            Text("Team announcements from pixelmusic.me appear here.")
                                .font(.system(size: 13, design: .rounded))
                                .foregroundColor(scheme.onSurfaceVariant)
                        }
                        .padding(.vertical, 48)
                    } else {
                        ForEach(store.announcements) { item in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(item.title)
                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                                    .foregroundColor(scheme.onSurface)
                                    .lineLimit(1)
                                if !item.message.isEmpty {
                                    Text(item.message)
                                        .font(.system(size: 12.5, design: .rounded))
                                        .foregroundColor(scheme.onSurfaceVariant)
                                }
                                if let urlStr = item.buttonURL, let url = URL(string: urlStr), let label = item.buttonLabel {
                                    Link(destination: url) {
                                        Text(label)
                                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                                            .foregroundColor(scheme.onPrimary)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 7)
                                            .background(scheme.primary)
                                            .clipShape(Capsule())
                                    }
                                    .padding(.top, 4)
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(scheme.surfaceContainerLow)
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        }
                    }
                }
                .padding(16)
            }
            .background(scheme.background.ignoresSafeArea())
            .navigationTitle("What's new")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    if isRefreshing {
                        ProgressView()
                    } else {
                        Button {
                            Task {
                                isRefreshing = true
                                let items = await AnnouncementsService.fetchAnnouncements()
                                if !items.isEmpty { store.setAnnouncements(items) }
                                isRefreshing = false
                            }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .bottomBar) {
                    Menu("Default tab") {
                        Picker("Default tab", selection: $initialTab) {
                            Text("Team").tag("Team")
                            Text("Songs").tag("Songs")
                        }
                    }
                }
            }
            .onChange(of: current) { if $0 == "Team" { store.markAnnouncementsRead() } }
            .task {
                current = initialTab
                let items = await AnnouncementsService.fetchAnnouncements()
                if !items.isEmpty { store.setAnnouncements(items) }
                if current == "Team" { store.markAnnouncementsRead() }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
