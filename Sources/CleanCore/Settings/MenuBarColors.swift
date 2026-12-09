import Foundation

/// The colour of the app's menu-bar icon in one level of free space (`MenuBarColors`). Saved as text: "menuBar", a
/// named colour such as "orange", or "#RRGGBB".
public enum MenuBarColor: Sendable, Equatable, Hashable {
    /// The menu bar's own colours: black or white, the way macOS draws a template image.
    case menuBar
    /// One of macOS's named colours, which adapt to light and dark.
    case named(Named)
    /// A colour of the user's own, as "#RRGGBB" in sRGB.
    case custom(String)

    public enum Named: String, CaseIterable, Sendable {
        case red, orange, yellow, green, mint, teal, cyan, blue, indigo, purple, pink, brown, gray

        /// "Orange".
        public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    }

    /// From its saved text; nil for text this version doesn't know, so the level keeps its standard colour.
    public init?(text: String) {
        if text == "menuBar" {
            self = .menuBar
        } else if let named = Named(rawValue: text) {
            self = .named(named)
        } else if let hex = Self.normalizedHex(text) {
            self = .custom(hex)
        } else {
            return nil
        }
    }

    /// A custom colour from red, green and blue in 0...1 (clamped).
    public init(red: Double, green: Double, blue: Double) {
        func byte(_ value: Double) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
        self = .custom(String(format: "#%02X%02X%02X", byte(red), byte(green), byte(blue)))
    }

    public var text: String {
        switch self {
        case .menuBar: "menuBar"
        case .named(let named): named.rawValue
        case .custom(let hex): hex
        }
    }

    /// A custom colour's red, green and blue in 0...1; nil for the others.
    public var rgb: (red: Double, green: Double, blue: Double)? {
        guard case .custom(let hex) = self, let value = Int(hex.dropFirst(), radix: 16) else { return nil }
        return (Double((value >> 16) & 0xFF) / 255, Double((value >> 8) & 0xFF) / 255, Double(value & 0xFF) / 255)
    }

    /// "#RRGGBB" in upper case, from "#rrggbb" or "#RRGGBB"; nil for anything else.
    private static func normalizedHex(_ text: String) -> String? {
        guard text.count == 7, text.first == "#" else { return nil }
        let digits = text.dropFirst()
        guard digits.allSatisfy(\.isHexDigit) else { return nil }
        return "#" + digits.uppercased()
    }
}

/// The menu-bar icon's colour in each level of free space. Standard: the menu bar's own colours while there is
/// enough space, orange below the low-space warning, red under half of it.
public struct MenuBarColors: Sendable, Equatable, Codable {
    public enum Level: String, CaseIterable, Sendable {
        /// Free space at or above the low-space warning (or not known yet).
        case normal
        /// Below the warning.
        case low
        /// Below half the warning.
        case veryLow
    }

    public static let standard = MenuBarColors()

    public var normal: MenuBarColor
    public var low: MenuBarColor
    public var veryLow: MenuBarColor

    public init(normal: MenuBarColor = .menuBar, low: MenuBarColor = .named(.orange), veryLow: MenuBarColor = .named(.red)) {
        self.normal = normal
        self.low = low
        self.veryLow = veryLow
    }

    public subscript(level: Level) -> MenuBarColor {
        get {
            switch level {
            case .normal: normal
            case .low: low
            case .veryLow: veryLow
            }
        }
        set {
            switch level {
            case .normal: normal = newValue
            case .low: low = newValue
            case .veryLow: veryLow = newValue
            }
        }
    }

    private enum CodingKeys: String, CodingKey {
        case normal, low, veryLow
    }

    /// A missing level, or one whose text this version doesn't know, keeps its standard colour.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        var colors = MenuBarColors.standard
        for (key, level) in [(CodingKeys.normal, Level.normal), (.low, .low), (.veryLow, .veryLow)] {
            if let text = try container.decodeIfPresent(String.self, forKey: key), let color = MenuBarColor(text: text) {
                colors[level] = color
            }
        }
        self = colors
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(normal.text, forKey: .normal)
        try container.encode(low.text, forKey: .low)
        try container.encode(veryLow.text, forKey: .veryLow)
    }
}
