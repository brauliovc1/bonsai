import CleanAppModel
import SwiftUI

/// Bonsai's signature: a tree with one pad of foliage per category, always on the same branch (Worktrees low on the
/// left, Tool caches on the right, Project folders high on the left, Xcode DerivedData at the apex, Docker & Simulators
/// low on the right). A pad grows with what its category can free; a category with nothing to free keeps a small,
/// neatly kept pad. Each pad with something on it wears a glass tag with its size. When a pad shrinks (a cleanup), a
/// few leaves fall from it. The tree grows in once per launch; under Reduce Motion it is simply there.
struct BonsaiTree: View {
    struct Pad: Equatable, Identifiable {
        let category: OverviewCategory
        let bytes: Int64
        var id: OverviewCategory { category }
    }

    let pads: [Pad]
    /// The tree's height in points; its width follows.
    var height: CGFloat = 340
    var showsTags = true
    /// A click on a pad (its category's screen); nil keeps the tree still to the pointer.
    var onSelect: ((OverviewCategory) -> Void)?

    static let design = CGSize(width: 380, height: 360)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = BonsaiTree.hasGrown

    /// Grown once per launch, so coming back to the Overview doesn't replay it.
    @MainActor private static var hasGrown = false

    var body: some View {
        let scale = height / Self.design.height
        let reference = Double(max(pads.map(\.bytes).max() ?? 0, 4_000_000_000))
        ZStack(alignment: .topLeading) {
            TreeFrame()
            ForEach(pads) { pad in
                PadLayer(
                    pad: pad,
                    radius: grown ? Self.radius(pad.bytes, reference: reference) : 3,
                    showsTag: showsTags && pad.bytes > 0,
                    onSelect: onSelect
                )
                // Grows in branch by branch; shrinks with a spring when pruned.
                .animation(
                    reduceMotion ? nil : .spring(duration: 0.9, bounce: 0.32).delay(0.07 * Double(Self.branch(pad.category))),
                    value: grown
                )
                .animation(reduceMotion ? nil : .spring(duration: 0.8, bounce: 0.22), value: pad.bytes)
            }
        }
        .frame(width: Self.design.width, height: Self.design.height, alignment: .topLeading)
        .scaleEffect(scale, anchor: .topLeading)
        .frame(width: Self.design.width * scale, height: Self.design.height * scale, alignment: .topLeading)
        .onAppear {
            guard !grown else { return }
            BonsaiTree.hasGrown = true
            grown = true
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bonsai tree")
        .accessibilityValue(accessibilityValue)
    }

    private var accessibilityValue: String {
        let growing = pads.filter { $0.bytes > 0 }.sorted { $0.bytes > $1.bytes }
        guard !growing.isEmpty else { return "Every pad is neatly pruned" }
        return growing.map { "\($0.category.title) \(DisplayText.bytes($0.bytes))" }.joined(separator: ", ")
    }

    /// A pad's radius: 26 to 54 points with the square root of its share of the largest (at least 4 GB, so a tree
    /// with little on it stays small); a neatly kept pad, with nothing to free, is 22.
    static func radius(_ bytes: Int64, reference: Double) -> Double {
        guard bytes > 0 else { return 22 }
        return 26 + 28 * min(Double(bytes) / reference, 1).squareRoot()
    }

    /// Each category's branch, fixed, so a pad never jumps when sizes change.
    static func branch(_ category: OverviewCategory) -> Int {
        switch category {
        case .worktrees: 0
        case .toolCaches: 1
        case .projectFolders: 2
        case .derivedData: 3
        case .dockerSimulators: 4
        }
    }

    /// Branch tips on the 380 x 360 drawing.
    static let anchors: [CGPoint] = [
        CGPoint(x: 92, y: 200), CGPoint(x: 290, y: 150), CGPoint(x: 116, y: 104), CGPoint(x: 196, y: 62),
        CGPoint(x: 286, y: 234),
    ]

    /// The pads for a summary, in branch order.
    static func pads(_ summary: ReclaimSummary) -> [Pad] {
        OverviewCategory.allCases
            .map { Pad(category: $0, bytes: summary.bytes($0.parts)) }
            .sorted { branch($0.category) < branch($1.category) }
    }
}

// MARK: - One pad

private struct PadLayer: View, Animatable {
    let pad: BonsaiTree.Pad
    var radius: Double
    let showsTag: Bool
    let onSelect: ((OverviewCategory) -> Void)?

