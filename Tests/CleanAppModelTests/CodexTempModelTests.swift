@testable import CleanAppModel
@testable import CleanCore
import CleanTestSupport
import Foundation
import Testing

/// The Codex usage screen's old temporary folders: nothing starts ticked, and what is ticked moves to the Trash (the
/// test's own) under the cleanup guard.
@Suite("Old Codex folders on screen")
@MainActor
struct CodexTempModelTests {
    private func makeWorld() throws -> (home: FakeHome, model: CodexTempModel, trash: URL) {
        let home = try FakeHome()
        try home.addFile(".codex/tmp/audit/report.md", kibibytes: 8)
        try home.addFile(".codex/tmp/merge/run.log", kibibytes: 64)
        var environment = home.environment()
        let now = Date().addingTimeInterval(20 * 86_400)
        environment.now = { now }
        try home.addFile(".codex/tmp/busy/a.txt", kibibytes: 4)
        try FileManager.default.setAttributes([.modificationDate: now],
                                              ofItemAtPath: home.url.appending(path: ".codex/tmp/busy/a.txt").path)
        let model = CodexTempModel(app: AppModel(environment: environment))
        let trash = try home.addFolder("fake-trash")
        model.cleaner.captureCwdIndex = { ProcessCwdIndex(entries: []) }
        model.cleaner.moveToTrash = { url in
            let target = trash.appending(path: url.lastPathComponent)
            try FileManager.default.moveItem(at: url, to: target)
            return target
        }
        return (home, model, trash)
    }

    @Test func nothingStartsTickedAndTheTickedOnesMove() async throws {
        let (home, model, trash) = try makeWorld()
        defer { home.remove() }
        let moves = Box(0)
        model.onMoved = { moves.value += 1 }
        #expect(model.title == nil && model.detail == "Looking for old temporary folders…")
        await model.loadIfNeeded()
        #expect(model.title == "2 folders, \(DisplayText.bytes(72 * 1024))")
        #expect(model.leftAloneText == "1 more is left alone: changed in the last 14 days, in use, or not readable.")
        #expect(model.ageText(try #require(model.folders.first)).hasPrefix("Last changed "))

        model.begin()
        #expect(model.isShowingSheet && model.picked.isEmpty && !model.canMove && model.confirmTitle == "Move to the Trash")
        #expect(await model.movePicked() == nil, "nothing ticked: nothing to do")
        model.pickAll()
        #expect(model.picked == ["merge", "audit"])
        model.toggle("merge")
        model.toggle("busy")
        #expect(model.picked == ["audit"], "only what is offered can be ticked")
        #expect(model.confirmTitle == "Move 1 folder to the Trash" && model.pickedBytes == 8 * 1024)

        let report = try #require(await model.movePicked())
        #expect(report.summary == "Moved 1 folder (\(DisplayText.bytes(8 * 1024))) to the Trash. Its space comes back when you empty it.")
        #expect(report.trashed == [trash.appending(path: "audit")] && report.problems.isEmpty && report.succeeded)
        #expect(model.folders.map(\.name) == ["merge"] && moves.value == 1)
        #expect(model.app.logEntries.map(\.action) == [.codexTempTrash])
        model.dismiss()
        model.begin()
        #expect(model.report == nil && model.picked.isEmpty, "opened again: nothing ticked")
    }

    @Test func aBusyLockMovesNothing() async throws {
        let (home, model, trash) = try makeWorld()
        defer { home.remove() }
        await model.refresh()
        model.begin()
        model.pickAll()
        let lock = try #require(try CleanupLock.tryAcquire(environment: model.app.environment))
        let report = try #require(await model.movePicked())
        lock.release()
        #expect(report.summary.hasPrefix("Nothing was moved. ") && !report.succeeded)
        #expect(try FileManager.default.contentsOfDirectory(atPath: trash.path).isEmpty)
        #expect(model.folders.count == 2)
    }

    @Test func eachProblemSaysWhichFolderAndWhy() async throws {
        let (home, model, _) = try makeWorld()
        defer { home.remove() }
        await model.refresh()
        model.begin()
        model.pickAll()
        try home.addFile(".codex/tmp/audit/new.md", kibibytes: 4)
        try FileManager.default.setAttributes([.modificationDate: model.app.environment.now()],
                                              ofItemAtPath: home.url.appending(path: ".codex/tmp/audit/new.md").path)
        let report = try #require(await model.movePicked())
        #expect(report.movedCount == 1)
        #expect(report.problems == ["audit: left alone, something in it changed in the last 14 days"])
    }

    @Test func theCardSaysWhenThereIsNothing() async throws {
        let home = try FakeHome()
        defer { home.remove() }
        let model = CodexTempModel(app: AppModel(environment: home.environment()))
        await model.refresh()
        #expect(model.title == nil && model.leftAloneText == nil)
        #expect(model.detail == "No old ones. Bonsai offers a folder here once nothing in it has changed for 14 days.")
    }
}
