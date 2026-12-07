import CleanAppModel
import SwiftUI

/// The disk as one bar: used space that stays (sage, persimmon or ember by the level rule), then one jade segment per
/// category Bonsai can free (largest first, each a lighter jade), then free space. Rounded ends and small gaps keep the
/// three parts apart.
struct SpaceBreakdownBar: View {
    struct Segment: Identifiable {
        let id: String
        let bytes: Int64
        let color: Color
    }

    let space: SpaceBreakdown
    let segments: [Segment]
    let level: MenuBarModel.Level

    var body: some View {
        GeometryReader { proxy in
            let gap: CGFloat = 3
            let width = proxy.size.width - gap * 2
            let total = Double(space.totalBytes)
            HStack(spacing: gap) {
                Capsule().fill(Palette.level(level))
                    .frame(width: max(width * space.usedFraction, 6))
                if !segments.isEmpty {
                    HStack(spacing: 1.5) {
                        ForEach(segments) { segment in
                            Rectangle().fill(segment.color)
                                .frame(width: max(width * Double(segment.bytes) / total - 1.5, 2))
                        }
                    }
                    .clipShape(Capsule())
                }
                Capsule().fill(Palette.track)
            }
        }
        .frame(height: 12)
        .accessibilityElement()
        .accessibilityLabel("Disk")
        .accessibilityValue("\(space.usedText), \(space.canFreeText), \(space.freeText)")
    }
}

#Preview("Space breakdown") {
    let space = SpaceBreakdown(free: 64_800_000_000, total: 460_000_000_000, canFree: 26_600_000_000)!
    SpaceBreakdownBar(space: space, segments: [
        .init(id: "a", bytes: 10_100_000_000, color: Palette.moss(0)),
        .init(id: "b", bytes: 8_600_000_000, color: Palette.moss(1)),
        .init(id: "c", bytes: 4_700_000_000, color: Palette.moss(2)),
        .init(id: "d", bytes: 3_300_000_000, color: Palette.moss(3)),
    ], level: .normal)
    .padding()
    .frame(width: 760)
}
