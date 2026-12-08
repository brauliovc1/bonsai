import CleanAppModel
import SwiftUI

/// The first thing a new install shows on the Overview when there is no folder to scan: a young tree, what Bonsai
/// needs, the usual code folders this Mac has as one-click choices, and "Choose folder…". Without it the Overview said
/// "Nothing to clean", which was true only because nothing had been looked at.
struct WelcomeCard: View {
    let settings: SettingsModel
    @State private var adding = false

    /// Folders where developers usually keep their checkouts, those that exist here.
    private var suggestions: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return ["Developer", "Documents/GitHub", "code", "Code", "Projects", "projects", "src", "repos", "dev", "workspace"]
            .map { home.appending(path: $0, directoryHint: .isDirectory) }
            .filter { FolderCheck.isRealDirectory($0) }
            .reduce(into: [URL]()) { found, url in
                // Code and code are the same folder on a case-insensitive disk.
                if !found.contains(where: { $0.path.lowercased() == url.path.lowercased() }) { found.append(url) }
            }
    }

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
                HStack(spacing: 10) {
                    Button {
                        add(FolderPicker.chooseFolders())
                    } label: {
                        Label("Choose folder…", systemImage: "folder.badge.plus")
                            .font(.headline)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                    }
                    .prominentButton()
                    .controlSize(.extraLarge)
                    .keyboardShortcut(.defaultAction)
                    ForEach(suggestions, id: \.self) { folder in
                        Button("Add \(TildePathText.short(folder))") { add([folder]) }
                            .glassButton()
                            .controlSize(.extraLarge)
                            .help(folder.path)
                    }
                    if adding {
                        ProgressView().controlSize(.small)
                    }
                }
                .padding(.top, 8)
                .disabled(adding)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 12)
    }

    private func add(_ folders: [URL]) {
        guard !folders.isEmpty else { return }
        adding = true
        Task {
            for folder in folders { _ = await settings.addRoot(folder) }
            adding = false
        }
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
