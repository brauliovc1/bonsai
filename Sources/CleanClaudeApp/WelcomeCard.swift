import CleanAppModel
import SwiftUI

/// The first thing a new install shows on the Overview when there is no folder to scan: a young tree, what Bonsai
/// needs, and the folders on this Mac that hold git repos as a checklist, all ticked, with "Choose folder…" for any
/// other (`CodeFoldersPicker`). Without it the Overview said "Nothing to clean", which was true only because nothing
/// had been looked at.
struct WelcomeCard: View {
    let codeFolders: CodeFoldersModel

    var body: some View {
        HStack(alignment: .center, spacing: 30) {
            // A young tree, every pad still small: nothing has been looked at yet.
            BonsaiTree(pads: OverviewCategory.allCases.map { .init(category: $0, bytes: 0) }, height: 210, showsTags: false)
            VStack(alignment: .leading, spacing: 12) {
                Text("Where do you keep your code?")
                    .font(BonsaiFont.display(30))
                    .fixedSize(horizontal: false, vertical: true)
                Text("Bonsai looks for worktrees and project folders inside the folders you choose. "
                    + "It only reads until you say otherwise: every cleanup asks you first.")
                    .font(.title3)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                CodeFoldersPicker(model: codeFolders)
                    .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 12)
    }
}

/// "~/Developer" for a folder in the home folder, the full path otherwise.
enum TildePathText {
    static func short(_ url: URL) -> String {
        let homeURL = FileManager.default.homeDirectoryForCurrentUser
        // As given, then with links resolved (/var is /private/var), so either spelling of a path in the home folder
        // gets its "~".
        for (home, path) in [(homeURL.standardizedFileURL.path, url.standardizedFileURL.path),
                             (homeURL.resolvingSymlinksInPath().path, url.resolvingSymlinksInPath().path)]
        where path.hasPrefix(home + "/") {
            return "~" + path.dropFirst(home.count)
        }
        return url.standardizedFileURL.path
    }
}
