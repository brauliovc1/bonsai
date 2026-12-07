import CleanAppModel
import SwiftUI

/// The first thing a new install shows on the Overview when there is no folder to scan: what Bonsai needs, the
/// usual code folders this Mac has as one-click choices, and "Choose folder…". Without it the Overview said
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
        HStack(alignment: .top, spacing: 22) {
            BonsaiMark()
                .frame(width: 56, height: 56)
                .padding(10)
                .background(Palette.tint(.green), in: RoundedRectangle(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 10) {
                Text("Where do you keep your code?")
                    .font(.system(size: 22, weight: .semibold))
                Text("Bonsai looks for worktrees and project folders inside the folders you choose. "
                    + "It only reads until you say otherwise: every cleanup asks you first.")
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button {
                        add(FolderPicker.chooseFolders())
                    } label: {
                        Label("Choose folder…", systemImage: "folder.badge.plus")
                            .padding(.horizontal, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(Palette.green)
                    ForEach(suggestions, id: \.self) { folder in
                        Button("Add \(TildePathText.short(folder))") { add([folder]) }
                            .controlSize(.large)
                            .help(folder.path)
                    }
                    if adding {
                        ProgressView().controlSize(.small)
                    }
                }
                .padding(.top, 4)
                .disabled(adding)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(24)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Palette.stroke))
        .shadow(color: .black.opacity(0.05), radius: 10, y: 3)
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
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }
}