    @State private var hovering = false
    @State private var fall: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    nonisolated var animatableData: Double {
        get { radius }
        set { radius = newValue }
    }

    private var anchor: CGPoint { BonsaiTree.anchors[BonsaiTree.branch(pad.category)] }

    private var box: CGRect {
        CGRect(x: anchor.x - radius * 1.3, y: anchor.y - radius * 0.72, width: radius * 2.6, height: radius * 1.44)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                PadPainter.draw(in: &context, box: box, seed: BonsaiTree.branch(pad.category), tidy: pad.bytes == 0,
                                lit: hovering)
            }
            .frame(width: BonsaiTree.design.width, height: BonsaiTree.design.height)
            .contentShape(PadShape(seed: BonsaiTree.branch(pad.category)).path(in: box))
            .onHover { inside in
                guard onSelect != nil, pad.bytes > 0 else { return }
                withAnimation(.easeOut(duration: 0.18)) { hovering = inside }
            }
            .onTapGesture {
                if pad.bytes > 0 { onSelect?(pad.category) }
            }
            if showsTag {
                PadTag(systemImage: pad.category.systemImage, text: DisplayText.bytes(pad.bytes), lit: hovering)
                    .position(tagPosition)
            }
            if let fall {
                LeafFall(origin: CGPoint(x: anchor.x, y: anchor.y + radius * 0.3), spread: radius, start: fall)
                    .frame(width: BonsaiTree.design.width, height: BonsaiTree.design.height)
            }
        }
        .frame(width: BonsaiTree.design.width, height: BonsaiTree.design.height, alignment: .topLeading)
        .onChange(of: pad.bytes) { old, new in
            // Pruned: leaves fall from the pad as it shrinks.
            guard !reduceMotion, old > 0, Double(new) < Double(old) * 0.95 else { return }
            let start = Date()
            fall = start
            Task {
                try? await Task.sleep(for: .seconds(2.4))
                if fall == start { fall = nil }
            }
        }
    }

    private var tagPosition: CGPoint {
        let left = anchor.x < 190
        return CGPoint(x: anchor.x + (left ? -radius * 0.45 : radius * 0.45), y: anchor.y - radius * 0.72 - 14)
    }
}

/// "▣ 8.5 GB": a pad's size on a glass capsule.
private struct PadTag: View {
    let systemImage: String
    let text: String
    let lit: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage).font(.system(size: 10, weight: .bold))
            Text(text).font(.system(size: 12, weight: .semibold)).monospacedDigit()
        }
        .foregroundStyle(lit ? Palette.jadeText : .primary)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .bonsaiGlass(in: Capsule())
        .scaleEffect(lit ? 1.06 : 1)
        .fixedSize()
        .allowsHitTesting(false)
    }
}

