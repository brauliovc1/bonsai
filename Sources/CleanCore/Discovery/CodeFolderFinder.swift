import Foundation

/// The folders on this Mac that hold git repos, to offer as scan roots when there is no folder to scan or the scan
/// roots hold no repo (the Overview's "Where do you keep your code?"). It walks the home folder's own folders with
/// `RepoDiscovery` and counts the repos it finds by the folder that holds them: `~/Documents/github1/api` and
/// `~/Documents/github1/web` make `~/Documents/github1`, 2 repos, and `~/Documents/github2/app` makes a second
/// suggestion. A repo right in the home folder (`~/api`) is suggested itself: the home folder can't be a scan root.
/// Read-only.
///
/// The home folder's folders that don't hold code (Library, Applications, Movies, Music, Pictures, Public) are left
/// out, and so are Desktop and Downloads, which macOS would ask permission for; "Choose folder…" covers those.
/// Documents is walked: the default scan root is in it, so macOS has asked about it already.
public struct CodeFolderFinder: Sendable {
    public struct Folder: Equatable, Hashable, Sendable {
        public let url: URL
        public let repoCount: Int

        public init(url: URL, repoCount: Int) {
            self.url = url
            self.repoCount = repoCount
        }
    }

    public static let skippedHomeFolders: Set<String> = [
        "Library", "Applications", "Movies", "Music", "Pictures", "Public", "Desktop", "Downloads",
    ]

    public let home: URL
    /// How deep below each of the home folder's folders repos are looked for (`RepoDiscovery`'s depth).
    public var maxDepth: Int

    public init(home: URL, maxDepth: Int = 3) {
        self.home = home
        self.maxDepth = maxDepth
    }

    /// The folders holding at least one repo, most repos first, then by path.
    public func find() -> [Folder] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: home.path)) ?? []
        let places = names.sorted()
            .filter { !$0.hasPrefix(".") && !Self.skippedHomeFolders.contains($0) }
            .map { home.appending(path: $0, directoryHint: .isDirectory) }
            .filter(Self.isRealDirectory)
        let repos = RepoDiscovery(maxDepth: maxDepth).discover(roots: places).repos
        let homePath = home.standardizedFileURL.path
        var counts: [String: Int] = [:]
        for repo in repos {
            let parent = repo.deletingLastPathComponent().standardizedFileURL
            let folder = parent.path == homePath ? repo.standardizedFileURL : parent
            counts[folder.path, default: 0] += 1
        }
        return counts
            .map { Folder(url: URL(fileURLWithPath: $0.key, isDirectory: true), repoCount: $0.value) }
            .sorted { $0.repoCount != $1.repoCount ? $0.repoCount > $1.repoCount : $0.url.path < $1.url.path }
    }

    /// A folder, not a symlink to one.
    private static func isRealDirectory(_ url: URL) -> Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else { return false }
        return attributes[.type] as? FileAttributeType == .typeDirectory
    }
}
