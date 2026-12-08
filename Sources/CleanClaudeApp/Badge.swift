import CleanAppModel
import CleanCore
import SwiftUI

/// A small capsule label. Give it a tone, not a raw colour: the palette's tones keep the words above 4.5:1 on
/// their tint in both appearances (system green on its own tint is 2:1 in light mode).
struct Badge: View {
    let text: String
    let foreground: Color
    let background: Color

    init(text: String, tone: StatusTone) {
        self.text = text
        foreground = Palette.color(tone)
        background = Palette.tint(tone)
    }

    /// A neutral badge in a colour of its own (the worktree kinds).
    init(text: String, color: Color) {
        self.text = text
        foreground = color
        background = color.opacity(0.15)
    }

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(foreground)
            .background(background, in: Capsule())
            .lineLimit(1)
            .fixedSize()
    }
}

extension Badge {
    init(kind: WorktreeKind) {
        if kind == .claude {
            self.init(text: kind.rawValue, tone: .orange)
        } else {
            self.init(text: kind.rawValue, color: .secondary)
        }
    }
}