/// Draws one pad: its shadow, the body, then the light on each bump as a crescent along its top (the cloud-pruned
/// look), with a few small glints of new growth.
enum PadPainter {
    static func draw(in context: inout GraphicsContext, box: CGRect, seed: Int, tidy: Bool, lit: Bool) {
        guard box.width > 4 else { return }
        let shape = PadShape(seed: seed)
        let cloud = shape.path(in: box)
        let body = tidy ? Palette.padTidy : Palette.padBody
        context.fill(cloud.offsetBy(dx: 0, dy: box.height * 0.09), with: .color(Palette.padShadow.opacity(tidy ? 0.7 : 1)))
        context.fill(cloud, with: .color(body))
        var tops = context
        tops.clip(to: cloud)
        // Shade toward the bottom, where the pad turns away from the light.
        tops.fill(Path(box.insetBy(dx: -box.width, dy: 0).offsetBy(dx: 0, dy: box.height * 0.55)),
                  with: .linearGradient(Gradient(colors: [Palette.padShadow.opacity(0), Palette.padShadow.opacity(0.55)]),
                                        startPoint: CGPoint(x: 0, y: box.midY), endPoint: CGPoint(x: 0, y: box.maxY + 4)))
        var generator = SeededGenerator(seed: UInt64(seed * 97 + 5))
        let bumps = PadShape.bumps(seed: seed, in: box)
        for bump in bumps {
            // A crescent: the bump in light, the same bump lower and to the right in the body colour.
            let light = bump.insetBy(dx: bump.width * 0.1, dy: bump.height * 0.1)
            tops.fill(Path(ellipseIn: light), with: .color(Palette.padLight.opacity(tidy ? 0.3 : (lit ? 1 : 0.85))))
            let carve = light.offsetBy(dx: bump.width * 0.07, dy: bump.height * 0.15)
            tops.fill(Path(ellipseIn: carve), with: .color(body))
        }
        guard !tidy else { return }
        for bump in bumps {
            for _ in 0..<2 {
                let angle = Double.random(in: (Double.pi * 1.1)...(Double.pi * 1.6), using: &generator)
                let r = bump.width * Double.random(in: 0.05...0.085, using: &generator)
                let x = bump.midX + cos(angle) * bump.width * 0.3
                let y = bump.midY + sin(angle) * bump.height * 0.3
                tops.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                          with: .color(Palette.padGlow.opacity(lit ? 0.95 : 0.7)))
            }
        }
    }
}

// MARK: - Disc, pot and trunk

/// What doesn't change: the pale disc behind the tree, the celadon pot with its moss, and the moving trunk with its
/// four branches.
private struct TreeFrame: View {
    var body: some View {
        Canvas { context, size in
            let disc = CGRect(x: 190 - 176, y: 168 - 176, width: 352, height: 352)
            context.fill(Path(ellipseIn: disc), with: .radialGradient(
                Gradient(colors: [Palette.disc, Palette.disc.opacity(0)]),
                center: CGPoint(x: 190, y: 168), startRadius: 110, endRadius: 176
            ))
            drawPot(&context)
            drawTrunk(&context)
        }
        .frame(width: BonsaiTree.design.width, height: BonsaiTree.design.height)
        .allowsHitTesting(false)
    }

