import CleanAppModel
import CleanCore
import SwiftUI

/// A small capsule label. Give it a tone, not a raw colour: the palette's tones keep the words above 4.5:1 on
/// their tint in both appearances (system green on its own tint is 2:1 in light mode). On a selected row the capsule
/// sits on an opaque pill, so its words read on the selection as they do on a card (on the accent selection, green on
/// its tint was 1:1).
struct Badge: View {
    let text: String
    let foreground: Color
    let background: Color
    @Environment(\.isRowSelected) private var isRowSelected

    init(text: String, tone: StatusTone) {
        self.text = text
        foreground = Palette.color(tone)
        background = Palette.tint(tone)
    }

    /// A neutral badge in a colour of its own (the worktree kinds).
    init(text: String, color: Color) {
        self.text = text
        foreground = color
        background = color.opacity(SurfaceColors.neutralBadgeAlpha)
    }

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(foreground)
            .background {
                ZStack {
                    if isRowSelected { Capsule().fill(Palette.cardOpaque) }
                    Capsule().fill(background)
                }
            }
            .lineLimit(1)
            .fixedSize()
    }
}

extension Badge {
    /// Claude's in orange; the others in the palette's secondary text, which keeps 4.5:1 on its own tint (the system's
    /// secondary label didn't).
    init(kind: WorktreeKind) {
        if kind == .claude {
            self.init(text: kind.rawValue, tone: .orange)
        } else {
            self.init(text: kind.rawValue, color: Palette.secondaryText)
        }
    }
}
