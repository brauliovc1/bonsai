import CleanCore
import Foundation
import Observation

/// "Where do you keep your code?": when there is no folder to scan, or the scan roots hold no git repo, the folders on
/// this Mac that do hold repos (`CodeFolderFinder`), each with how many, ticked so that one confirm adds them all as
/// scan roots (`~/Documents/github1` and `~/Documents/github2` both, say). Nothing is saved until then.
@MainActor
@Observable
public final class CodeFoldersModel {
    public let settings: SettingsModel
    /// Found folders, most repos first; the scan's own roots are left out.
    public private(set) var folders: [CodeFolderFinder.Folder] = []
    public private(set) var isFinding = false
    /// A search has finished since launch (or since `find()` was last called).
    public private(set) var hasSearched = false
    public private(set) var isAdding = false
    /// The ticked folders: all of them once found.
    public var selected: Set<URL> = []

    @ObservationIgnored private let finder: @Sendable () -> [CodeFolderFinder.Folder]

    /// `finder`: tests pass their own; the app looks in the home folder.
    public init(settings: SettingsModel, finder: (@Sendable () -> [CodeFolderFinder.Folder])? = nil) {
        self.settings = settings
        let home = settings.app.environment.homeDirectory
        self.finder = finder ?? { CodeFolderFinder(home: home).find() }
    }

    /// There is no folder to scan, or the last scan found no repo in its roots.
    public var needsCodeFolders: Bool {
        let app = settings.app
        guard app.problem == nil, app.lastScanAt != nil, !app.isScanning else { return false }
        return app.roots.isEmpty || (app.scan?.repos.isEmpty ?? false)
    }

    /// The roots the last scan looked in, as "~/Documents/GitHub"-style text; empty when there were none.
    public var rootsText: String {
        settings.app.roots.map { CodeFoldersModel.tildePath($0, home: settings.app.environment.homeDirectory) }
            .joined(separator: ", ")
    }

    /// A root the last scan couldn't read: on a Mac that is usually privacy settings (Files and Folders).
    public var unreadableRoot: String? {
        guard let scan = settings.app.scan else { return nil }
        let roots = Set(scan.roots)
        return scan.issues.first { $0.kind == .unreadableFolder && roots.contains($0.path ?? "") }?.path
    }

    public func findIfNeeded() async {
        guard !hasSearched, !isFinding else { return }
        await find()
    }

    /// Looks again (off the main thread) and ticks everything found.
    public func find() async {
        isFinding = true
        let finder = self.finder
        let found = await Task.detached { finder() }.value
        let roots = Set(settings.app.roots.map { CanonicalPath.resolve($0) })
        folders = found.filter { !roots.contains(CanonicalPath.resolve($0.url)) }
        selected = Set(folders.map(\.url))
        isFinding = false
        hasSearched = true
    }

    public func toggle(_ url: URL) {
        if selected.contains(url) { selected.remove(url) } else { selected.insert(url) }
    }

    /// Adds the ticked folders as scan roots and scans once. Returns how many were added.
    @discardableResult
    public func addSelected() async -> Int {
        let urls = folders.map(\.url).filter { selected.contains($0) }
        return await add(urls)
    }

    /// Adds folders chosen another way ("Choose folder…") and scans once.
    @discardableResult
    public func add(_ urls: [URL]) async -> Int {
        guard !urls.isEmpty else { return 0 }
        isAdding = true
        defer { isAdding = false }
        return await settings.addRoots(urls)
    }

    /// "~/Documents/github1" for a folder in the home folder, the full path otherwise.
    public static func tildePath(_ url: URL, home: URL) -> String {
        for (homePath, path) in [(home.standardizedFileURL.path, url.standardizedFileURL.path),
                                 (home.resolvingSymlinksInPath().path, url.resolvingSymlinksInPath().path)]
        where path.hasPrefix(homePath + "/") {
            return "~" + path.dropFirst(homePath.count)
        }
        return url.standardizedFileURL.path
    }
}
