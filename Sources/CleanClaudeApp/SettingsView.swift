import AppKit
import CleanAppModel
import CleanCore
import SwiftUI

/// The Settings window: General and Auto mode.
struct SettingsView: View {
    @Bindable var model: SettingsModel
    let autoMode: AutoModeModel
    let launchAtLogin: LaunchAtLoginModel

    var body: some View {
        TabView(selection: $model.selectedTab) {
            GeneralSettingsView(model: model)
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(SettingsModel.Tab.general)
            AutoModeSettingsView(model: autoMode, launchAtLogin: launchAtLogin)
                .tabItem { Label("Auto mode", systemImage: "clock.badge.checkmark") }
                .tag(SettingsModel.Tab.autoMode)
        }
        .frame(width: 540)
        .frame(minHeight: 560)
        .onAppear { model.load() }
    }
}

/// General: scan roots, the idle threshold, the low-space warning, and the menu-bar icon: its bar, and its colour in each
/// level of free space. Every change is saved at once.
struct GeneralSettingsView: View {
    let model: SettingsModel
    @State private var selection: String?

    var body: some View {
        Form {
            if let error = model.error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section("Scan roots") {
                rootsList
                HStack {
                    Button("Add…") { add() }
                    Button("Remove") { remove() }
                        .disabled(selection == nil)
                    Spacer()
                }
                if let note = model.overrideText {
                    Text(note).font(.callout).foregroundStyle(.orange)
                }
                Text(model.scanningText).font(.callout).foregroundStyle(.secondary)
            }
            Section("Idle threshold") {
                Stepper(value: idleBinding, in: SettingsModel.idleThresholdRange) {
                    Text("\(model.idleThresholdDays) days")
                        .monospacedDigit()
                }
                Text("A worktree counts as idle after this many days without activity. It sets the statuses "
                    + "(auto-ready needs this many idle days) and is used by auto mode.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section("Low disk space") {
                Stepper(value: lowSpaceBinding, in: SettingsModel.lowSpaceRange) {
                    Text("Warn below \(model.lowSpaceWarningGB) GB free")
                        .monospacedDigit()
                }
            }
            Section("Menu bar") {
                Toggle("Show the bar beside the tree", isOn: menuBarBarBinding)
                Text("The bar fills with what Bonsai can free. Without it, the icon is just the tree and takes less "
                    + "room in a full menu bar.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                ForEach(MenuBarColors.Level.allCases, id: \.self) { level in
                    MenuBarColorRow(model: model, level: level)
                }
            } header: {
                Text("Menu bar colours")
            } footer: {
                HStack(alignment: .firstTextBaseline) {
                    Text("Menu bar colour keeps the icon black or white, like the rest of the menu bar. The low-space "
                        + "notification comes whatever the colours.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Use standard colours") { model.resetMenuBarColors() }
                        .disabled(model.menuBarColors == .standard)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var rootsList: some View {
        List(selection: $selection) {
            if model.scanRoots.isEmpty {
                Text(SettingsModel.emptyRootsText).foregroundStyle(.secondary)
            }
            ForEach(model.scanRoots, id: \.self) { root in
                rootRow(root)
            }
        }
        .frame(minHeight: 90, maxHeight: 140)
    }

    @ViewBuilder
    private func rootRow(_ root: String) -> some View {
        let refusal = model.skippedReason(of: root)
        VStack(alignment: .leading, spacing: 2) {
            Text(root)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(root)
                .strikethrough(refusal != nil)
            if let refusal {
                Text("Skipped: \(refusal)")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .tag(root)
    }

    private var idleBinding: Binding<Int> {
        Binding(get: { model.idleThresholdDays }, set: { days in Task { await model.setIdleThreshold(days) } })
    }

    private var lowSpaceBinding: Binding<Int> {
        Binding(get: { model.lowSpaceWarningGB }, set: { model.setLowSpaceWarning($0) })
    }

    private var menuBarBarBinding: Binding<Bool> {
        Binding(get: { model.menuBarShowsBar }, set: { model.setMenuBarShowsBar($0) })
    }


    private func add() {
        let folders = FolderPicker.chooseFolders()
        guard !folders.isEmpty else { return }
        Task {
            for folder in folders { await model.addRoot(folder) }
        }
    }

    private func remove() {
        guard let root = selection else { return }
        selection = nil
        Task { await model.removeRoot(root) }
    }
}

/// One level of free space in Settings › Menu bar colours: the icon as it looks then, and a menu for its colour, the
/// menu bar's own, a named macOS colour, or a custom one with a colour well beside the menu.
private struct MenuBarColorRow: View {
    let model: SettingsModel
    let level: MenuBarColors.Level

    private enum Choice: Hashable {
        case menuBar
        case named(MenuBarColor.Named)
        case custom
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: MenuBarImage.make(
                fraction: 0.45, level: drawnLevel, showsBar: model.menuBarShowsBar, colors: model.menuBarColors,
                description: title
            ))
            .frame(width: MenuBarImage.size.width, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if case .custom = model.menuBarColors[level] {
                ColorPicker("Custom colour", selection: customBinding, supportsOpacity: false)
                    .labelsHidden()
            }
            Picker("Colour", selection: choiceBinding) {
                Text("Menu bar colour").tag(Choice.menuBar)
                Divider()
                ForEach(MenuBarColor.Named.allCases, id: \.self) { named in
                    Text(named.title).tag(Choice.named(named))
                }
                Divider()
                Text("Custom").tag(Choice.custom)
            }
            .labelsHidden()
            .fixedSize()
        }
    }

    private var title: String {
        switch level {
        case .normal: "Enough space"
        case .low: "Low space"
        case .veryLow: "Very low space"
        }
    }

    private var subtitle: String {
        switch level {
        case .normal: "At or above your \(model.lowSpaceWarningGB) GB warning"
        case .low: "Below your \(model.lowSpaceWarningGB) GB warning"
        case .veryLow: "Below half of it"
        }
    }

    private var drawnLevel: MenuBarModel.Level {
        switch level {
        case .normal: .normal
        case .low: .low
        case .veryLow: .veryLow
        }
    }

    private var choiceBinding: Binding<Choice> {
        Binding(
            get: {
                switch model.menuBarColors[level] {
                case .menuBar: .menuBar
                case .named(let named): .named(named)
                case .custom: .custom
                }
            },
            set: { choice in
                switch choice {
                case .menuBar:
                    model.setMenuBarColor(.menuBar, for: level)
                case .named(let named):
                    model.setMenuBarColor(.named(named), for: level)
                case .custom:
                    // Starts the colour well from the colour the icon has now.
                    if case .custom = model.menuBarColors[level] { return }
                    model.setMenuBarColor(Self.custom(like: model.menuBarColors[level]), for: level)
                }
            }
        )
    }

    private var customBinding: Binding<Color> {
        Binding(
            get: { Color(nsColor: MenuBarImage.color(of: model.menuBarColors[level]) ?? .labelColor) },
            set: { color in
                guard let srgb = NSColor(color).usingColorSpace(.sRGB) else { return }
                model.setMenuBarColor(
                    MenuBarColor(red: srgb.redComponent, green: srgb.greenComponent, blue: srgb.blueComponent),
                    for: level
                )
            }
        )
    }

    /// A custom colour that looks like `color` does now; grey for the menu bar's own colours.
    private static func custom(like color: MenuBarColor) -> MenuBarColor {
        let base = (MenuBarImage.color(of: color) ?? .systemGray).usingColorSpace(.sRGB)
            ?? NSColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1)
        return MenuBarColor(red: base.redComponent, green: base.greenComponent, blue: base.blueComponent)
    }
}
