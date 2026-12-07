import CleanAppModel
import SwiftUI

/// How full the disk is: sage normally (used space is a fact, not an alarm), persimmon below the low-space warning,
/// ember under half of it. Drawn by hand (not a ProgressView), so the colour shows in any window state.
struct FullnessBar: View {
    let fraction: Double
    let level: MenuBarModel.Level

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.track)
                Capsule()
                    .fill(color)
                    .frame(width: proxy.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 7)
        .accessibilityElement()
        .accessibilityLabel("Disk used")
        .accessibilityValue("\(Int((fraction * 100).rounded())) percent")
    }

    private var color: Color {
        Palette.level(level)
    }
}
