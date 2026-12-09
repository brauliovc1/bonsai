@testable import CleanCore
import CleanTestSupport
import Foundation
import Testing

@Suite("CodingToolUsageScanner")
struct CodingToolUsageScannerTests {
    private static let cursorApp = "Library/Application Support/Cursor"
    private static let du = URL(fileURLWithPath: "/usr/bin/du")

    /// Files of these sizes in KiB, added up, in bytes.
    private static func kib(_ sizes: Int...) -> Int64 {
        Int64(sizes.reduce(0, +) * 1024)
    }

    @Test func codexPartsCountsAndTheLargestTaskFoldersFirst() async throws {
        let home = try FakeHome()
        defer { home.remove() }
        // Temporary files: three task folders, a helper folder Codex keeps empty, a loose file.
        try home.addFile(".codex/tmp/task-big/exports/front/a.bin", kibibytes: 96)
        try home.addFile(".codex/tmp/task-mid/gates/b.bin", kibibytes: 48)
        try home.addFile(".codex/tmp/task-small/notes.md", kibibytes: 8)
        try home.addFolder(".codex/tmp/arg0")
        try home.addFile(".codex/tmp/.lock", kibibytes: 4)
        try home.addFile(".codex/tmp/.DS_Store", kibibytes: 4)
        // Sessions by date, archived ones too. The .DS_Store is measured with its folder but isn't a transcript.
        try home.addFile(".codex/sessions/2026/11/10/rollout-a.jsonl", kibibytes: 12)
        try home.addFile(".codex/sessions/2026/11/12/rollout-b.jsonl.zst", kibibytes: 4)
        try home.addFile(".codex/sessions/2026/.DS_Store", kibibytes: 4)
        try home.addFile(".codex/archived_sessions/rollout-c.jsonl", kibibytes: 4)
        // Worktrees: a linked worktree and two clones one level down, a checkout right inside, a task folder Codex
        // emptied.
        try home.addFile(".codex/worktrees/fix-login/app/.git", kibibytes: 4)
        try home.addFile(".codex/worktrees/fix-login/app/main.swift", kibibytes: 8)
        try home.addFile(".codex/worktrees/ci/core/.git/HEAD", kibibytes: 4)
        try home.addFile(".codex/worktrees/ci/shop/.git/HEAD", kibibytes: 4)
        try home.addFile(".codex/worktrees/direct/.git", kibibytes: 4)
        try home.addFile(".codex/worktrees/old-task/.codex-worktree-name", kibibytes: 0)
        // Everything else in ~/.codex.
        try home.addFile(".codex/thread_history_1.sqlite", kibibytes: 40)
        try home.addFile(".codex/logs_2.sqlite", kibibytes: 16)
        try home.addFile(".codex/cache/apps/x", kibibytes: 8)
        try home.addFile(".codex/.DS_Store", kibibytes: 4)
        // The Codex app.
        try home.addFile("Library/Application Support/Codex/artifact-sessions/s", kibibytes: 24)
        try home.addFile("Library/Application Support/Codex/component_crx_cache/c", kibibytes: 12)

        let report = await CodingToolUsageScanner(environment: home.environment()).scan(.codex)

        #expect(report.tool == .codex)
        #expect(report.parts.map(\.id) == ["tmp", "sessions", "worktrees", "app", "other"])
        let tmp = try #require(report.part("tmp"))
        #expect(tmp.bytes == Self.kib(96, 48, 8, 4), ".DS_Store is never an entry")
        #expect(tmp.countText == "4 folders", "the hidden lock file isn't a folder")
        let sessions = try #require(report.part("sessions"))
        #expect(sessions.bytes == Self.kib(12, 4, 4, 4))
        #expect(sessions.countText == "3 transcripts")
        let worktrees = try #require(report.part("worktrees"))
        #expect(worktrees.countText == "4 checkouts")
        #expect(worktrees.bytes == Self.kib(4, 8, 4, 4, 4))
        #expect(report.part("app")?.bytes == Self.kib(36))
        #expect(report.part("app")?.detail == "browser data, caches", "a part that counts nothing shows its caption")
        #expect(report.part("other")?.bytes == Self.kib(40, 16, 8))
        #expect(report.part("other")?.count == nil)
        #expect(report.folders.map(\.exists) == [true, true])
        #expect(report.totalBytes == report.folders.map(\.bytes).reduce(0, +))
        #expect(report.totalBytes == Self.kib(156, 24, 24, 36, 64))

        let largest = report.largest
        #expect(largest.first?.name == "task-big" && largest.first?.partID == "tmp")
        #expect(largest.first?.path == home.url.appending(path: ".codex/tmp/task-big").path)
        #expect(largest.map(\.bytes) == largest.map(\.bytes).sorted(by: >))
        // Each path a part names is its own item.
        #expect(largest.contains { $0.name == "sessions" && $0.partID == "sessions" && $0.bytes == Self.kib(12, 4, 4) })
        #expect(largest.contains { $0.name == "archived_sessions" && $0.partID == "sessions" && $0.bytes == Self.kib(4) })
        #expect(largest.contains { $0.name == "thread_history_1.sqlite" && $0.partID == "other" })
        #expect(largest.contains { $0.name == "artifact-sessions" && $0.partID == "app" })
        #expect(largest.contains { $0.name == "ci" && $0.partID == "worktrees" && $0.bytes == Self.kib(8) })
        #expect(!largest.contains { $0.name == "old-task" || $0.name == "arg0" }, "empty items aren't listed")
        #expect(!largest.contains { $0.name == ".DS_Store" })
        #expect(report.warnings.isEmpty, "\(report.warnings)")
    }

