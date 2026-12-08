import Foundation

/// A colour's light and dark sRGB values, as 0xRRGGBB.
public struct AppearancePair: Sendable, Hashable {
    public let light: UInt32
    public let dark: UInt32

    public init(light: UInt32, dark: UInt32) {
        self.light = light
        self.dark = dark
    }

    public func value(dark isDark: Bool) -> UInt32 { isDark ? dark : light }
}

extension StatusTone {
    /// The tone's colour for words and icons: darker in light mode and brighter in dark mode than the system colours,
    /// so words in them read on the window, on a card and on the tone's own tint (a chip).
    public var words: AppearancePair {
        switch self {
        case .green: AppearancePair(light: 0x17663F, dark: 0x74D9A6)
        case .orange: AppearancePair(light: 0xA4441A, dark: 0xFF9C6E)
        case .blue: AppearancePair(light: 0x0B5CAD, dark: 0x7AB2FF)
        case .red: AppearancePair(light: 0xB3261E, dark: 0xFF7A70)
        case .grey: AppearancePair(light: 0x55625B, dark: 0xA9B5AE)
        }
    }

    /// How much of the tone's colour the soft fill behind a chip or a badge carries, in light and in dark mode.
    public static let tintAlpha = (light: 0.12, dark: 0.2)
}

/// The surfaces the palette's words sit on, and the quiet words themselves.
public enum SurfaceColors {
    /// A card under Reduce Transparency. On a selected row a chip or a badge keeps a pill of this colour under its
    /// tint, so its words read the same on the selection as on a card.
    public static let cardOpaque = AppearancePair(light: 0xFBFDFB, dark: 0x1C2620)
    /// Secondary text that stays above 4.5:1 on the window and on cards (the system's secondary label is 3.8:1 on a
    /// light card).
    public static let secondaryText = AppearancePair(light: 0x4A5850, dark: 0xA3B2A9)
    /// How much of the secondary text colour a neutral badge's fill carries (a worktree kind: "sibling").
    public static let neutralBadgeAlpha = 0.15
}

/// WCAG 2 contrast between sRGB colours (0xRRGGBB), and one colour laid over another.
public enum Contrast {
    /// From 1 (the same) to 21 (black on white). Words need 4.5 (WCAG AA); icons and other shapes need 3.
    public static func ratio(_ first: UInt32, _ second: UInt32) -> Double {
        let (a, b) = (luminance(first), luminance(second))
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// `top` at `alpha` laid over the opaque `bottom`, as one opaque colour.
    public static func blend(_ top: UInt32, alpha: Double, over bottom: UInt32) -> UInt32 {
        func channel(_ shift: UInt32) -> UInt32 {
            let t = Double((top >> shift) & 0xFF), b = Double((bottom >> shift) & 0xFF)
            return UInt32((t * alpha + b * (1 - alpha)).rounded()) << shift
        }
        return channel(16) | channel(8) | channel(0)
    }

    /// Relative luminance.
    static func luminance(_ color: UInt32) -> Double {
        func linear(_ shift: UInt32) -> Double {
            let c = Double((color >> shift) & 0xFF) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
    }
}
