@testable import CleanAppModel
import CleanCore
import CleanTestSupport
import Foundation
import Testing

@Suite("Code folders")
@MainActor
struct CodeFoldersModelTests {
    /// A home with an empty ~/Documents/GitHub (the default root, so the scan finds no repo there) and repos elsewhere:
    /// two in ~/Documents/github1 and one in ~/Documents/github2. Nothing saved in settings.
    private func makeWorld() async throws -> (GitFixture, AppModel, SettingsModel, CodeFoldersModel) {
        let fixture = try GitFixture()
        let documents = Self.documents(fixture)
        try await fixture.makeRepo("api", in: documents.appending(path: "github1", directoryHint: .isDirectory))
        try await fixture.makeRepo("web", in: documents.appending(path: "github1", directoryHint: .isDirectory))
        try await fixture.makeRepo("app", in: documents.appending(path: "github2", directoryHint: .isDirectory))
        try FileManager.default.createDirectory(
            at: documents.appending(path: "GitHub", directoryHint: .isDirectory), withIntermediateDirectories: true
        )
        let app = AppModel(environment: fixture.environment(), git: fixture.git)
        let settings = SettingsModel(app: app)
        return (fixture, app, settings, CodeFoldersModel(settings: settings))
    }

    private static func documents(_ fixture: GitFixture) -> URL {
        fixture.home.appending(path: "Documents", directoryHint: .isDirectory)
    }

    private func savedNames(_ settings: SettingsModel) -> [String] {
        settings.scanRoots.map { URL(fileURLWithPath: $0).lastPathComponent }
    }

    @Test func aRootWithNoRepoOffersTheFoldersThatHaveSomeAllTicked() async throws {
        let (fixture, app, settings, model) = try await makeWorld()
        defer { fixture.remove() }
        await app.refresh()
        #expect(app.roots.map(\.lastPathComponent) == ["GitHub"])
        #expect(model.needsCodeFolders, "the default root holds no repo")
        #expect(model.rootsText == "~/Documents/GitHub")

        await model.find()
        #expect(model.folders.map { "\($0.url.lastPathComponent): \($0.repoCount)" } == ["github1: 2", "github2: 1"])
        #expect(model.selected == Set(model.folders.map(\.url)), "everything found is ticked")

        let scans = app.scanCount
        #expect(await model.addSelected() == 2)
        #expect(savedNames(settings) == ["github1", "github2"], "both folders become scan roots")
        #expect(app.scanCount == scans + 1, "one scan for both")
        #expect(app.scan?.repos.count == 3)
        #expect(!model.needsCodeFolders)
    }

    @Test func anUntickedFolderIsLeftOut() async throws {
        let (fixture, app, settings, model) = try await makeWorld()
        defer { fixture.remove() }
        await app.refresh()
        await model.find()
        let github2 = try #require(model.folders.first { $0.url.lastPathComponent == "github2" })
        model.toggle(github2.url)
        #expect(await model.addSelected() == 1)
        #expect(savedNames(settings) == ["github1"])
    }

    @Test func addingSeveralRootsSkipsDuplicatesMissingAndRefusedFoldersAndScansOnce() async throws {
        let (fixture, app, settings, _) = try await makeWorld()
        defer { fixture.remove() }
        let documents = Self.documents(fixture)
        let github1 = documents.appending(path: "github1", directoryHint: .isDirectory)
        let scans = app.scanCount
        let added = await settings.addRoots([
            github1, github1, documents.appending(path: "missing"), URL(fileURLWithPath: "/", isDirectory: true),
        ])
        #expect(added == 1)
        #expect(savedNames(settings) == ["github1"])
        #expect(app.scanCount == scans + 1)
        #expect(await settings.addRoots([github1]) == 0, "already a root")
    }

    @Test func aRootBonsaiCantReadIsNamed() async throws {
        let (fixture, app, _, model) = try await makeWorld()
        let root = Self.documents(fixture).appending(path: "GitHub", directoryHint: .isDirectory)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: root.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.path)
            fixture.remove()
        }
        await app.refresh()
        #expect(model.needsCodeFolders)
        #expect(model.unreadableRoot.map { URL(fileURLWithPath: $0).lastPathComponent } == "GitHub",
                "the card can say macOS kept Bonsai out")
    }
}
