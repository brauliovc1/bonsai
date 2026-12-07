import CleanAppModel
import SwiftUI

/// Free space as one big number ("19.2 GB free", orange below the low-space warning and red under half of
/// it, like the menu-bar label) with the disk's size beside it, the Overview's bar in small (free now, then what
/// Bonsai can free; hidden when there is nothing to free), and under it the disk's name and how full it is ("96%
/// used", or "Low on space"). Used space Bonsai can't free is words, not a bar.
struct DiskSummaryView: View {
    let disk: DiskSpaceModel
    let level: MenuBarModel.Level
    /// What Bonsai can free; nil until measured.
    var canFree: Int64?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(DisplayText.bytes(disk.freeBytes))
                    .font(BonsaiFont.display(20))
                    .foregroundStyle(tint)
                if disk.freeBytes != nil {
                    Text("free").foregroundStyle(Palette.secondaryText)
                }
                Spacer(minLength: 8)
                if let total = disk.totalBytes {
                    Text("of \(FreeSpaceText.label(total))")
                        .font(.caption)
                        .foregroundStyle(Palette.secondaryText)
                }
            }
            .monospacedDigit()
            .lineLimit(1)
            if let space = SpaceBreakdown(free: disk.freeBytes, total: disk.totalBytes, canFree: canFree ?? 0),
               space.canFreeBytes > 0 {
                SpaceBreakdownBar(
                    space: space, segments: [.init(id: "all", bytes: space.canFreeBytes, color: Palette.moss(0))],
                    level: level, height: 7
                )
                .padding(.top, 6)
            }
            HStack {
                Text(disk.volumeName ?? "")
                    .foregroundStyle(Palette.secondaryText)
                    .truncationMode(.middle)
                Spacer(minLength: 8)
                Text(fullness)
                    .foregroundStyle(isLow ? tint : Palette.secondaryText)
                    .monospacedDigit()
            }
            .font(.caption)
            .lineLimit(1)
            .padding(.top, 6)
        }
        .help(FreeSpaceText.summary(free: disk.freeBytes, total: disk.totalBytes))
    }

    private var isLow: Bool { level == .low || level == .veryLow }

    private var fullness: String {
        if isLow { return "Low on space" }
        guard let used = disk.usedFraction else { return "" }
        return "\(Int((used * 100).rounded()))% used"
    }

    private var tint: Color {
        switch level {
        case .low: Palette.orange
        case .veryLow: Palette.red
        case .normal, .unknown: .primary
        }
    }
}
