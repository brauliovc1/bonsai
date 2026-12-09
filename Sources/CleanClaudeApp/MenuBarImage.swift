import AppKit
import CleanAppModel
import CleanCore

/// The menu-bar label as one image: the bonsai glyph and, after it, a thin rounded bar filled with what Bonsai can
/// free, on the Overview bar's scale (`MenuBarModel.fillFraction`): empty when there is nothing to prune. Used space
/// Bonsai can't free isn't drawn.
///
/// A MenuBarExtra label is drawn as a template image unless its image says otherwise, and a template has no
/// colour. So in the normal state the image is a template (the menu bar tints it for its light or dark
/// look); below the low-space warning it is not, and the drawing picks its own ink: the label colour of
/// the appearance it is drawn in (the drawing handler runs at draw time, in the status item's appearance)
/// with the whole bar in system orange, or red under half the warning, so the warning shows even when there is
/// little to free.
///
/// Those are the standard colours (`MenuBarColors.standard`); Settings can give each level its own, a named macOS
/// colour, a custom one, or the menu bar's own colours, which draws the image as a template at that level too.
///
/// With the bar turned off in Settings (`showsBar` false), the image is the tree alone, narrower in a full menu bar,
/// and a level with a colour colours the tree itself.
enum MenuBarImage {
    static let glyphSize: CGFloat = 16
    static let gap: CGFloat = 3
    static let barSize = CGSize(width: 28, height: 6)
    static let size = NSSize(width: glyphSize + gap + barSize.width, height: glyphSize)
    /// The tree alone.
    static let treeOnlySize = NSSize(width: glyphSize, height: glyphSize)

    static func make(
        fraction: Double, level: MenuBarModel.Level, showsBar: Bool, colors: MenuBarColors, description: String
    ) -> NSImage {
        let tint = color(of: colors[colorLevel(of: level)])
        let isTemplate = tint == nil
        let fill = min(max(fraction, 0), 1)
        let image = NSImage(size: showsBar ? size : treeOnlySize, flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let ink = isTemplate ? CGColor(gray: 0, alpha: 1) : NSColor.labelColor.cgColor
            // Resolved here, at draw time, so a named colour takes the status item's light or dark look.
            let tintColor = tint?.cgColor
            if showsBar {
                draw(in: context, ink: ink, barColor: tintColor ?? ink, fill: fill)
            } else {
                drawTree(in: context, ink: tintColor ?? ink)
            }
            return true
        }
        image.isTemplate = isTemplate
        image.accessibilityDescription = description
        return image
    }

    /// A level's colour as AppKit draws it; nil for the menu bar's own colours (a template image).
    static func color(of color: MenuBarColor) -> NSColor? {
        switch color {
        case .menuBar: return nil
        case .named(let named): return systemColor(named)
        case .custom:
            guard let rgb = color.rgb else { return nil }
            return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
        }
    }

    /// Free space not known yet draws like enough space: an empty bar.
    static func colorLevel(of level: MenuBarModel.Level) -> MenuBarColors.Level {
        switch level {
        case .unknown, .normal: .normal
        case .low: .low
        case .veryLow: .veryLow
        }
    }

    private static func systemColor(_ named: MenuBarColor.Named) -> NSColor {
        switch named {
        case .red: .systemRed
        case .orange: .systemOrange
        case .yellow: .systemYellow
        case .green: .systemGreen
        case .mint: .systemMint
        case .teal: .systemTeal
        case .cyan: .systemCyan
        case .blue: .systemBlue
        case .indigo: .systemIndigo
        case .purple: .systemPurple
        case .pink: .systemPink
        case .brown: .systemBrown
        case .gray: .systemGray
        }
    }

    /// Glyph at the left, bar centred on the right, in a flipped context of `size`. `barColor` is the ink normally and
    /// the warning colour when space is low: then the track and the outline take it too.
    private static func draw(in context: CGContext, ink: CGColor, barColor: CGColor, fill: Double) {
        drawTree(in: context, ink: ink)

        let warning = barColor != ink
        let bar = CGRect(
            x: glyphSize + gap, y: (glyphSize - barSize.height) / 2, width: barSize.width, height: barSize.height
        )
        let radius = barSize.height / 2
        let track = CGPath(roundedRect: bar, cornerWidth: radius, cornerHeight: radius, transform: nil)
        context.saveGState()
        context.addPath(track)
        context.clip()
        context.setFillColor(barColor.copy(alpha: barColor.alpha * (warning ? 0.35 : 0.2)) ?? barColor)
        context.fill(bar)
        context.setFillColor(barColor)
        context.fill(CGRect(x: bar.minX, y: bar.minY, width: bar.width * fill, height: bar.height))
        context.restoreGState()

        let outline = CGPath(
            roundedRect: bar.insetBy(dx: 0.5, dy: 0.5), cornerWidth: radius - 0.5, cornerHeight: radius - 0.5,
            transform: nil
        )
        context.addPath(outline)
        context.setStrokeColor(barColor.copy(alpha: barColor.alpha * (warning ? 0.9 : 0.6)) ?? barColor)
        context.setLineWidth(1)
        context.strokePath()
    }

    /// The bonsai glyph in the `glyphSize` square at the left.
    private static func drawTree(in context: CGContext, ink: CGColor) {
        context.saveGState()
        let scale = glyphSize / BonsaiGlyph.grid
        context.scaleBy(x: scale, y: scale)
        context.addPath(BonsaiGlyph.silhouette())
        context.setFillColor(ink)
        context.fillPath()
        context.restoreGState()
    }
}
