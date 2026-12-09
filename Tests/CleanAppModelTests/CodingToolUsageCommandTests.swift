import CleanCore
import CleanTestSupport
import Foundation
import Testing

/// `bonsai codex-usage` and `bonsai cursor-usage`, run as the binary with a fake home (`CFFIXED_USER_HOME`).
@Suite("bonsai codex-usage and cursor-usage")
struct CodingToolUsageCommandTests {
    /// Files of these sizes in KiB, added up, in bytes.
    private static func kib(_ sizes: Int...) -> Int64 {
        Int64(sizes.reduce(0, +) * 1024)
    }

    private func run(_ arguments: [String], home: FakeHome) async throws -> ProcessResult {
        let result = try await CLIBinary.run(arguments, environment: [
            "CFFIXED_USER_HOME": home.url.path,
            "BONSAI_SETTINGS_DIR": home.url.appending(path: "settings").path,
            // Empty is unset, so Codex's folder is the fake home's whatever this Mac's shell sets.
            "CODEX_HOME": "",
        ])
        #expect(result.succeeded, "\(result.stderr)")
        return result
    }

    @Test func jsonIsTheSameReportTheAppShows() async throws {
        let home = try FakeHome()
        defer { home.remove() }
        try home.addFile(".codex/tmp/task-big/a.bin", kibibytes: 64)
        try home.addFile(".codex/sessions/2026/11/10/rollout-a.jsonl", kibibytes: 12)
        try home.addFile(".codex/worktrees/t/app/.git", kibibytes: 4)
        try home.addFile("Library/Application Support/Codex/artifact-sessions/s", kibibytes: 16)

        let result = try await run(["codex-usage", "--json"], home: home)
        let printed = try CleanJSON.decoder().decode(CodingToolUsageReport.self, from: result.stdout)
        let scanned = await CodingToolUsageScanner(environment: home.environment()).scan(.codex)

        #expect(printed.tool == .codex)
        #expect(printed.parts.map(\.id) == scanned.parts.map(\.id))
        #expect(printed.parts.map(\.bytes) == scanned.parts.map(\.bytes))
        #expect(printed.parts.map(\.countText) == scanned.parts.map(\.countText))
        #expect(printed.largest.map(\.name) == scanned.largest.map(\.name))
        #expect(printed.totalBytes == Self.kib(64, 12, 4, 16))
        #expect(printed.warnings.isEmpty)
    }

    @Test func textHasTheTotalThePartsTheLargestItemsAndWhereToClean() async throws {
        let home = try FakeHome()
        defer { home.remove() }
        try home.addFile("Library/Application Support/Cursor/User/globalStorage/state.vscdb", kibibytes: 40)
        try home.addFile("Library/Application Support/Cursor/snapshots/s/o", kibibytes: 24)
        try home.addFile(".cursor/extensions/ext-1/a", kibibytes: 8)

        let text = String(decoding: try await run(["cursor-usage"], home: home).stdout, as: UTF8.self)

        #expect(text.hasPrefix("Cursor data: 72.0 KB in total. Bonsai only reads these folders.\n"), "\(text)")
        #expect(text.contains("Chat database  chats and agent state"))
        #expect(text.contains("Extensions     1 extension"))
        #expect(text.contains("~/Library/Application Support/Cursor/User/globalStorage/state.vscdb  (Chat database)"))
        #expect(text.contains("Where to clean (Bonsai never deletes Cursor's data):"))
        #expect(text.contains("  Snapshots: Cursor's checkpoints of agent edits."))
        #expect(!text.contains("Worktrees"), "a part with nothing in it isn't listed")
        #expect(text.hasSuffix("Read ~/Library/Application Support/Cursor (64.0 KB) and ~/.cursor (8.0 KB).\n"))
    }

    @Test func aToolThatIsNotHereIsOneLine() async throws {
        let home = try FakeHome()
        defer { home.remove() }

        let cursor = String(decoding: try await run(["cursor-usage"], home: home).stdout, as: UTF8.self)
        let codex = String(decoding: try await run(["codex-usage"], home: home).stdout, as: UTF8.self)

        #expect(cursor == "No Cursor data on this Mac: looked in ~/Library/Application Support/Cursor and ~/.cursor.\n")
        #expect(codex == "No Codex data on this Mac: looked in ~/.codex and ~/Library/Application Support/Codex.\n")
    }
}
