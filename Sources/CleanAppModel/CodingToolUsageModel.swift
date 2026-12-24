import CleanCore
import Foundation
import Observation

/// The Codex usage and Cursor usage screens: where a coding tool's own data takes disk space, from
/// `CodingToolUsageReport`. Read-only, like `ClaudeUsageModel`: the model exposes `refresh()` and nothing else that acts,
/// and `CodingToolUsageScanner` has no delete either. A test fails if a delete, move or write call appears in this model,
/// its rows or its view.
@MainActor
@Observable
public final class CodingToolUsageModel {
    public let tool: CodingTool
    public let app: AppModel
    @ObservationIgnored private let loop = ScanLoop()

    public private(set) var report: CodingToolUsageReport?
    public private(set) var isScanning = false
    public private(set) var lastScanAt: Date?

    public init(tool: CodingTool, app: AppModel) {
        self.tool = tool
        self.app = app
    }

    // MARK: - What the screen shows

    /// "Codex", "Cursor".
    public var name: String { tool.name }

    /// The screen's sidebar item.
    public var section: SidebarSection {
        switch tool {
        case .codex: .codexUsage
        case .cursor: .cursorUsage
        }
    }

    /// Fixed copy of the screen: what Bonsai does with this data.
    public var note: String {
        switch tool {
        case .codex:
            "Bonsai only reads these folders, except that you can move old temporary folders to the Trash. Where to clean "
                + "each part is below."
        case .cursor:
            "Bonsai only reads these folders and never deletes \(name)'s data. Where to clean each part is below."
        }
    }

    /// The headline: the total once measured (the screen's empty state says when there is no data).
    public var title: String {
        guard let report, report.hasData else { return "\(name)'s data" }
        return "\(totalText) of \(name) data"
    }

    public var subtitle: String {
        switch tool {
        case .codex: "Where Codex's temporary files, sessions, worktrees and app data take space on this Mac."
        case .cursor: "Where Cursor's chats, snapshots, extensions and agent data take space on this Mac."
        }
    }

    public var totalText: String { DisplayText.bytes(report?.totalBytes) }

    /// Measured, and none of the tool's folders is on this Mac: the tool isn't installed, or has never run.
    public var hasNoData: Bool { report?.hasData == false }

    /// The folders Bonsai reads, home as "~": "~/.codex and ~/Library/Application Support/Codex".
    public var foldersText: String {
        let home = app.environment.homeDirectory
        let paths = CodingToolLayout.of(tool, in: app.environment).folders.map { TildePath.abbreviate($0.url.path, home: home) }
        return paths.count < 2 ? paths.joined() : paths.dropLast().joined(separator: ", ") + " and " + paths[paths.count - 1]
    }

    /// The parts with something in them, in the layout's order: a tile each, and a line of where to clean them.
    public var tiles: [CodingToolPartTile] {
        (report?.parts ?? []).filter { $0.bytes > 0 }.map(CodingToolPartTile.init)
    }

    /// The largest files and folders, largest first, each with its part and the folder it is in.
    public var itemRows: [CodingToolItemRow] {
        guard let report else { return [] }
        let titles = Dictionary(uniqueKeysWithValues: report.parts.map { ($0.id, $0.title) })
        let home = app.environment.homeDirectory
        return report.largest.map { item in
            CodingToolItemRow(
                item: item,
                partTitle: titles[item.partID] ?? item.partID,
                folderText: TildePath.abbreviate((item.path as NSString).deletingLastPathComponent, home: home)
            )
        }
    }

    public var warnings: [String] { report?.warnings ?? [] }

    // MARK: - Scanning

    /// Measures the tool's folders now, or once more after the running scan; returns when that scan is done.
    public func refresh() async {
        await loop.run { [self] in
            isScanning = true
            report = await CodingToolUsageScanner(environment: app.environment).scan(tool)
            lastScanAt = app.environment.now()
            isScanning = false
        }
    }
}
