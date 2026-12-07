import CleanAppModel
import SwiftUI

/// The disk as one bar: used space that stays (slate, orange or red by the level rule), then one green segment per
/// category Bonsai can free (largest first, each a lighter green), then free space. The category rows below use
/// the same greens as their swatches, so the bar needs no legend of its own.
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
            let width = proxy.size.width
            let total = Double(space.totalBytes)
            HStack(spacing: 0) {
                Rectangle().fill(Palette.level(level))
                    .frame(width: width * space.usedFraction)
                ForEach(segments) { segment in
                    Rectangle().fill(segment.color)
                        .frame(width: max(width * Double(segment.bytes) / total, 2))
                        .overlay(alignment: .leading) {
                            // A hairline between greens, so neighbours of a similar shade stay apart.
                            Rectangle().fill(.background.opacity(0.55)).frame(width: 1)
                        }
                }
                Rectangle().fill(Palette.track)
            }
            .clipShape(RoundedRectangle(cornerRadius: 5))
        }
        .frame(height: 14)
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
