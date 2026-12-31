import SwiftUI
import UIKit

/// Mirrors PixelMusic Android's exact Material 3 palettes (Sage, Sunset Orange, Purple Pink).
struct PixelColorScheme: Equatable {
    let primary: Color
    let onPrimary: Color
    let primaryContainer: Color
    let onPrimaryContainer: Color
    let secondaryContainer: Color
    let onSecondaryContainer: Color
    let tertiary: Color
    let background: Color
    let surface: Color
    let surfaceContainerLow: Color
    let surfaceContainer: Color
    let surfaceContainerHigh: Color
    let onSurface: Color
    let onSurfaceVariant: Color
    let outlineVariant: Color
    let isDark: Bool

    static func resolve(palette: AppPalette, colorScheme: ColorScheme) -> PixelColorScheme {
        let dark = colorScheme == .dark
        switch palette {
        case .sage:
            return dark ? sageDark : sageLight
        case .orange:
            return dark ? orangeDark : orangeLight
        case .purple:
            return dark ? purpleDark : purpleLight
        }
    }

    static let sageDark = PixelColorScheme(
        primary: Color(hex: 0x7CDAA3),
        onPrimary: Color(hex: 0x003820),
        primaryContainer: Color(hex: 0x1B5035),
        onPrimaryContainer: Color(hex: 0xB8F3CD),
        secondaryContainer: Color(hex: 0x324B3D),
        onSecondaryContainer: Color(hex: 0xCBE6D4),
        tertiary: Color(hex: 0x8CD0DE),
        background: Color(hex: 0x101512),
        surface: Color(hex: 0x101512),
        surfaceContainerLow: Color(hex: 0x161C19),
        surfaceContainer: Color(hex: 0x1A201D),
        surfaceContainerHigh: Color(hex: 0x252B27),
        onSurface: Color(hex: 0xDEE3DF),
        onSurfaceVariant: Color(hex: 0xBFC9C2),
        outlineVariant: Color(hex: 0x3E4943),
        isDark: true
    )

    static let sageLight = PixelColorScheme(
        primary: Color(hex: 0x23764F),
        onPrimary: Color(hex: 0xFFFFFF),
        primaryContainer: Color(hex: 0xB8F3CD),
        onPrimaryContainer: Color(hex: 0x002112),
        secondaryContainer: Color(hex: 0xCEE7D6),
        onSecondaryContainer: Color(hex: 0x092015),
        tertiary: Color(hex: 0x33656E),
        background: Color(hex: 0xF6FAF7),
        surface: Color(hex: 0xF6FAF7),
        surfaceContainerLow: Color(hex: 0xF0F5F1),
        surfaceContainer: Color(hex: 0xEAF0EB),
        surfaceContainerHigh: Color(hex: 0xE4EAE5),
        onSurface: Color(hex: 0x181D1A),
        onSurfaceVariant: Color(hex: 0x3E4943),
        outlineVariant: Color(hex: 0xC0C9C2),
        isDark: false
    )

    static let orangeDark = PixelColorScheme(
        primary: Color(hex: 0xF2A77A),
        onPrimary: Color(hex: 0x492208),
        primaryContainer: Color(hex: 0x6F3612),
        onPrimaryContainer: Color(hex: 0xFFD9C5),
        secondaryContainer: Color(hex: 0x544136),
        onSecondaryContainer: Color(hex: 0xF7DCD0),
        tertiary: Color(hex: 0xE3C38A),
        background: Color(hex: 0x161210),
        surface: Color(hex: 0x161210),
        surfaceContainerLow: Color(hex: 0x1C1715),
        surfaceContainer: Color(hex: 0x211B19),
        surfaceContainerHigh: Color(hex: 0x2B2523),
        onSurface: Color(hex: 0xEFE0D9),
        onSurfaceVariant: Color(hex: 0xD1C3BC),
        outlineVariant: Color(hex: 0x4D443F),
        isDark: true
    )

    static let orangeLight = PixelColorScheme(
        primary: Color(hex: 0x914E22),
        onPrimary: Color(hex: 0xFFFFFF),
        primaryContainer: Color(hex: 0xFFD9C5),
        onPrimaryContainer: Color(hex: 0x331302),
        secondaryContainer: Color(hex: 0xF7DCD0),
        onSecondaryContainer: Color(hex: 0x27170E),
        tertiary: Color(hex: 0x6C5A30),
        background: Color(hex: 0xFFFFF8F6),
        surface: Color(hex: 0xFFFFF8F6),
        surfaceContainerLow: Color(hex: 0xFFFFF0EB),
        surfaceContainer: Color(hex: 0xFFFAEAE4),
        surfaceContainerHigh: Color(hex: 0xFFF4E4DE),
        onSurface: Color(hex: 0x211A17),
        onSurfaceVariant: Color(hex: 0x4D443F),
        outlineVariant: Color(hex: 0xD1C3BC),
        isDark: false
    )