    @Test func cursorsDatabaseIsOneItemAndWhatNoPartNamesIsOther() async throws {
        let home = try FakeHome()
        defer { home.remove() }
        let app = Self.cursorApp
        try home.addFile("\(app)/User/globalStorage/state.vscdb", kibibytes: 120)
        try home.addFile("\(app)/User/globalStorage/state.vscdb-wal", kibibytes: 8)
        try home.addFile("\(app)/User/globalStorage/state.vscdb-shm", kibibytes: 4)
        try home.addFile("\(app)/User/globalStorage/state.vscdb.backup", kibibytes: 60)
        try home.addFile("\(app)/User/globalStorage/conversation-search.db", kibibytes: 12)
        try home.addFile("\(app)/User/globalStorage/anysphere.cursor-agent-worker/agent-cli/v1/bin", kibibytes: 32)
        try home.addFile("\(app)/User/History/h1/x", kibibytes: 16)
        try home.addFile("\(app)/snapshots/stores/s1/objects/o", kibibytes: 72)
        try home.addFile("\(app)/Partitions/p", kibibytes: 20)
        try home.addFile(".cursor/extensions/ms-python.python-1/a", kibibytes: 44)
        try home.addFile(".cursor/extensions/dart-code-3/a", kibibytes: 28)
        try home.addFile(".cursor/extensions/extensions.json", kibibytes: 4)
        try home.addFile(".cursor/extensions/.0f1e-unfinished/a", kibibytes: 8)
        try home.addFile(".cursor/chats/c1/store.db", kibibytes: 24)
        try home.addFile(".cursor/projects/p1/x", kibibytes: 4)
        try home.addFile(".cursor/worktrees/app/abc1/.git", kibibytes: 4)
        try home.addFile(".cursor/ai-tracking/db", kibibytes: 8)

        let report = await CodingToolUsageScanner(environment: home.environment()).scan(.cursor)

        #expect(report.parts.map(\.id) == ["chats", "snapshots", "extensions", "agent", "worktrees", "other"])
        #expect(report.part("chats")?.bytes == Self.kib(132))
        let database = try #require(report.largest.first)
        #expect(database.name == "state.vscdb" && database.partID == "chats" && database.bytes == Self.kib(132),
                "its journals add to it")
        #expect(!report.largest.contains { $0.name.hasPrefix("state.vscdb-") })
        #expect(report.part("snapshots")?.bytes == Self.kib(72))
        #expect(report.part("snapshots")?.detail == "checkpoints")
        #expect(report.part("extensions")?.bytes == Self.kib(44, 28, 4, 8))
        #expect(report.part("extensions")?.countText == "2 extensions", "not the file, not the hidden folder")
        #expect(report.part("agent")?.bytes == Self.kib(32, 24, 4), "from both folders")
        #expect(report.part("worktrees")?.countText == "1 checkout")
        #expect(report.part("other")?.bytes == Self.kib(60, 12, 16, 20, 8))
        let other = report.largest.filter { $0.partID == "other" }
        #expect(Set(other.map(\.name)) == ["state.vscdb.backup", "conversation-search.db", "History", "Partitions", "ai-tracking"])
        #expect(other.first { $0.name == "History" }?.path == home.url.appending(path: "\(app)/User/History").path)
        #expect(report.warnings.isEmpty, "\(report.warnings)")

