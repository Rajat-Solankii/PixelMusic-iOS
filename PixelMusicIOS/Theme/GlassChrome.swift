import SwiftUI
import UIKit

/// Rounded frosted glass background mirroring PixelMusic's milky M3 Expressive glass chrome (no hairline border).
struct FrostedGlassBackground: View {
    let tint: Color
    let enabled: Bool

    var body: some View {
        ZStack {
            if enabled {
                Rectangle()
                    .fill(.ultraThinMaterial)
                tint.opacity(0.62)
            } else {
                tint
            }
        }
    }
}

struct RoundedPillPressStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

enum Haptics {
    static func tick() {
        let gen = UIImpactFeedbackGenerator(style: .light)
        gen.impactOccurred()
    }

    static func confirm() {
        let gen = UINotificationFeedbackGenerator()
        gen.notificationOccurred(.success)
    }
}

struct ArtworkView: View {
    let url: URL?
    var cornerRadius: CGFloat = 14
    var placeholderIcon: String = "music.note"

    @Environment(\.pixelScheme) private var scheme

    var body: some View {
        Group {
            if let url, url.isFileURL, let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if let url {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    case .failure, .empty:
                        placeholder
                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    private var placeholder: some View {
        ZStack {
            scheme.surfaceContainerHigh
            Image(systemName: placeholderIcon)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(scheme.onSurfaceVariant.opacity(0.75))
        }
    }
}

struct SectionHeaderView: View {
    let title: String
    var subtitle: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    @Environment(\.pixelScheme) private var scheme

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(scheme.onSurface)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .foregroundColor(scheme.onSurfaceVariant)
                }
            }
            Spacer()
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundColor(scheme.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(scheme.surfaceContainer)
                        .clipShape(Capsule())
                }
                .buttonStyle(RoundedPillPressStyle())
            }
        }
    }
}
