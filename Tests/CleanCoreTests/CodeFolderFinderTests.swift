import CleanCore
import CleanTestSupport
import Foundation
import Testing

/// The finder only looks at the file system, so these fixtures fake repos with `.git` folders in a pretend home.
@Suite("CodeFolderFinder")
struct CodeFolderFinderTests {
    private let fileManager = FileManager.default

    @discardableResult
    private func folder(_ base: URL, _ relative: String) throws -> URL {
        let url = base.appending(path: relative, directoryHint: .isDirectory)
        try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func repo(_ base: URL, _ relative: String) throws {
        try folder(folder(base, relative), ".git")
    }

    private func found(_ home: URL, maxDepth: Int = 3) -> [String] {
        CodeFolderFinder(home: home, maxDepth: maxDepth).find().map { folder in
            "\(CanonicalPath.relativePath(of: folder.url, to: home) ?? folder.url.path): \(folder.repoCount)"
        }
    }

    @Test func foldersHoldingReposAreSuggestedWithTheirCounts() throws {
        let home = try TemporaryDirectory()
        defer { home.remove() }
        try repo(home.url, "Documents/github1/api")
        try repo(home.url, "Documents/github1/web")
        try repo(home.url, "Documents/github2/app")
        try repo(home.url, "Developer/tool")
        try folder(home.url, "Documents/notes")
        // A repo inside a repo's dependencies is not a repo of its own.
        try repo(home.url, "Documents/github1/api/node_modules/pkg")

        #expect(found(home.url) == ["Documents/github1: 2", "Developer: 1", "Documents/github2: 1"],
                "github1 and github2 are offered apart, most repos first")
    }

    @Test func aRepoRightInTheHomeFolderIsSuggestedItself() throws {
        let home = try TemporaryDirectory()
        defer { home.remove() }
        try repo(home.url, "api")
        #expect(found(home.url) == ["api: 1"], "the home folder itself can't be a scan root")
    }

    @Test func foldersThatDontHoldCodeOrAskPermissionAreLeftOut() throws {
        let home = try TemporaryDirectory()
        defer { home.remove() }
        for place in ["Library/x", "Downloads/y", "Desktop/z", "Pictures/p", ".hidden/h"] {
            try repo(home.url, place)
        }
        try repo(home.url, "code/kept")
        #expect(found(home.url) == ["code: 1"])
    }

    @Test func reposDeeperThanTheLimitAreNotFound() throws {
        let home = try TemporaryDirectory()
        defer { home.remove() }
        try repo(home.url, "Documents/a/b/c")
        try repo(home.url, "Documents/a/b/c/d/deep")
        #expect(found(home.url) == ["Documents/a/b: 1"], "Documents is depth 0, so depth 3 is the deepest repo")
        #expect(found(home.url, maxDepth: 2).isEmpty)
    }

    @Test func nothingFoundIsAnEmptyList() throws {
        let home = try TemporaryDirectory()
        defer { home.remove() }
        try folder(home.url, "Documents/empty")
        #expect(found(home.url).isEmpty)
    }
}