        // Every byte once: each folder's parts add up to what du measures for the whole folder.
        let sizer = DirectorySizer(du: Self.du)
        for folder in report.folders {
            let measured = try await sizer.size(of: URL(fileURLWithPath: folder.path))
            #expect(folder.bytes == measured, "\(folder.path)")
        }
        #expect(report.totalBytes == report.folders.map(\.bytes).reduce(0, +))
    }

    @Test func theLargestListKeepsTheFifteenLargest() async throws {
        let home = try FakeHome()
        defer { home.remove() }
        for n in 1...17 {
            try home.addFile(".codex/tmp/task-\(String(format: "%02d", n))/f", kibibytes: 4 * n)
        }

        let report = await CodingToolUsageScanner(environment: home.environment()).scan(.codex)

        #expect(report.largest.count == CodingToolUsageScanner.largestItemCount)
        #expect(report.largest.first?.name == "task-17")
        #expect(report.largest.last?.name == "task-03")
        #expect(report.part("tmp")?.bytes == Self.kib(4 * 17 * 18 / 2), "the part counts every folder")
        #expect(report.part("tmp")?.countText == "17 folders")
    }

    @Test func equalSizesAreOrderedByPathSoTheListIsStable() async throws {
        let home = try FakeHome()
        defer { home.remove() }
        for name in ["b", "a", "c"] {
            try home.addFile(".codex/tmp/\(name)/f", kibibytes: 8)
        }

        let report = await CodingToolUsageScanner(environment: home.environment()).scan(.codex)

        #expect(report.largest.map(\.name) == ["a", "b", "c"])
    }

    @Test func aToolThatIsNotHereHasNoDataAndNoWarnings() async throws {
        let home = try FakeHome()
        defer { home.remove() }
        let scanner = CodingToolUsageScanner(environment: home.environment())

        for tool in CodingTool.allCases {
            let report = await scanner.scan(tool)
            #expect(!report.hasData, "\(tool)")
            #expect(!scanner.hasData(tool))
            #expect(report.folders.count == 2 && report.folders.allSatisfy { !$0.exists })
            #expect(report.totalBytes == 0 && report.largest.isEmpty && report.warnings.isEmpty)
            #expect(report.parts.allSatisfy { $0.count == nil && $0.bytes == 0 })
        }

        // One of its folders is enough.
        try home.addFolder(".cursor")
        #expect(scanner.hasData(.cursor) && !scanner.hasData(.codex))
        let cursor = await scanner.scan(.cursor)
        #expect(cursor.hasData)
        #expect(cursor.folders.map(\.exists) == [false, true])
        #expect(cursor.totalBytes == 0 && cursor.warnings.isEmpty)
    }

    @Test func anUnreadableFolderIsAWarningAndTheRestIsStillMeasured() async throws {
        let home = try FakeHome()
        defer { home.remove() }
        try home.addFile(".codex/sessions/2026/a.jsonl", kibibytes: 8)
        try home.addFile(".codex/tmp/task/f", kibibytes: 16)
        let locked = home.url.appending(path: ".codex/tmp")
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }

        let report = await CodingToolUsageScanner(environment: home.environment()).scan(.codex)

        #expect(report.warnings.count == 1, "\(report.warnings)")
        #expect(report.warnings.first?.hasPrefix(locked.path) == true)
        #expect(report.part("tmp")?.bytes == 0)
        #expect(report.part("sessions")?.bytes == Self.kib(8))
        #expect(report.hasData)
    }

    @Test func aFolderThatIsALinkIsReadThroughIt() async throws {
        let home = try FakeHome()
        defer { home.remove() }
        let elsewhere = try home.addFolder("Volumes-External/cursor-home")
        try home.addFile("Volumes-External/cursor-home/extensions/ext-1/a", kibibytes: 40)
        try home.addFile("Volumes-External/cursor-home/chats/c/a", kibibytes: 8)
        try FileManager.default.createSymbolicLink(at: home.url.appending(path: ".cursor"), withDestinationURL: elsewhere)

        let report = await CodingToolUsageScanner(environment: home.environment()).scan(.cursor)

        #expect(report.hasData)
        #expect(report.part("extensions")?.bytes == Self.kib(40))
        #expect(report.part("extensions")?.countText == "1 extension")
        #expect(report.part("agent")?.bytes == Self.kib(8))
        #expect(report.warnings.isEmpty, "\(report.warnings)")
    }

    @Test func honorsACodexHomeOutsideHome() async throws {
        let home = try FakeHome()
        defer { home.remove() }
        let elsewhere = try TemporaryDirectory(prefix: "bonsai-codex-home")
        defer { elsewhere.remove() }
        let sessions = elsewhere.url.appending(path: "sessions/2026", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)
        try Data(count: 8192).write(to: sessions.appending(path: "rollout.jsonl"))
        try home.addFile(".codex/sessions/ignored.jsonl", kibibytes: 64)

        var environment = home.environment()
        environment.codexHomeDirectory = elsewhere.url
        let report = await CodingToolUsageScanner(environment: environment).scan(.codex)

        #expect(report.folders.first?.path == elsewhere.url.path)
        #expect(report.part("sessions")?.bytes == 8192)
        #expect(report.part("sessions")?.countText == "1 transcript")
    }

    /// Every file and folder under `root` with its size and modification date.
    private func snapshot(of root: URL) -> [String: String] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys) else {
            return [:]
        }
        var entries: [String: String] = [:]
        for case let url as URL in enumerator {
            let values = try? url.resourceValues(forKeys: Set(keys))
            let stamp = values?.contentModificationDate?.timeIntervalSince1970 ?? 0
            entries[url.path] = "\(values?.isDirectory == true ? "d" : "f") \(values?.fileSize ?? -1) \(stamp)"
        }
        return entries
    }

    @Test func scanningLeavesEveryFileAndFolderUntouched() async throws {
        let home = try FakeHome()
        defer { home.remove() }
        try home.addFile(".codex/tmp/task/f", kibibytes: 16)
        try home.addFile(".codex/sessions/2026/a.jsonl", kibibytes: 8)
        try home.addFile(".codex/worktrees/t/app/.git", kibibytes: 4)
        try home.addFile("Library/Application Support/Codex/Default/x", kibibytes: 4)
        try home.addFile("\(Self.cursorApp)/User/globalStorage/state.vscdb", kibibytes: 32)
        try home.addFile("\(Self.cursorApp)/snapshots/s/o", kibibytes: 8)
        try home.addFile(".cursor/extensions/e-1/a", kibibytes: 8)
        let before = snapshot(of: home.url)
        try #require(before.count > 15)

        let scanner = CodingToolUsageScanner(environment: home.environment())
        let codex = await scanner.scan(.codex)
        let cursor = await scanner.scan(.cursor)

        #expect(codex.totalBytes > 0 && cursor.totalBytes > 0, "the scans really ran")
        #expect(snapshot(of: home.url) == before)
    }

    @Test func withoutDuTheReportHasNoSizesAndAWarning() async throws {
        let home = try FakeHome()
        defer { home.remove() }
        try home.addFile(".codex/tmp/task/f", kibibytes: 4)

        let report = await CodingToolUsageScanner(environment: home.environment(du: nil)).scan(.codex)

        #expect(report.totalBytes == 0)
        #expect(report.hasData, "the folder is there, just not measured")
        #expect(report.warnings == ["/usr/bin/du not found; Codex data sizes skipped"])
    }

    @Test func eachPartSaysWhereTheToolCleansIt() {
        let environment = CleanEnvironment.make(homeDirectory: URL(fileURLWithPath: "/Users/tester"), variables: [:], tools: ToolPaths())
        for tool in CodingTool.allCases {
            let layout = CodingToolLayout.of(tool, in: environment)
            #expect(layout.tool == tool)
            #expect(Set(layout.allParts.map(\.id)).count == layout.allParts.count, "\(tool): part ids are unique")
            #expect(layout.allParts.allSatisfy { $0.whereToClean.count > 20 && $0.whereToClean.hasSuffix(".") })
            #expect(layout.other.claims.isEmpty)
            let claims = layout.parts.flatMap(\.claims)
            #expect(Set(claims).count == claims.count, "\(tool): no path is claimed twice")
            #expect(claims.allSatisfy { claim in layout.folders.contains { $0.id == claim.folder } })
            for claim in claims {
                let sameFolder = claims.filter { $0.folder == claim.folder && $0 != claim }
                #expect(!sameFolder.contains { $0.path.hasPrefix(claim.path + "/") }, "\(tool): inside \(claim.path)")
                #expect(claim.path != "" || sameFolder.isEmpty, "\(tool): a whole-folder claim stands alone")
            }
        }
        let cursor = CodingToolLayout.of(.cursor, in: environment)
        #expect(cursor.folders.map(\.url.path) == ["/Users/tester/Library/Application Support/Cursor", "/Users/tester/.cursor"])
        let codex = CodingToolLayout.of(.codex, in: environment)
        #expect(codex.folders.map(\.url.path) == ["/Users/tester/.codex", "/Users/tester/Library/Application Support/Codex"])
    }

    @Test func reportSurvivesAJSONRoundTrip() throws {
        let report = CodingToolUsageReport(
            tool: .cursor,
            folders: [.init(path: "/h/.cursor", exists: true, bytes: 9)],
            parts: [
                .init(id: "extensions", title: "Extensions", count: 2, countUnit: "extension", bytes: 9,
                      paths: ["/h/.cursor/extensions"], whereToClean: "Uninstall them."),
            ],
            largest: [.init(name: "ext-1", path: "/h/.cursor/extensions/ext-1", partID: "extensions", bytes: 5)],
            warnings: ["w"]
        )
        let data = try CleanJSON.encoder().encode(report)
        #expect(try CleanJSON.decoder().decode(CodingToolUsageReport.self, from: data) == report)
        #expect(report.parts.first?.countText == "2 extensions")
    }
}
