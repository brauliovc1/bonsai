import AppKit
import CleanAppModel
import SwiftUI

/// The app's colors (PLAN §8.1), each with a light and a dark value, so text stays readable on both. Color only
/// means something: green can be freed or is ready, orange needs your attention, blue is in use or information,
/// red is for destructive buttons and very low space only, grey is neutral.
enum Palette {
    static let green = color(.green)
    static let orange = color(.orange)
    static let blue = color(.blue)
    static let red = color(.red)
    static let grey = color(.grey)

    /// A card's or a panel's quiet background, a little lighter than the window in dark mode.
    static let surface = Color(nsColor: NSColor(name: nil) { appearance in
        isDark(appearance) ? NSColor(white: 1, alpha: 0.05) : NSColor(white: 0, alpha: 0.035)
    })

    /// The hairline around a card.
    static let stroke = Color(nsColor: NSColor(name: nil) { appearance in
        isDark(appearance) ? NSColor(white: 1, alpha: 0.09) : NSColor(white: 0, alpha: 0.08)
    })

    static func color(_ tone: StatusTone) -> Color {
        Color(nsColor: nsColor(tone, alpha: 1, darkAlpha: 1))
    }

    /// The soft fill behind a chip or an icon of that tone.
    static func tint(_ tone: StatusTone) -> Color {
        Color(nsColor: nsColor(tone, alpha: 0.13, darkAlpha: 0.22))
    }

    /// A bar's fill by the menu bar's level rule: slate normally (used space is a fact, not an alarm), orange low,
    /// red very low.
    static func level(_ level: MenuBarModel.Level) -> Color {
        switch level {
        case .low: orange
        case .veryLow: red
        case .normal, .unknown: slate
        }
    }

    /// Used space in the bars: the slate of the icon's pot, quieter than the accent so the green part reads first.
    static let slate = dynamic(light: (0.49, 0.56, 0.64), dark: (0.37, 0.43, 0.51))

    /// The empty track of a bar (free space).
    static let track = dynamic(light: (0.89, 0.90, 0.92), dark: (0.23, 0.24, 0.26))

    /// Secondary text that stays above 4.5:1 on cards in light mode (the system's secondary label is 3.8:1 there).
    static let secondaryText = dynamic(light: (0.37, 0.38, 0.41), dark: (0.63, 0.65, 0.67))

    /// A raised card: white on the window in light mode, a step lighter than the window in dark mode.
    static let card = Color(nsColor: NSColor(name: nil) { appearance in
        isDark(appearance) ? NSColor(white: 1, alpha: 0.06) : NSColor(white: 1, alpha: 0.92)
    })

    /// The greens that fill the space bar, one per category, largest first: the same hue, lighter as they shrink.
    static let moss: [Color] = [
        dynamic(light: (0.10, 0.43, 0.22), dark: (0.43, 0.84, 0.54)),
        dynamic(light: (0.18, 0.54, 0.31), dark: (0.33, 0.73, 0.44)),
        dynamic(light: (0.31, 0.65, 0.42), dark: (0.25, 0.61, 0.36)),
        dynamic(light: (0.49, 0.76, 0.57), dark: (0.19, 0.49, 0.29)),
        dynamic(light: (0.67, 0.85, 0.72), dark: (0.15, 0.39, 0.23)),
    ]

    static func moss(_ index: Int) -> Color { moss[min(max(index, 0), moss.count - 1)] }

    private static func dynamic(light: RGB, dark: RGB) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let rgb = isDark(appearance) ? dark : light
            return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
        })
    }

    private typealias RGB = (red: Double, green: Double, blue: Double)

    /// Light and dark values: darker in light mode and brighter in dark mode than the system colors, so words in
    /// them read on the window's background. Light values clear 4.5:1 on their own 13% tint (a chip) and on a card.
    private static func values(_ tone: StatusTone) -> (light: RGB, dark: RGB) {
        switch tone {
        case .green: ((0.10, 0.43, 0.22), (0.43, 0.84, 0.54))
        case .orange: ((0.61, 0.31, 0.00), (1.00, 0.64, 0.25))
        case .blue: ((0.00, 0.36, 0.74), (0.40, 0.67, 1.00))
        case .red: ((0.72, 0.13, 0.12), (1.00, 0.42, 0.38))
        case .grey: ((0.37, 0.38, 0.41), (0.66, 0.66, 0.70))
        }
    }

    private static func nsColor(_ tone: StatusTone, alpha: Double, darkAlpha: Double) -> NSColor {
        let pair = values(tone)
        return NSColor(name: nil) { appearance in
            let dark = isDark(appearance)
            let rgb = dark ? pair.dark : pair.light
            return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: dark ? darkAlpha : alpha)
        }
    }

    private static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }
}
