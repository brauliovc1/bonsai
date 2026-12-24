import CleanAppModel
import CleanCore
import SwiftUI

/// Settings › Auto clean: what it can clean once a day (each its own opt-in with its own report-only week), Run now with
/// the last run, and launch at login (auto clean only runs while the app does).
struct AutoModeSettingsView: View {
    let model: AutoModeModel
    let launchAtLogin: LaunchAtLoginModel

    var body: some View {
        Form {
            if let error = model.error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                ForEach(AutoCleanCategory.allCases) { category in
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle(Self.toggleTitle(category), isOn: categoryBinding(category))
                        Text(Self.explanation(category, threshold: model.idleThresholdDays))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let note = model.reportOnlyText(category) {
                            Label(note, systemImage: "eye")
                                .font(.callout)
                                .foregroundStyle(.orange)
                        }
                    }
                }
            } header: {
                Text("Clean once a day")
            } footer: {
                Text("Each starts off and only reports for its first week. Nothing runs while \(AppInfo.name) is closed. "
                    + "Worktrees, Docker and simulators are never cleaned automatically.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Runs") {
                HStack(spacing: 10) {
                    Button(model.everythingOnIsReportOnly ? "Run now (report only)" : "Run now") {
                        Task { await model.runNow() }
                    }
                    .disabled(!model.canRunNow)
                    if model.isRunning {
                        ProgressView().controlSize(.small)
                        Text("Running…").foregroundStyle(.secondary)
                    } else if model.app.isCleaningUp {
                        Text("Another cleanup is running.").foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                Text(model.lastRunText)
                ForEach(model.lastRunDetails, id: \.self) { line in
                    Text(line)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .help(line)
                        .textSelection(.enabled)
                }
                Text(model.nextRunText)
                    .foregroundStyle(.secondary)
            }
            Section("Launch at login") {
                Toggle("Open \(AppInfo.name) at login", isOn: launchBinding)
                Text(launchAtLogin.statusText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if launchAtLogin.needsApproval {
                    Button("Open Login Items Settings…") { launchAtLogin.openSystemSettings() }
                }
                if let error = launchAtLogin.error {
                    Text(error)
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            model.app.reloadSettings()
            launchAtLogin.refresh()
        }
    }

    private func categoryBinding(_ category: AutoCleanCategory) -> Binding<Bool> {
        Binding(get: { model.isEnabled(category) }, set: { on in
            if on { Task { await model.enable(category) } } else { model.disable(category) }
        })
    }

    static func toggleTitle(_ category: AutoCleanCategory) -> String {
        switch category {
        case .projectFolders: "Dependency folders of idle projects"
        case .toolCaches: "Tool caches"
        case .derivedData: "Xcode DerivedData of deleted projects"
        }
    }

    static func explanation(_ category: AutoCleanCategory, threshold: Int) -> String {
        switch category {
        case .projectFolders:
            "node_modules, build and similar folders of projects idle \(threshold)+ days with nothing running in them. "
                + "Reinstall anytime."
        case .toolCaches:
            "npm, pip, Homebrew and other package caches no tool is using. Your tools download them again when needed."
        case .derivedData:
            "Build data of projects that no longer exist. Xcode builds it again if the project comes back."
        }
    }

    private var launchBinding: Binding<Bool> {
        Binding(get: { launchAtLogin.isOn }, set: { launchAtLogin.setEnabled($0) })
    }
}
