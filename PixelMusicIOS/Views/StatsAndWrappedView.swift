import SwiftUI
import UIKit

struct StatsSheetView: View {
    @Binding var showWrapped: Bool
    @EnvironmentObject private var store: LocalStore
    @EnvironmentObject private var player: AudioPlayerEngine
    @Environment(\.pixelScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let data = WrappedEngine.compute(events: store.listeningEvents, kind: .month)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    NavigationLink { ListeningInsights() } label: {
                        Label("Listening insights and rankings", systemImage: "chart.bar.xaxis").font(.headline)
                    }
                    // Quick recap banner
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            showWrapped = true
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("PixelWrapped")
                                    .font(.system(size: 20, weight: .bold, design: .rounded))
                                    .foregroundColor(scheme.onPrimary)
                                Text("\(data.totalMinutes) min · \(data.totalPlays) plays · \(data.longestStreakDays)d streak")
                                    .font(.system(size: 13, design: .rounded))
                                    .foregroundColor(scheme.onPrimary.opacity(0.85))
                            }
                            Spacer()
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 32))
                                .foregroundColor(scheme.onPrimary)
                        }
                        .padding(18)
                        .background(scheme.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    }
                    .buttonStyle(RoundedPillPressStyle())

                    // Weekday bar chart
                    VStack(alignment: .leading, spacing: 12) {
                        Text("This month by weekday")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundColor(scheme.onSurface)
                        let days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
                        let maxVal = max(data.weekdayMinutes.max() ?? 1, 1)
                        HStack(alignment: .bottom, spacing: 10) {
                            ForEach(0..<7, id: \.self) { i in
                                let val = data.weekdayMinutes[i]
                                let height = max(10, CGFloat(val) / CGFloat(maxVal) * 100)
                                VStack(spacing: 6) {
                                    Capsule()
                                        .fill(val > 0 ? scheme.primary : scheme.outlineVariant.opacity(0.45))
                                        .frame(height: height)
                                    Text(days[i])
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .foregroundColor(scheme.onSurfaceVariant)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .frame(height: 128, alignment: .bottom)
                    }
                    .padding(16)
                    .background(scheme.surfaceContainerLow)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                    // Queue History
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeaderView(
                            title: "Queue history",
                            subtitle: "\(store.queueHistory.count) saved queues"
                        )
                        if store.queueHistory.isEmpty {
                            Text("Play a list of songs to archive your queues here.")
                                .font(.system(size: 13.5, design: .rounded))
                                .foregroundColor(scheme.onSurfaceVariant)
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(scheme.surfaceContainerLow)
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        } else {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 12) {
                                    ForEach(store.queueHistory) { entry in
                                        VStack(alignment: .leading, spacing: 10) {
                                            HStack(spacing: 10) {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text("\(entry.trackIds.count)")
                                                        .font(.system(size: 26, weight: .bold, design: .rounded))
                                                        .foregroundColor(scheme.onPrimaryContainer)
                                                    Text("tracks")
                                                        .font(.system(size: 12, design: .rounded))
                                                        .foregroundColor(scheme.onPrimaryContainer.opacity(0.75))
                                                }
                                                .frame(width: 82, height: 82)
                                                .background(scheme.primaryContainer)
                                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                                                ArtworkView(url: entry.previewArtworkURL.flatMap(URL.init(string:)), cornerRadius: 18)
                                                    .frame(width: 82, height: 82)
                                            }
                                            Text("Starts with \(entry.startTitle)")
                                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                                .foregroundColor(scheme.onSurface)
                                                .lineLimit(1)
                                            Text(entry.startArtist)
                                                .font(.system(size: 12, design: .rounded))
                                                .foregroundColor(scheme.onSurfaceVariant)
                                                .lineLimit(1)
                                            HStack {
                                                Button {
                                                    player.replayQueueHistory(entry)
                                                    dismiss()
                                                } label: {
                                                    Label("Replay queue", systemImage: "play.fill")
                                                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                                                        .foregroundColor(scheme.onPrimary)
                                                        .padding(.horizontal, 14)
                                                        .padding(.vertical, 8)
                                                        .background(scheme.primary)
                                                        .clipShape(Capsule())
                                                }
                                                Spacer()
                                                Button(role: .destructive) {
                                                    store.deleteQueueHistory(entry)
                                                } label: {
                                                    Image(systemName: "trash")
                                                        .font(.system(size: 13))
                                                        .foregroundColor(scheme.onSurfaceVariant)
                                                        .frame(width: 34, height: 34)
                                                        .background(scheme.surfaceContainerHigh)
                                                        .clipShape(Circle())
                                                }
                                            }
                                        }
                                        .padding(12)
                                        .frame(width: 200)
                                        .background(scheme.surfaceContainerLow)
                                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(scheme.background.ignoresSafeArea())
            .navigationTitle("Listening Stats")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}

struct WrappedHubView: View {
    @EnvironmentObject private var store: LocalStore
    @Environment(\.pixelScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    @State private var selectedPeriod: WrappedPeriodKind = .year
    @State private var showStory = false
    @State private var shareImage: UIImage? = nil
    @State private var showShareSheet = false

    private var data: WrappedData {
        WrappedEngine.compute(events: store.listeningEvents, kind: selectedPeriod)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Picker("Period", selection: $selectedPeriod) {
                        ForEach(WrappedPeriodKind.allCases) { p in
                            Text(p.label).tag(p)
                        }
                    }
                    .pickerStyle(.segmented)

                    if data.totalPlays == 0 {
                        VStack(spacing: 12) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 38))
                                .foregroundColor(scheme.primary)
                            Text("Your Wrapped is still brewing")
                                .font(.system(size: 20, weight: .bold, design: .rounded))
                                .foregroundColor(scheme.onSurface)
                            Text("Listen to a little more music and come back. Wrapped is built only from the listening history stored on this device.")
                                .font(.system(size: 14, design: .rounded))
                                .foregroundColor(scheme.onSurfaceVariant)
                                .multilineTextAlignment(.center)
                        }
                        .padding(28)
                        .frame(maxWidth: .infinity)
                        .background(scheme.surfaceContainerLow)
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    } else {
                        WrappedPosterCard(data: data, scheme: scheme)

                        HStack(spacing: 10) {
                            Button {
                                Haptics.confirm()
                                showStory = true
                            } label: {
                                Label("Play recap", systemImage: "play.fill")
                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                                    .foregroundColor(scheme.onPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(scheme.primary)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(RoundedPillPressStyle())

                            Button {
                                renderAndShare()
                            } label: {
                                Label("Share card", systemImage: "square.and.arrow.up")
                                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                                    .foregroundColor(scheme.onSurface)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(scheme.surfaceContainer)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(RoundedPillPressStyle())
                        }

                        if !data.topSongs.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                SectionHeaderView(title: "Top songs")
                                ForEach(Array(data.topSongs.prefix(5).enumerated()), id: \.element.id) { idx, item in
                                    HStack(spacing: 12) {
                                        Text("\(idx + 1)")
                                            .font(.system(size: 16, weight: .bold, design: .rounded))
                                            .foregroundColor(scheme.primary)
                                            .frame(width: 22)
                                        ArtworkView(url: item.artworkURL.flatMap(URL.init(string:)), cornerRadius: 10)
                                            .frame(width: 44, height: 44)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(item.title)
                                                .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                                                .foregroundColor(scheme.onSurface)
                                                .lineLimit(1)
                                            Text("\(item.subtitle) · \(item.playCount) plays")
                                                .font(.system(size: 12, design: .rounded))
                                                .foregroundColor(scheme.onSurfaceVariant)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                    }
                                    .padding(10)
                                    .background(scheme.surfaceContainerLow)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                }
                            }
                        }

                        Text("Recaps are built only from listening history stored on this device. Nothing is uploaded.")
                            .font(.system(size: 12, design: .rounded))
                            .foregroundColor(scheme.onSurfaceVariant)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(16)
            }
            .background(scheme.background.ignoresSafeArea())
            .navigationTitle("PixelWrapped")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .fullScreenCover(isPresented: $showStory) {
                WrappedStoryView(data: data)
            }
            .sheet(isPresented: $showShareSheet) {
                if let shareImage {
                    ShareActivitySheet(items: [shareImage, "My PixelWrapped \(data.periodLabel) https://www.pixelmusic.me/wrapped"])
                }
            }
        }
    }

    @MainActor
    private func renderAndShare() {
        let renderer = ImageRenderer(
            content: WrappedPosterCard(data: data, scheme: scheme)
                .frame(width: 360)
                .padding(20)
                .background(scheme.background)
        )
        renderer.scale = 3.0
        if let image = renderer.uiImage {
            shareImage = image
            showShareSheet = true
        }
    }
}

struct WrappedPosterCard: View {
    let data: WrappedData
    let scheme: PixelColorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("PIXEL WRAPPED")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .tracking(1.6)
                    .foregroundColor(scheme.onPrimaryContainer.opacity(0.8))
                Spacer()
                Text(data.periodLabel)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(scheme.onPrimaryContainer)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("\(data.totalMinutes)")
                    .font(.system(size: 54, weight: .heavy, design: .rounded))
                    .foregroundColor(scheme.onPrimaryContainer)
                Text("minutes listened")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundColor(scheme.onPrimaryContainer.opacity(0.85))
            }

            HStack(spacing: 12) {
                statChip(value: "\(data.activeDays)", label: "Active days")
                statChip(value: "\(data.longestStreakDays)d", label: "Streak")
                statChip(value: data.peakHourFormatted, label: "Peak hour")
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(data.personality.rawValue)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundColor(scheme.onPrimaryContainer)
                Text(data.personality.subtitle)
                    .font(.system(size: 13, design: .rounded))
                    .foregroundColor(scheme.onPrimaryContainer.opacity(0.8))
            }

            if let top = data.topSongs.first {
                HStack(spacing: 10) {
                    ArtworkView(url: top.artworkURL.flatMap(URL.init(string:)), cornerRadius: 12)
                        .frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Top song")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .foregroundColor(scheme.onPrimaryContainer.opacity(0.7))
                        Text("\(top.title) · \(top.subtitle)")
                            .font(.system(size: 13.5, weight: .bold, design: .rounded))
                            .foregroundColor(scheme.onPrimaryContainer)
                            .lineLimit(1)
                    }
                }
            }

            Text("pixelmusic.me/wrapped")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundColor(scheme.onPrimaryContainer.opacity(0.7))
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .padding(22)
        .background(
            LinearGradient(
                colors: [scheme.primaryContainer, scheme.secondaryContainer],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
    }

    private func statChip(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundColor(scheme.onPrimaryContainer)
            Text(label)
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .foregroundColor(scheme.onPrimaryContainer.opacity(0.75))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color.white.opacity(scheme.isDark ? 0.08 : 0.4))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct WrappedStoryView: View {
    let data: WrappedData
    @Environment(\.pixelScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    var body: some View {
        ZStack(alignment: .topTrailing) {
            TabView(selection: $page) {
                ForEach(data.availableCards) { card in
                    let copy = details(card)
                    storySlide(title: copy.0, big: copy.1, sub: copy.2).tag(card.rawValue)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .background(
                LinearGradient(
                    colors: [scheme.primaryContainer, scheme.background],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
            )

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(scheme.onSurface)
                    .frame(width: 38, height: 38)
                    .background(scheme.surfaceContainerHigh.opacity(0.8))
                    .clipShape(Circle())
            }
            .padding(20)
        }
    }

    private func details(_ card: WrappedCardType) -> (String, String, String) {
        func ranking(_ values: [WrappedTopItem]) -> String {
            values.prefix(5).enumerated().map { "\($0.offset + 1). \($0.element.title)" }.joined(separator: "\n")
        }
        switch card {
        case .intro: return ("PixelWrapped", data.periodLabel, "\(data.totalPlays) plays across \(data.activeDays) days")
        case .minutes: return ("Time in music", "\(data.totalMinutes) min", "\(data.totalSessions) sessions")
        case .topSong: return ("Top song", data.topSongs.first?.title ?? "", data.topSongs.first?.subtitle ?? "")
        case .topSongs: return ("Top songs", ranking(data.topSongs), "\(data.uniqueSongs) songs played")
        case .topArtist: return ("Top artist", data.topArtists.first?.title ?? "", "\(data.topArtists.first?.minutes ?? 0) minutes")
        case .topArtists: return ("Top artists", ranking(data.topArtists), "\(data.uniqueArtists) artists played")
        case .topAlbums: return ("Top albums", ranking(data.topAlbums), data.periodLabel)
        case .genres: return ("Estimated sound profile", data.topGenres.first?.name ?? "", "Based on track names and listening times")
        case .clock: return ("Peak listening hour", data.peakHourFormatted, "Busiest day · \(data.loudestWeekday)")
        case .habits: return ("Longest streak", "\(data.longestStreakDays) days", "Longest session · \(data.longestSessionMinutes) minutes")
        case .personality: return ("Listening personality", data.personality.rawValue, data.personality.subtitle)
        case .summary: return ("Your \(data.periodLabel)", "\(data.uniqueSongs) songs", "\(data.totalMinutes) minutes · \(data.uniqueArtists) artists")
        }
    }

    private func storySlide(title: String, big: String, sub: String) -> some View {
        VStack(spacing: 16) {
            Spacer()
            Text(title.uppercased())
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .tracking(1.4)
                .foregroundColor(scheme.primary)
            Text(big)
                .font(.system(size: 40, weight: .heavy, design: .rounded))
                .minimumScaleFactor(0.45)
                .lineLimit(8)
                .foregroundColor(scheme.onSurface)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Text(sub)
                .font(.system(size: 17, weight: .medium, design: .rounded))
                .foregroundColor(scheme.onSurfaceVariant)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            Spacer()
            Text("pixelmusic.me/wrapped")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundColor(scheme.onSurfaceVariant.opacity(0.75))
                .padding(.bottom, 56)
        }
    }
}

struct ShareActivitySheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
