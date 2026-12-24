@testable import CleanAppModel
import CleanCore
import CleanTestSupport
import Foundation
import Testing

@Suite("Codex and Cursor usage models")
@MainActor
struct CodingToolUsageModelTests {
    /// Files of these sizes in KiB, added up, in bytes.
    private static func kib(_ sizes: Int...) -> Int64 {
        Int64(sizes.reduce(0, +) * 1024)
    }

    @Test func tilesItemsAndWhereToCleanComeFromTheReport() async throws {
        let home = try FakeHome()
        defer { home.remove() }
        try home.addFile(".codex/tmp/task-big/a.bin", kibibytes: 64)
        try home.addFile(".codex/tmp/task-small/b.md", kibibytes: 8)
        try home.addFile(".codex/sessions/2026/11/10/rollout-a.jsonl", kibibytes: 12)
        try home.addFile(".codex/thread_history_1.sqlite", kibibytes: 20)
        try home.addFile("Library/Application Support/Codex/artifact-sessions/s", kibibytes: 16)
        let model = CodingToolUsageModel(tool: .codex, app: AppModel(environment: home.environment()))
        #expect(model.report == nil)
        #expect(model.title == "Codex's data")
        #expect(model.section == .codexUsage)

        await model.refresh()

        // No worktrees here: an empty part has no tile.
        #expect(model.tiles.map(\.title) == ["Temporary files", "Sessions", "Codex app data", "Other Codex data"])
        #expect(model.tiles.map(\.detail) == ["2 folders", "1 transcript", "browser data, caches", "databases, logs, plugins"])
        #expect(model.tiles.map(\.bytes) == [Self.kib(72), Self.kib(12), Self.kib(16), Self.kib(20)])
        #expect(model.title == "\(DisplayText.bytes(Self.kib(120))) of Codex data")
        #expect(model.tiles.allSatisfy { !$0.whereToClean.isEmpty })
        let first = try #require(model.itemRows.first)
        #expect(first.title == "task-big")
        #expect(first.partTitle == "Temporary files")
        #expect(first.folderText == "~/.codex/tmp")
        #expect(model.itemRows.map(\.bytes) == model.itemRows.map(\.bytes).sorted(by: >))
        #expect(model.itemRows.contains { $0.title == "artifact-sessions" && $0.folderText == "~/Library/Application Support/Codex" })
        #expect(!model.hasNoData)
        #expect(model.warnings.isEmpty)
        #expect(model.lastScanAt != nil)
        #expect(model.note == "Bonsai only reads these folders, except that you can move old temporary folders to the Trash. "
            + "Where to clean each part is below.")
        #expect(model.subtitle == "Where Codex's temporary files, sessions, worktrees and app data take space on this Mac.")
    }

    @Test func aToolThatIsNotHereSaysSo() async throws {
        let home = try FakeHome()
        defer { home.remove() }
        let model = CodingToolUsageModel(tool: .cursor, app: AppModel(environment: home.environment()))

        await model.refresh()

        #expect(model.hasNoData)
        #expect(model.title == "Cursor's data", "the screen's empty state says there's none")
        #expect(model.tiles.isEmpty && model.itemRows.isEmpty && model.warnings.isEmpty)
        #expect(model.foldersText == "~/Library/Application Support/Cursor and ~/.cursor")
        #expect(model.section == .cursorUsage)
    }

    @Test func theSidebarLeavesOutToolsThatAreNotHere() async throws {
        let home = try FakeHome()
        defer { home.remove() }
        let models = ScreenModels(app: AppModel(environment: home.environment()), runner: FakeToolchain().runner)
        #expect(models.sectionsWithoutData() == [.codexUsage, .cursorUsage])

        try home.addFolder(".codex")
        #expect(models.sectionsWithoutData() == [.cursorUsage])

        try home.addFolder("Library/Application Support/Cursor")
        #expect(models.sectionsWithoutData().isEmpty)
        #expect(models.codexUsage.tool == .codex && models.cursorUsage.tool == .cursor)
    }

    @Test func refreshingChangesNothingOnDisk() async throws {
        let home = try FakeHome()
        defer { home.remove() }
        try home.addFile(".codex/tmp/task/a.bin", kibibytes: 8)
        try home.addFile("Library/Application Support/Cursor/User/globalStorage/state.vscdb", kibibytes: 8)
        try home.addFile(".cursor/extensions/e-1/a", kibibytes: 8)
        func snapshot() -> [String: Date?] {
            var result: [String: Date?] = [:]
            let enumerator = FileManager.default.enumerator(atPath: home.url.path)
            while let path = enumerator?.nextObject() as? String {
                let attributes = try? FileManager.default.attributesOfItem(atPath: home.url.appending(path: path).path)
                result[path] = attributes?[.modificationDate] as? Date
            }
            return result
        }
        let before = snapshot()
        let app = AppModel(environment: home.environment())
        for tool in CodingTool.allCases {
            let model = CodingToolUsageModel(tool: tool, app: app)
            await model.refresh()
            await model.refresh()
            #expect(model.report?.totalBytes ?? 0 > 0, "\(tool): the scan really ran")
        }
        #expect(snapshot() == before)
    }

    // MARK: - No way to delete

    private static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// Calls that change files or start programs: none may appear in the screens' model, rows or view.
    private static let forbiddenCalls = [
        "removeItem", "trashItem", "moveItem", "copyItem", "replaceItem", "linkItem", "createFile",
        "createDirectory", "createSymbolicLink", "setAttributes", "write(", "truncate", "FileHandle(forWriting",
        "FileHandle(forUpdating", "Process(", "ProcessRunner", "CommandRunner", "NSWorkspace",
        "RemovalLog", "Remover", "Cleaner", "cleaningUp", "cleanupFinished",
    ]

    private func source(_ relative: String) throws -> String {
        try String(contentsOf: Self.repo.appending(path: relative), encoding: .utf8)
    }

    @Test func theModelItsRowsAndItsViewCannotChangeAnything() throws {
        let files = [
            "Sources/CleanAppModel/CodingToolUsageModel.swift",
            "Sources/CleanAppModel/CodingToolUsageRows.swift",
            "Sources/CleanClaudeApp/CodingToolUsageView.swift",
        ]
        for file in files {
            let text = try source(file)
            #expect(text.count > 500, "\(file) was found")
            let found = Self.forbiddenCalls.filter { text.contains($0) }
            #expect(found.isEmpty, "\(file): \(found)")
        }
    }

    @Test func theViewHasNoDeleteOrRemoveControlAndOnlyOneButton() throws {
        let view = try source("Sources/CleanClaudeApp/CodingToolUsageView.swift")
        for word in ["delete", "remove", "trash", "clean up", "destructive"] {
            #expect(!view.lowercased().contains(word), "the coding tool usage view mentions \(word)")
        }
        #expect(view.components(separatedBy: "Button").count - 1 == 1, "only Refresh")
        #expect(view.contains("model.refresh()"))
        #expect(!view.contains("actionTitle"), "its empty state has no button either")
    }

    @Test func theModelExposesOnlyRefresh() throws {
        let text = try source("Sources/CleanAppModel/CodingToolUsageModel.swift")
        let functions = text.split(separator: "\n").compactMap { line -> String? in
            guard let range = line.range(of: "func ") else { return nil }
            return String(line[range.upperBound...].prefix { $0 != "(" && $0 != "<" })
        }
        #expect(functions == ["refresh"], "\(functions)")
    }
}
