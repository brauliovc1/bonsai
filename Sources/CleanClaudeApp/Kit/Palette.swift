import AppKit
import CleanAppModel
import SwiftUI

/// Bonsai's colours: a misty garden of jade and moss, with bark, a celadon glaze and persimmon for what needs you.
/// Each has a light and a dark value. Colour only means something: jade can be freed or is ready, persimmon needs your
/// attention, blue is in use or information, ember is for destructive buttons and very low space only, stone is
/// neutral. Text colours clear WCAG AA (4.5:1) on the window, on a card and on their own tint in both appearances.
enum Palette {
    // MARK: - Status tones (words and icons)

    static let green = color(.green)
    static let orange = color(.orange)
    static let blue = color(.blue)
    static let red = color(.red)
    static let grey = color(.grey)

    static func color(_ tone: StatusTone) -> Color {
        Color(nsColor: nsColor(tone, alpha: 1, darkAlpha: 1))
    }

    /// The soft fill behind a chip or an icon of that tone.
    static func tint(_ tone: StatusTone) -> Color {
        Color(nsColor: nsColor(tone, alpha: 0.12, darkAlpha: 0.2))
    }

    // MARK: - Brand

    /// The accent: buttons, the selection, the can-go part of every bar. White text on it clears 4.5:1 in both
    /// appearances, so it stays the deep jade in dark mode too.
    static let jade = dynamic(light: 0x1F7F55, dark: 0x1D8457)
    /// Jade for words on the window or a card (the `green` tone).
    static let jadeText = color(.green)
    /// The bright jade of the foliage, for fills that carry no text.
    static let leaf = dynamic(light: 0x2F8A5E, dark: 0x3DAF78)
    /// A destructive button's fill (white text on it clears 4.5:1).
    static let emberFill = dynamic(light: 0xB3261E, dark: 0xA8261F)

    // MARK: - Surfaces

    /// The garden's background, top and bottom: a cool mist, a dark moss at night.
    static let mistTop = dynamic(light: 0xF4F8F5, dark: 0x121B17)
    static let mistBottom = dynamic(light: 0xE6EEE8, dark: 0x0C1310)
    /// The pale disc the tree stands against.
    static let disc = dynamic(light: 0xDCEAE0, dark: 0x18291F)

    /// A raised card: nearly white on the mist in light mode, a step lighter than the window in dark mode.
    static let card = Color(nsColor: NSColor(name: nil) { appearance in
        isDark(appearance) ? NSColor(white: 1, alpha: 0.055) : NSColor(white: 1, alpha: 0.78)
    })

    /// A card under Reduce Transparency: the same colour, opaque.
    static let cardOpaque = dynamic(light: 0xFBFDFB, dark: 0x1C2620)

    /// A card's or a panel's quiet background, a little lighter than the window in dark mode.
    static let surface = Color(nsColor: NSColor(name: nil) { appearance in
        isDark(appearance) ? NSColor(white: 1, alpha: 0.045) : NSColor(srgbRed: 0.12, green: 0.30, blue: 0.2, alpha: 0.05)
    })

    /// The hairline around a card.
    static let stroke = Color(nsColor: NSColor(name: nil) { appearance in
        isDark(appearance) ? NSColor(white: 1, alpha: 0.085) : NSColor(srgbRed: 0.08, green: 0.2, blue: 0.13, alpha: 0.09)
    })

    /// Secondary text that stays above 4.5:1 on the mist and on cards in both appearances (the system's secondary
    /// label is 3.8:1 on a light card).
    static let secondaryText = dynamic(light: 0x4A5850, dark: 0xA3B2A9)

    // MARK: - Bars

    /// A bar's fill by the menu bar's level rule: sage normally (used space is a fact, not an alarm), persimmon low,
    /// ember very low.
    static func level(_ level: MenuBarModel.Level) -> Color {
        switch level {
        case .low: orange
        case .veryLow: red
        case .normal, .unknown: slate
        }
    }

    /// Used space that stays: a grey sage, quieter than the jade so the part that can go reads first.
    static let slate = dynamic(light: 0x9CAAA2, dark: 0x4B5952)

    /// The empty track of a bar (free space).
    static let track = dynamic(light: 0xD7E2DA, dark: 0x27322C)

    /// The greens of the space that can go, one per category, largest first: the same hue, lighter as they shrink.
    static let moss: [Color] = [
        dynamic(light: 0x1F7F55, dark: 0x4CC38A),
        dynamic(light: 0x2E9466, dark: 0x3BAE78),
        dynamic(light: 0x4AA97A, dark: 0x2F9566),
        dynamic(light: 0x72BF95, dark: 0x267D55),
        dynamic(light: 0x9ED4B3, dark: 0x1F6646),
    ]

    static func moss(_ index: Int) -> Color { moss[min(max(index, 0), moss.count - 1)] }

    // MARK: - The tree

    static let padShadow = dynamic(light: 0x1C5A3D, dark: 0x0C3323)
    static let padBody = dynamic(light: 0x2C8A5C, dark: 0x2A7D55)
    static let padLight = dynamic(light: 0x74C493, dark: 0x5DB584)
    static let padGlow = dynamic(light: 0xB4E3C4, dark: 0x8FD6AA)
    /// A pad with nothing to free: smaller, quieter, neatly kept.
    static let padTidy = dynamic(light: 0x5F8F73, dark: 0x3F6B53)
    static let bark = dynamic(light: 0x7B5841, dark: 0x8D6A50)
    static let barkDark = dynamic(light: 0x523A2A, dark: 0x5A4232)
    static let barkLight = dynamic(light: 0x9C7A60, dark: 0xA88569)
    static let glazeTop = dynamic(light: 0xA6D2C0, dark: 0x5E9C87)
    static let glazeBottom = dynamic(light: 0x6CA48F, dark: 0x386A59)
    static let soil = dynamic(light: 0x4E7A3E, dark: 0x3E6832)

    // MARK: - Helpers

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = isDark(appearance) ? dark : light
            return NSColor(srgbRed: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                           blue: Double(hex & 0xFF) / 255, alpha: 1)
        })
    }

    /// Light and dark values: darker in light mode and brighter in dark mode than the system colors, so words in
    /// them read on the window's background. Light values clear 4.5:1 on their own 12% tint (a chip) and on a card.
    private static func values(_ tone: StatusTone) -> (light: UInt32, dark: UInt32) {
        switch tone {
        case .green: (0x17663F, 0x74D9A6)
        case .orange: (0xA4441A, 0xFF9C6E)
        case .blue: (0x0B5CAD, 0x7AB2FF)
        case .red: (0xB3261E, 0xFF7A70)
        case .grey: (0x55625B, 0xA9B5AE)
        }
    }

    private static func nsColor(_ tone: StatusTone, alpha: Double, darkAlpha: Double) -> NSColor {
        let pair = values(tone)
        return NSColor(name: nil) { appearance in
            let dark = isDark(appearance)
            let hex = dark ? pair.dark : pair.light
            return NSColor(srgbRed: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                           blue: Double(hex & 0xFF) / 255, alpha: dark ? darkAlpha : alpha)
        }
    }

    static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }
}
