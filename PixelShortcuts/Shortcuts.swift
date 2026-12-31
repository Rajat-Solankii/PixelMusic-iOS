import WidgetKit
import SwiftUI
import AppIntents

enum Destination: String, AppEnum {
    case library, search, explore, wrapped
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Page"
    static var caseDisplayRepresentations: [Destination: DisplayRepresentation] = [
        .library: "Library", .search: "Search", .explore: "Explore", .wrapped: "PixelWrapped"
    ]
    var symbol: String {
        switch self {
        case .library: return "music.note.list"
        case .search: return "magnifyingglass"
        case .explore: return "dot.radiowaves.left.and.right"
        case .wrapped: return "sparkles"
        }
    }
}

struct ShortcutIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Edit PixelMusic shortcut"
    @Parameter(title: "Open", default: .library) var destination: Destination
    @Parameter(title: "Use purple", default: false) var purple: Bool
}

struct ShortcutEntry: TimelineEntry {
    let date = Date()
    let target: Destination
    let purple: Bool
}

struct ShortcutsProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ShortcutEntry { ShortcutEntry(target: .library, purple: false) }
    func snapshot(for configuration: ShortcutIntent, in context: Context) async -> ShortcutEntry {
        ShortcutEntry(target: configuration.destination, purple: configuration.purple)
    }
    func timeline(for configuration: ShortcutIntent, in context: Context) async -> Timeline<ShortcutEntry> {
        let item = await snapshot(for: configuration, in: context)
        return Timeline(entries: [item], policy: .never)
    }
}

@main
struct PixelShortcuts: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "PixelShortcut", intent: ShortcutIntent.self, provider: ShortcutsProvider()) { entry in
            VStack(alignment: .leading, spacing: 8) {
                Label("PixelMusic", systemImage: "waveform").font(.caption.bold())
                Spacer()
                Image(systemName: entry.target.symbol).font(.largeTitle)
                Text(entry.target == .wrapped ? "PixelWrapped" : entry.target.rawValue.capitalized)
                    .font(.headline).lineLimit(1).minimumScaleFactor(0.65)
            }.frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white)
            .containerBackground(for: .widget) {
                LinearGradient(colors: [entry.purple ? .purple : .teal, .black], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            .widgetURL(URL(string: "pixelmusic://" + entry.target.rawValue))
        }
        .configurationDisplayName("PixelMusic shortcut")
        .description("Open a favourite page in PixelMusic.")
        .supportedFamilies([.systemSmall])
    }
}
