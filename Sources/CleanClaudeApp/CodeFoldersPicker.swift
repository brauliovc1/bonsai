import AppKit
import CleanAppModel
import SwiftUI

/// The folders on this Mac that hold git repos (`CodeFoldersModel`) as a checklist, each with its repo count and all
/// ticked, then two ways on: scan the ticked ones (`~/Documents/github1` and `~/Documents/github2` together, say), or
/// choose another folder. It looks when it first appears.
struct CodeFoldersPicker: View {
    let model: CodeFoldersModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !model.hasSearched {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Looking for your code…").foregroundStyle(Palette.secondaryText)
                }
            } else if model.folders.isEmpty {
                Text("Bonsai found no git repos in the usual places. Choose the folder where you keep your code.")
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Bonsai found git repos in these folders. Tick the ones to scan:")
                    .foregroundStyle(Palette.secondaryText)
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(model.folders, id: \.url) { folder in
                        Toggle(isOn: ticked(folder.url)) {
                            HStack(spacing: 8) {
                                Text(CodeFoldersModel.tildePath(folder.url, home: home))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Text(folder.repoCount == 1 ? "1 repo" : "\(folder.repoCount) repos")
                                    .foregroundStyle(Palette.secondaryText)
                                    .monospacedDigit()
                            }
                        }
                        .toggleStyle(.checkbox)
                        .help(folder.url.path)
                    }
                }
            }
            HStack(spacing: 10) {
                if !model.folders.isEmpty {
                    Button {
                        Task { await model.addSelected() }
                    } label: {
                        Label(scanTitle, systemImage: "magnifyingglass")
                            .font(.headline)
                            .padding(.horizontal, 4)
                    }
                    .prominentButton()
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.selected.isEmpty)
                }
                chooseButton
                if model.isAdding {
                    ProgressView().controlSize(.small)
                }
            }
            .disabled(model.isAdding)
        }
        .task { await model.findIfNeeded() }
    }

    /// Prominent when nothing was found: then it is the way on.
    @ViewBuilder
    private var chooseButton: some View {
        let button = Button {
            let folders = FolderPicker.chooseFolders()
            Task { await model.add(folders) }
        } label: {
            Label(model.folders.isEmpty ? "Choose folder…" : "Choose another folder…", systemImage: "folder.badge.plus")
                .padding(.horizontal, 4)
        }
        .controlSize(.large)
        if model.hasSearched && model.folders.isEmpty {
            button.prominentButton()
        } else {
            button.glassButton()
        }
    }

    private var home: URL { model.settings.app.environment.homeDirectory }

    private var scanTitle: String {
        model.selected.count == 1 ? "Scan this folder" : "Scan these \(model.selected.count) folders"
    }

    private func ticked(_ url: URL) -> Binding<Bool> {
        Binding(get: { model.selected.contains(url) }, set: { _ in model.toggle(url) })
    }
}

/// On the Overview when the scan roots hold no git repo: says which folder came up empty, how to let Bonsai in when
/// macOS kept it out (Files and Folders privacy), and offers the folders on this Mac that do hold repos.
struct NoReposCard: View {
    let model: CodeFoldersModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("No git repos in \(model.rootsText)", systemImage: "folder.badge.questionmark")
                .font(.title3.weight(.semibold))
            Text("Worktrees and Project folders look for repos in the folders you choose.")
                .foregroundStyle(Palette.secondaryText)
            if let unreadable = model.unreadableRoot {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("macOS didn't let Bonsai read \(CodeFoldersModel.tildePath(URL(fileURLWithPath: unreadable), home: home)). "
                        + "Allow it in System Settings › Privacy & Security › Files and Folders.")
                        .foregroundStyle(Palette.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Open Privacy Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            }
            CodeFoldersPicker(model: model)
                .padding(.top, 4)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private var home: URL { model.settings.app.environment.homeDirectory }
}
