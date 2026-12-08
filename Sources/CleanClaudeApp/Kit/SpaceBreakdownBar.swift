import CleanAppModel
import SwiftUI

/// The free space Bonsai would leave, as one bar: free space now first (persimmon below the low-space warning, ember
/// under half of it), then one jade segment per category Bonsai can free (largest first, each a lighter jade). It is
/// the hero's "from 64.6 GB to 85.3 GB free" drawn: after a cleanup the jade turns into free space. Used space Bonsai
/// can't free (macOS, apps, your own files) isn't drawn, since nothing here could act on it.
struct SpaceBreakdownBar: View {
    struct Segment: Identifiable {
        let id: String
        let bytes: Int64
        let color: Color
    }

    let space: SpaceBreakdown
    let segments: [Segment]
    let level: MenuBarModel.Level
    var height: CGFloat = 12

    var body: some View {
        GeometryReader { proxy in
            let gap: CGFloat = segments.isEmpty ? 0 : 3
            let width = proxy.size.width - gap
            let after = Double(max(space.afterBytes, 1))
            HStack(spacing: gap) {
                Capsule().fill(Self.freeColor(level))
                    .frame(width: max(width * space.freeFraction, height / 2))
                if !segments.isEmpty {
                    HStack(spacing: 1.5) {
                        ForEach(segments) { segment in
                            Rectangle().fill(segment.color)
                                .frame(width: max(width * Double(segment.bytes) / after - 1.5, 2))
                        }
                    }
                    .clipShape(Capsule())
                }
                Spacer(minLength: 0)
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel("Free space after cleaning")
        .accessibilityValue("\(space.freeText) now, \(space.canFreeText), \(space.afterText)")
    }

    /// Free space: quiet normally, persimmon below the low-space warning, ember under half of it.
    static func freeColor(_ level: MenuBarModel.Level) -> Color {
        switch level {
        case .low: Palette.orange.opacity(0.5)
        case .veryLow: Palette.red.opacity(0.5)
        case .normal, .unknown: Palette.track
        }
    }
}

#Preview("Space breakdown") {
    let space = SpaceBreakdown(free: 64_800_000_000, total: 460_000_000_000, canFree: 26_600_000_000)!
    SpaceBreakdownBar(space: space, segments: [
        .init(id: "a", bytes: 10_100_000_000, color: Palette.moss(0)),
        .init(id: "b", bytes: 8_600_000_000, color: Palette.moss(1)),
        .init(id: "c", bytes: 4_700_000_000, color: Palette.moss(2)),
        .init(id: "d", bytes: 3_200_000_000, color: Palette.moss(3)),
    ], level: .normal)
    .padding()
    .frame(width: 760)
}
