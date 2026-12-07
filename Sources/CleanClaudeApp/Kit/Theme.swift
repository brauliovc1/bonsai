import CleanAppModel
import SwiftUI

/// Bonsai's type: New York, the system serif, for the numbers and headlines that carry a screen; SF Pro for everything
/// you read and click. Numbers use tabular digits so they don't jitter when they change.
enum BonsaiFont {
    static func display(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    /// The Overview's number.
    static let hero = display(66)
    /// A screen's headline ("8 can go").
    static let pageTitle = display(28)
    /// A sheet's title.
    static let sheetTitle = display(23)
    /// A section's or a repo's name.
    static let section = display(17)
    /// A size on a category row or a card.
    static let rowNumber = display(20)
    /// A size in a list row.
    static let listNumber = display(14)
}

// MARK: - Backgrounds and surfaces

/// The garden behind every screen: a cool mist from top to bottom (a dark moss at night). Under Increase Contrast it is
/// the plain window colour, so cards and text keep their full contrast.
struct GardenBackground: View {
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Group {
            if contrast == .increased {
                Color(nsColor: .windowBackgroundColor)
            } else {
                LinearGradient(colors: [Palette.mistTop, Palette.mistBottom], startPoint: .top, endPoint: .bottom)
            }
        }
        .ignoresSafeArea(.container, edges: .vertical)
    }
}

/// A card: the translucent surface on the mist (opaque under Reduce Transparency) and a hairline (stronger under
/// Increase Contrast).
struct CardSurface: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        content
            .background(reduceTransparency ? Palette.cardOpaque : Palette.card, in: shape)
            .overlay(shape.strokeBorder(contrast == .increased ? Color.primary.opacity(0.4) : Palette.stroke))
    }
}

extension View {
    /// A card at the given level: 20 for a screen's sections, 14 for something inside one.
    func cardSurface(cornerRadius: CGFloat = 20) -> some View {
        modifier(CardSurface(cornerRadius: cornerRadius))
    }

    /// The garden behind a screen.
    func gardenBackground() -> some View {
        background { GardenBackground() }
    }

    /// Liquid Glass on macOS 26 and later; a material before. The system makes both opaque under Reduce Transparency.
    @ViewBuilder
    func bonsaiGlass(in shape: some Shape) -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.regularMaterial, in: shape)
        }
    }

    /// The one primary action of a screen or a sheet: prominent glass in jade (a filled button before macOS 26).
    func prominentButton(tint: Color = Palette.jade) -> some View {
        modifier(ProminentButtonStyle(tint: tint))
    }

    /// A secondary action that sits on the content (a repo's "Remove 3", a card's button): glass, or bordered before.
    func glassButton() -> some View {
        modifier(GlassButtonStyle())
    }
}

private struct ProminentButtonStyle: ViewModifier {
    let tint: Color

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.buttonStyle(.glassProminent).tint(tint)
        } else {
            content.buttonStyle(.borderedProminent).tint(tint)
        }
    }
}

private struct GlassButtonStyle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.buttonStyle(.glass)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}

// MARK: - Icon tiles

/// A category's, a sheet's or an empty state's icon: its symbol on a soft pad, the shape of the tree's foliage.
struct IconTile: View {
    let systemImage: String
    var tone: StatusTone = .green
    var size: CGFloat = 38

    var body: some View {
        ZStack {
            FittedPadShape(seed: systemImage.count)
                .fill(Palette.tint(tone))
            Image(systemName: systemImage)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(Palette.color(tone))
                .offset(y: size * 0.04)
        }
        .frame(width: size * 1.2, height: size)
        .accessibilityHidden(true)
    }
}

/// A pad scaled to fit its frame whole (a `PadShape`'s bumps rise above the rectangle it is given).
struct FittedPadShape: Shape {
    let seed: Int

    func path(in rect: CGRect) -> Path {
        let raw = PadShape(seed: seed).path(in: CGRect(x: 0, y: 0, width: 100, height: 60))
        let bounds = raw.boundingRect
        let scale = min(rect.width / bounds.width, rect.height / bounds.height)
        let transform = CGAffineTransform(translationX: -bounds.midX, y: -bounds.midY)
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: rect.midX, y: rect.midY))
        return raw.applying(transform)
    }
}

/// A cloud-pruned pad: a flat body with rounded bumps along its top, the same for the same seed.
struct PadShape: Shape {
    let seed: Int

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRoundedRect(
            in: CGRect(x: rect.minX + rect.width * 0.05, y: rect.midY - rect.height * 0.14,
                       width: rect.width * 0.9, height: rect.height * 0.56),
            cornerSize: CGSize(width: rect.height * 0.28, height: rect.height * 0.28)
        )
        for bump in Self.bumps(seed: seed, in: rect) { path.addEllipse(in: bump) }
        return path
    }

    /// The bumps along the top, left to right.
    static func bumps(seed: Int, in rect: CGRect) -> [CGRect] {
        var generator = SeededGenerator(seed: UInt64(truncatingIfNeeded: seed &* 7919 &+ 17))
        let count = 7
        return (0..<count).map { index in
            let t = Double(index) / Double(count - 1)
            let angle = Double.pi * (1.06 + 0.88 * t)
            let jitter = Double.random(in: 0.82...1.1, using: &generator)
            let x = rect.midX + cos(angle) * rect.width * 0.37
            let y = rect.midY + sin(angle) * rect.height * 0.4
            let radius = rect.height * (index == count / 2 ? 0.4 : 0.33) * jitter
            return CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
        }
    }
}

/// A small, fast, deterministic random source (SplitMix64), so drawings look the same on every frame.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: - Numbers that move

/// A size that counts to its value: each frame of the animation shows the bytes in between, formatted as everywhere
/// else. Without an animation it is a plain size.
struct AnimatedBytes: View, Animatable {
    var bytes: Double

    nonisolated var animatableData: Double {
        get { bytes }
        set { bytes = newValue }
    }

    var body: some View {
        Text(DisplayText.bytes(Int64(max(bytes, 0).rounded())))
            .monospacedDigit()
    }
}
