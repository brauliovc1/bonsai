import CleanCore
import Foundation
import Testing

/// The CodingToolUsage folder (Codex and Cursor usage) has no way to change anything on disk and starts no process of
/// its own, like the ClaudeUsage folder: sizes come from `DirectorySizer`, which only runs `du`. If a delete, move, write
/// or process call is ever added there, this fails.
@Suite("CodingToolUsage is read-only")
struct CodingToolUsageReadOnlyTests {
    @Test func codingToolUsageSourcesCannotChangeFilesOrStartProcesses() throws {
        let folder = ClaudeUsageReadOnlyTests.coreFolder.appending(path: "CodingToolUsage", directoryHint: .isDirectory)
        let files = ClaudeUsageReadOnlyTests.swiftFiles(under: folder)
        // Guards against the test passing because it looked in the wrong place.
        let names = Set(files.map(\.lastPathComponent))
        #expect(names.isSuperset(of: [
            "CodingTool.swift", "CodingToolLayout.swift", "CodingToolUsageReport.swift", "CodingToolUsageScanner.swift",
        ]), "found \(names.sorted()) in \(folder.path)")

        let forbidden = ClaudeUsageReadOnlyTests.mutatingCalls + ClaudeUsageReadOnlyTests.processCalls
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            let found = ClaudeUsageReadOnlyTests.violations(in: source, forbidden: forbidden)
            #expect(found.isEmpty, "\(file.lastPathComponent): \(found)")
        }
    }

    /// Cursor keeps `state.vscdb` open, and its snapshots are only shown: no path Tool caches can clean is either.
    @Test func cursorsDatabaseAndSnapshotsStayOutOfEveryCleanablePath() {
        let cleanable = ToolCacheCatalog.entries.filter(\.isCleanable).flatMap(\.paths)
        #expect(!cleanable.isEmpty)
        #expect(!cleanable.contains { $0.contains("state.vscdb") && !$0.hasSuffix(".backup") }, "\(cleanable)")
        #expect(!cleanable.contains { $0.hasSuffix("/snapshots") })
    }
}