    static let purpleDark = PixelColorScheme(
        primary: Color(hex: 0xD29FD7),
        onPrimary: Color(hex: 0x3E1A43),
        primaryContainer: Color(hex: 0x56255C),
        onPrimaryContainer: Color(hex: 0xF7D2FB),
        secondaryContainer: Color(hex: 0x4B3C4D),
        onSecondaryContainer: Color(hex: 0xE8D8EB),
        tertiary: Color(hex: 0xEDB1BF),
        background: Color(hex: 0x141015),
        surface: Color(hex: 0x141015),
        surfaceContainerLow: Color(hex: 0x1A151B),
        surfaceContainer: Color(hex: 0x1E1920),
        surfaceContainerHigh: Color(hex: 0x29232A),
        onSurface: Color(hex: 0xE7DFE6),
        onSurfaceVariant: Color(hex: 0xCCC2CD),
        outlineVariant: Color(hex: 0x4A424B),
        isDark: true
    )

    static let purpleLight = PixelColorScheme(
        primary: Color(hex: 0x7B4585),
        onPrimary: Color(hex: 0xFFFFFF),
        primaryContainer: Color(hex: 0xF7D2FB),
        onPrimaryContainer: Color(hex: 0x2C0734),
        secondaryContainer: Color(hex: 0xE8D8EB),
        onSecondaryContainer: Color(hex: 0x211323),
        tertiary: Color(hex: 0x784954),
        background: Color(hex: 0xFCF7FC),
        surface: Color(hex: 0xFCF7FC),
        surfaceContainerLow: Color(hex: 0xF5EEF6),
        surfaceContainer: Color(hex: 0xEFE7F0),
        surfaceContainerHigh: Color(hex: 0xE9E0EA),
        onSurface: Color(hex: 0x1E181E),
        onSurfaceVariant: Color(hex: 0x4A424B),
        outlineVariant: Color(hex: 0xCFC4D1),
        isDark: false
    )
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

/// Lightweight 24x24 album-art accent extractor mirroring Android's dynamic song tinting.
enum ArtworkPaletteExtractor {
    private static var cache: [String: UIColor] = [:]
    private static let lock = NSLock()

    static func clearCache() {
        lock.lock()
        cache.removeAll()
        lock.unlock()
    }

    static var cachedCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return cache.count
    }

    static func dominantColor(for image: UIImage, cacheKey: String?) -> UIColor {
        if let cacheKey {
            lock.lock()
            let hit = cache[cacheKey]
            lock.unlock()
            if let hit { return hit }
        }

        let side = 24
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let cgImage = image.cgImage,
              let context = CGContext(
                data: &pixels,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: side * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return UIColor(red: 0.14, green: 0.46, blue: 0.31, alpha: 1.0)
        }

        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))

        var rSum: Double = 0
        var gSum: Double = 0
        var bSum: Double = 0
        var weightSum: Double = 0

        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i]) / 255.0
            let g = Double(pixels[i + 1]) / 255.0
            let b = Double(pixels[i + 2]) / 255.0
            let maxC = max(r, max(g, b))
            let minC = min(r, min(g, b))
            let sat = maxC == 0 ? 0 : (maxC - minC) / maxC
            let lum = 0.299 * r + 0.587 * g + 0.114 * b
            // Prefer moderately saturated mid-tones over pure black/white borders.
            let weight = (lum > 0.08 && lum < 0.92) ? (0.35 + sat * 2.2) : 0.05
            rSum += r * weight
            gSum += g * weight
            bSum += b * weight
            weightSum += weight
        }

        let color: UIColor
        if weightSum > 0 {
            color = UIColor(
                red: CGFloat(rSum / weightSum),
                green: CGFloat(gSum / weightSum),
                blue: CGFloat(bSum / weightSum),
                alpha: 1.0
            )
        } else {
            color = UIColor(red: 0.14, green: 0.46, blue: 0.31, alpha: 1.0)
        }

        if let cacheKey {
            lock.lock()
            if cache.count > 96 { cache.removeAll() }
            cache[cacheKey] = color
            lock.unlock()
        }
        return color
    }
}

private struct PixelSchemeKey: EnvironmentKey {
    static let defaultValue: PixelColorScheme = .sageLight
}

extension EnvironmentValues {
    var pixelScheme: PixelColorScheme {
        get { self[PixelSchemeKey.self] }
        set { self[PixelSchemeKey.self] = newValue }
    }
}