    private func drawPot(_ context: inout GraphicsContext) {
        context.fill(Path(ellipseIn: CGRect(x: 66, y: 336, width: 248, height: 14)), with: .color(.black.opacity(0.1)))
        for x in [118.0, 242.0] {
            context.fill(Path(roundedRect: CGRect(x: x, y: 330, width: 20, height: 9), cornerRadius: 2),
                         with: .color(Palette.glazeBottom))
        }
        var body = Path()
        body.move(to: CGPoint(x: 92, y: 292))
        body.addLine(to: CGPoint(x: 288, y: 292))
        body.addLine(to: CGPoint(x: 273, y: 325))
        body.addQuadCurve(to: CGPoint(x: 262, y: 334), control: CGPoint(x: 271, y: 334))
        body.addLine(to: CGPoint(x: 118, y: 334))
        body.addQuadCurve(to: CGPoint(x: 107, y: 325), control: CGPoint(x: 109, y: 334))
        body.closeSubpath()
        context.fill(body, with: .linearGradient(Gradient(colors: [Palette.glazeTop, Palette.glazeBottom]),
                                                 startPoint: CGPoint(x: 0, y: 292), endPoint: CGPoint(x: 0, y: 334)))
        // The glaze catches the light on the left.
        context.fill(Path(roundedRect: CGRect(x: 113, y: 297, width: 16, height: 28), cornerRadius: 8),
                     with: .color(.white.opacity(0.2)))
        let rim = Path(roundedRect: CGRect(x: 82, y: 281, width: 216, height: 14), cornerRadius: 5)
        context.fill(rim, with: .linearGradient(Gradient(colors: [Palette.glazeTop, Palette.glazeBottom]),
                                                startPoint: CGPoint(x: 0, y: 281), endPoint: CGPoint(x: 0, y: 297)))
        context.fill(Path(CGRect(x: 90, y: 282, width: 200, height: 1)), with: .color(.white.opacity(0.45)))
        // Moss on the soil.
        context.fill(Path(ellipseIn: CGRect(x: 106, y: 275, width: 168, height: 12)), with: .color(Palette.soil))
        for (x, r) in [(130.0, 5.0), (148.0, 3.8), (176.0, 3.2), (234.0, 5.4), (254.0, 3.8)] {
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: 278 - r, width: r * 2, height: r * 2)),
                         with: .color(Palette.soil))
        }
    }

    private func drawTrunk(_ context: inout GraphicsContext) {
        let fill = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [Palette.bark, Palette.barkDark]),
            startPoint: CGPoint(x: 150, y: 0), endPoint: CGPoint(x: 232, y: 0)
        )
        let branches = [
            Tapered.path([[CGPoint(x: 162, y: 222), CGPoint(x: 140, y: 214), CGPoint(x: 118, y: 208), CGPoint(x: 92, y: 204)]],
                         from: 11, to: 4),
            Tapered.path([[CGPoint(x: 210, y: 168), CGPoint(x: 236, y: 162), CGPoint(x: 262, y: 156), CGPoint(x: 290, y: 154)]],
                         from: 10, to: 4),
            Tapered.path([[CGPoint(x: 198, y: 120), CGPoint(x: 172, y: 112), CGPoint(x: 144, y: 106), CGPoint(x: 116, y: 106)]],
                         from: 8, to: 3),
            Tapered.path([[CGPoint(x: 172, y: 252), CGPoint(x: 210, y: 247), CGPoint(x: 250, y: 240), CGPoint(x: 286, y: 238)]],
                         from: 8, to: 3),
        ]
        for branch in branches { context.fill(branch, with: fill) }
        let curves = [
            [CGPoint(x: 196, y: 286), CGPoint(x: 178, y: 262), CGPoint(x: 150, y: 242), CGPoint(x: 168, y: 214)],
            [CGPoint(x: 168, y: 214), CGPoint(x: 184, y: 190), CGPoint(x: 220, y: 186), CGPoint(x: 206, y: 150)],
            [CGPoint(x: 206, y: 150), CGPoint(x: 196, y: 126), CGPoint(x: 186, y: 110), CGPoint(x: 196, y: 70)],
        ]
        let trunk = Tapered.path(curves, from: 34, to: 9, startCap: false)
        context.fill(trunk, with: fill)
        // Light along the trunk's left side, for its roundness.
        var lit = context
        lit.clip(to: trunk)
        let shifted = curves.map { $0.map { CGPoint(x: $0.x - 7, y: $0.y) } }
        lit.fill(Tapered.path(shifted, from: 14, to: 3, startCap: false), with: .color(Palette.barkLight.opacity(0.55)))
        // The root flare into the soil.
        var flare = Path()
        flare.move(to: CGPoint(x: 166, y: 287))
        flare.addQuadCurve(to: CGPoint(x: 184, y: 268), control: CGPoint(x: 182, y: 285))
        flare.addLine(to: CGPoint(x: 206, y: 268))
        flare.addQuadCurve(to: CGPoint(x: 230, y: 287), control: CGPoint(x: 210, y: 285))
        flare.closeSubpath()
        context.fill(flare, with: fill)
    }
}

