import CleanAppModel
import SwiftUI

/// What a screen shows when it has nothing to list: a picture, a headline in the display type, one line, and an
/// optional action. "All clean" states show the neatly pruned tree; the others their symbol on a pad.
struct EmptyState: View {
    enum Picture {
        case symbol(String)
        /// The tree with every pad small: nothing to prune here.
        case tidyTree
    }

    let picture: Picture
    let headline: String
    let line: String
    var actionTitle: String?
    var action: (() -> Void)?

    init(systemImage: String, headline: String, line: String, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        picture = systemImage == "checkmark.circle" ? .tidyTree : .symbol(systemImage)
        self.headline = headline
        self.line = line
        self.actionTitle = actionTitle
        self.action = action
    }

    init(picture: Picture, headline: String, line: String, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.picture = picture
        self.headline = headline
        self.line = line
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        VStack(spacing: 10) {
            switch picture {
            case .symbol(let name):
                IconTile(systemImage: name, tone: .grey, size: 54)
                    .padding(.bottom, 4)
            case .tidyTree:
                BonsaiTree(pads: OverviewCategory.allCases.map { .init(category: $0, bytes: 0) }, height: 130,
                           showsTags: false)
            }
            Text(headline)
                .font(BonsaiFont.display(22))
                .multilineTextAlignment(.center)
            Text(line)
                .foregroundStyle(Palette.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .glassButton()
                    .controlSize(.large)
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: 400)
        .padding(24)
    }
}

#Preview("Empty state") {
    EmptyState(
        systemImage: "checkmark.circle", headline: "Nothing to remove",
        line: "No worktree can be removed right now.", actionTitle: "Show all"
    ) {}
}
