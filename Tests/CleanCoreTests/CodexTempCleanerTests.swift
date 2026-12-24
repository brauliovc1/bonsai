@testable import CleanCore
import CleanTestSupport
import Foundation
import Testing

/// Old folders in `$CODEX_HOME/tmp`: which ones may be offered, and that a picked one only ever moves to the Trash, here
/// a folder of the test's own.
@Suite("Codex's old temporary folders")
struct CodexTempCleanerTests {
    private struct World {
        let home: FakeHome
        let trash: URL
        var cleaner: CodexTempCleaner

        /// `daysLater`: how far the clock is ahead of the moment the files are made.
        init(daysLater: Double = 20) throws {
            home = try FakeHome()
            trash = try home.addFolder("fake-trash")
            var environment = home.environment()
            let now = Date().addingTimeInterval(daysLater * 86_400)
            environment.now = { now }
            cleaner = CodexTempCleaner(environment: environment)
            cleaner.captureCwdIndex = { ProcessCwdIndex(entries: []) }
            let trash = trash
            cleaner.moveToTrash = { url in
                let target = trash.appending(path: url.lastPathComponent)
                try FileManager.default.moveItem(at: url, to: target)
                return target
            }
        }

        var log: RemovalLog { cleaner.log }
        func path(_ name: String) -> URL { home.url.appending(path: ".codex/tmp/\(name)") }
        func exists(_ name: String) -> Bool { FileManager.default.fileExists(atPath: path(name).path) }
        func trashed() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: trash.path).sorted() }

        /// Dates `path` (relative to `tmp`) that many days before the clock, below 14 to make it recent.
        func change(_ name: String, daysAgo: Double) throws {
            try FileManager.default.setAttributes(
                [.modificationDate: cleaner.now().addingTimeInterval(-daysAgo * 86_400)], ofItemAtPath: path(name).path
            )
        }
    }

    @Test func offersOnlyOldFoldersOfTasksLargestFirst() async throws {
        let world = try World()
        defer { world.home.remove() }
        try world.home.addFile(".codex/tmp/audit/report.md", kibibytes: 8)
        try world.home.addFile(".codex/tmp/merge/evidence/run.log", kibibytes: 64)
        try world.home.addFile(".codex/tmp/merge/repo/.git/HEAD", kibibytes: 4)
        // Changed deep inside 13 days ago.
        try world.home.addFile(".codex/tmp/busy/a/b/notes.md", kibibytes: 4)
        try world.change("busy/a/b/notes.md", daysAgo: 13)
        // Never offered, nor mentioned: Codex's own helpers, hidden ones, loose files and links.
        for own in ["arg0", "arg0-macos/bin", "path/x", ".cache"] { try world.home.addFolder(".codex/tmp/\(own)") }
        try world.home.addFile(".codex/tmp/loose.txt", kibibytes: 4)
        let outside = try world.home.addFolder("Documents/work")
        try FileManager.default.createSymbolicLink(at: world.path("linked"), withDestinationURL: outside)

        let report = await world.cleaner.scan()
        #expect(report.problem == nil)
        #expect(report.folders.map(\.name) == ["merge", "audit"])
        #expect(report.folders.map(\.holdsGitRepo) == [true, false])
        #expect(report.folders.map(\.bytes) == [68 * 1024, 8 * 1024])
        #expect(report.leftAlone == [.init(name: "busy", reason: .recentlyChanged)])
    }

    @Test func twoWeeksIsTheLimit() async throws {
        for (days, offered) in [(13.9, false), (14.1, true)] {
            let world = try World(daysLater: days)
            defer { world.home.remove() }
            try world.home.addFile(".codex/tmp/task/a.txt", kibibytes: 4)
            #expect(await world.cleaner.scan().folders.map(\.name) == (offered ? ["task"] : []), "\(days) days")
        }
        // Made now with an old date, as unpacking an archive does: the folder it is in was still made now.
        let world = try World(daysLater: 1)
        defer { world.home.remove() }
        try world.home.addFile(".codex/tmp/unpacked/a.txt", kibibytes: 4)
        try world.change("unpacked/a.txt", daysAgo: 400)
        #expect(await world.cleaner.scan().folders.isEmpty)
    }

    @Test func aFolderInUseOrUnreadableIsLeftAlone() async throws {
        var world = try World()
        defer { world.home.remove() }
        try world.home.addFile(".codex/tmp/used/src/a.txt", kibibytes: 4)
        try world.home.addFile(".codex/tmp/closed/secret/a.txt", kibibytes: 4)
        let secret = world.path("closed/secret").path
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: secret)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: secret) }
        let cwd = CanonicalPath.resolve(world.path("used/src"))
        world.cleaner.captureCwdIndex = { ProcessCwdIndex(entries: [.init(pid: 7, command: "zsh", cwd: cwd)]) }
        let report = await world.cleaner.scan()
        #expect(report.folders.isEmpty)
        #expect(report.leftAlone == [.init(name: "closed", reason: .unreadable), .init(name: "used", reason: .inUse(["zsh"]))])

        // Bonsai can't tell what is in use: nothing is offered.
        world.cleaner.captureCwdIndex = { .unavailable("lsof failed") }
        let blind = await world.cleaner.scan()
        #expect(blind.folders.isEmpty && blind.problem?.contains("couldn't check") == true)
    }

    @Test func aMissingOrLinkedTmpOffersNothing() async throws {
        let world = try World()
        defer { world.home.remove() }
        #expect(await world.cleaner.scan() == CodexTempReport())
        try world.home.addFolder(".codex")
        try world.home.addFile("Documents/mine/a.txt", kibibytes: 4)
        try FileManager.default.createSymbolicLink(
            at: world.home.url.appending(path: ".codex/tmp"), withDestinationURL: world.home.url.appending(path: "Documents")
        )
        let report = await world.cleaner.scan()
        #expect(report.folders.isEmpty && report.problem?.contains("is a link") == true)
    }

    @Test func aPickedFolderMovesToTheTrashAndIsLogged() async throws {
        let world = try World()
        defer { world.home.remove() }
        try world.home.addFile(".codex/tmp/audit/report.md", kibibytes: 8)
        try world.home.addFile(".codex/tmp/other/a.txt", kibibytes: 4)
        let picked = try #require(await world.cleaner.scan().folders.first { $0.name == "audit" })

        let outcome = await world.cleaner.moveToTrash(picked)
        #expect(outcome == .moved(to: world.trash.appending(path: "audit"), logError: nil))
        #expect(!world.exists("audit") && world.exists("other/a.txt"))
        #expect(FileManager.default.fileExists(atPath: world.trash.appending(path: "audit/report.md").path), "whole, not deleted")
        let entry = try #require(try world.log.entries().first)
        #expect(entry.action == .codexTempTrash && entry.mode == .manual && entry.estimatedBytes == 8 * 1024)
        #expect(entry.path == world.path("audit").path && entry.freedBytes == nil, "nothing is freed until the Trash is emptied")
        #expect(entry.notes == ["moved to the Trash as audit; its space comes back when the Trash is emptied"])
        #expect(await world.cleaner.moveToTrash(picked) == .leftAlone("it is gone"))
    }

    /// What was picked is looked at again right before it moves.
    @Test func aFolderThatChangedSinceItWasPickedStays() async throws {
        var world = try World()
        defer { world.home.remove() }
        for name in ["edited", "older", "used", "swapped"] { try world.home.addFile(".codex/tmp/\(name)/a.txt", kibibytes: 4) }
        let picked = Dictionary(uniqueKeysWithValues: await world.cleaner.scan().folders.map { ($0.name, $0) })
        #expect(picked.count == 4)

        try world.change("edited/a.txt", daysAgo: 0)
        // Still old, but not what was shown.
        try world.change("older/a.txt", daysAgo: 15)
        try FileManager.default.moveItem(at: world.path("swapped"), to: world.home.url.appending(path: "aside"))
        try world.home.addFile(".codex/tmp/swapped/other.txt", kibibytes: 4)
        #expect(await world.cleaner.moveToTrash(try #require(picked["edited"])) == .leftAlone("something in it changed in the last 14 days"))
        #expect(await world.cleaner.moveToTrash(try #require(picked["older"])) == .leftAlone("it changed since you picked it"))
        #expect(await world.cleaner.moveToTrash(try #require(picked["swapped"])) == .leftAlone("another folder has its name now"))
        let cwd = CanonicalPath.resolve(world.path("used"))
        world.cleaner.captureCwdIndex = { ProcessCwdIndex(entries: [.init(pid: 7, command: "node", cwd: cwd)]) }
        #expect(await world.cleaner.moveToTrash(try #require(picked["used"])) == .leftAlone("node works inside it"))
        world.cleaner.captureCwdIndex = { .unavailable("lsof failed") }
        #expect(await world.cleaner.moveToTrash(try #require(picked["used"])) == .leftAlone("Bonsai couldn't check which apps use it"))

        #expect(try world.trashed().isEmpty && world.log.entries().isEmpty)
        #expect(["edited", "older", "used", "swapped"].allSatisfy(world.exists))
    }

    @Test func aTrashThatRefusesLeavesTheFolderAndLogsNothing() async throws {
        struct NoTrash: LocalizedError { var errorDescription: String? { "The volume has no Trash." } }
        var world = try World()
        defer { world.home.remove() }
        try world.home.addFile(".codex/tmp/task/a.txt", kibibytes: 4)
        world.cleaner.moveToTrash = { _ in throw NoTrash() }
        let picked = try #require(await world.cleaner.scan().folders.first)
        #expect(await world.cleaner.moveToTrash(picked) == .failed("The volume has no Trash."))
        #expect(try world.exists("task") && world.log.entries().isEmpty)
    }
}