/// A filled outline along a chain of cubic Béziers whose width goes from `start` to `end` (`BonsaiGlyph`'s method).
enum Tapered {
    static func path(_ curves: [[CGPoint]], from start: Double, to end: Double, startCap: Bool = true) -> Path {
        let steps = 28
        var points: [CGPoint] = []
        for curve in curves {
            for step in 0...steps where !(step == 0 && !points.isEmpty) {
                let t = Double(step) / Double(steps), u = 1 - t
                let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                points.append(CGPoint(x: a * curve[0].x + b * curve[1].x + c * curve[2].x + d * curve[3].x,
                                      y: a * curve[0].y + b * curve[1].y + c * curve[2].y + d * curve[3].y))
            }
        }
        var left: [CGPoint] = [], right: [CGPoint] = []
        for (index, point) in points.enumerated() {
            let previous = points[max(index - 1, 0)], next = points[min(index + 1, points.count - 1)]
            let dx = next.x - previous.x, dy = next.y - previous.y
            let length = max((dx * dx + dy * dy).squareRoot(), 0.0001)
            let half = (start + (end - start) * Double(index) / Double(points.count - 1)) / 2
            left.append(CGPoint(x: point.x - dy / length * half, y: point.y + dx / length * half))
            right.append(CGPoint(x: point.x + dy / length * half, y: point.y - dx / length * half))
        }
        var path = Path()
        path.addLines(left + right.reversed())
        path.closeSubpath()
        let last = points[points.count - 1]
        path.addEllipse(in: CGRect(x: last.x - end / 2, y: last.y - end / 2, width: end, height: end))
        if startCap {
            let first = points[0]
            path.addEllipse(in: CGRect(x: first.x - start / 2, y: first.y - start / 2, width: start, height: start))
        }
        return path
    }
}

// MARK: - Falling leaves

/// A pad being pruned: sixteen small leaves drift down from it, turning and fading, for about two seconds.
struct LeafFall: View {
    let origin: CGPoint
    let spread: Double
    let start: Date

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, _ in
                let elapsed = timeline.date.timeIntervalSince(start)
                var generator = SeededGenerator(seed: UInt64(max(origin.x * 131 + origin.y, 1)))
                for index in 0..<16 {
                    let delay = Double.random(in: 0...0.4, using: &generator)
                    let x0 = origin.x + Double.random(in: -spread...spread, using: &generator)
                    let y0 = origin.y + Double.random(in: (-spread * 0.35)...(spread * 0.15), using: &generator)
                    let drift = Double.random(in: -36...36, using: &generator)
                    let sway = Double.random(in: 5...13, using: &generator)
                    let spin = Double.random(in: -4...4, using: &generator)
                    let size = Double.random(in: 6...10, using: &generator)
                    let pale = Bool.random(using: &generator)
                    let progress = (elapsed - delay) / 1.8
                    guard progress > 0, progress < 1 else { continue }
                    var leaf = context
                    leaf.opacity = 1 - progress * progress
                    leaf.translateBy(x: x0 + drift * progress + sin(progress * 8 + Double(index)) * sway,
                                     y: y0 + 22 * progress + 150 * progress * progress)
                    leaf.rotate(by: .radians(Double(index) + spin * progress * 2.5))
                    leaf.fill(Self.leaf(size), with: .color(pale ? Palette.padLight : Palette.leaf))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// An almond-shaped leaf, centred on the origin.
    static func leaf(_ size: Double) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: -size / 2, y: 0))
        path.addQuadCurve(to: CGPoint(x: size / 2, y: 0), control: CGPoint(x: 0, y: -size * 0.42))
        path.addQuadCurve(to: CGPoint(x: -size / 2, y: 0), control: CGPoint(x: 0, y: size * 0.42))
        return path
    }
}

#Preview("Tree") {
    BonsaiTree(pads: [
        .init(category: .worktrees, bytes: 8_500_000_000), .init(category: .toolCaches, bytes: 6_900_000_000),
        .init(category: .projectFolders, bytes: 4_600_000_000), .init(category: .derivedData, bytes: 3_200_000_000),
        .init(category: .dockerSimulators, bytes: 0),
    ])
    .padding()
}
