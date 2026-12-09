import Foundation

/// Measures a coding tool's own data part by part, following its `CodingToolLayout`.
///
/// Read-only by design, like `ClaudeUsageScanner`: this folder has no delete, trash or save API, and a test fails if one
/// appears. Each byte is measured once, with `du`: a claimed path on its own (or entry by entry), a folder that only leads
/// to claimed paths further down is opened rather than measured, and every other entry is measured for the other part.
/// Folders are listed as they are found, so task folders, extensions and checkouts are whatever the tool made.
public struct CodingToolUsageScanner: Sendable {
    public static let largestItemCount = 15

    public var environment: CleanEnvironment

    public init(environment: CleanEnvironment) {
        self.environment = environment
    }

    /// A file or folder `du` measures, and where its bytes go.
    struct Unit {
        var url: URL
        /// Its folder's index in the layout.
        var folder: Int
        var partID: String
        /// The item of the largest list it adds to, as a path relative to its folder ("" is the folder itself).
        var item: String
        var isDirectory: Bool
    }

    /// The part a claimed path belongs to.
    private struct Target {
        var partID: String
        var item: String
        var listing: CodingToolLayout.Listing
    }

    private struct ItemKey: Hashable {
        var folder: Int
        var partID: String
        var item: String
    }

    public func scan(_ tool: CodingTool) async -> CodingToolUsageReport {
        await scan(CodingToolLayout.of(tool, in: environment))
    }

    /// Whether any of the tool's folders is on this Mac: a look, nothing measured (the sidebar leaves out a tool with
    /// none).
    public func hasData(_ tool: CodingTool) -> Bool {
        CodingToolLayout.of(tool, in: environment).folders.contains { FileManager.default.fileExists(atPath: $0.url.path) }
    }

    /// `layout`: one of the tools' layouts, or a test's own.
    func scan(_ layout: CodingToolLayout) async -> CodingToolUsageReport {
        let present = layout.folders.map { FileManager.default.fileExists(atPath: $0.url.path) }
        guard let du = environment.tools.du else {
            return Self.report(layout, present: present, sizes: [:], units: [], counts: [:],
                               warnings: ["/usr/bin/du not found; \(layout.tool.name) data sizes skipped"])
        }
        var warnings: [String] = []
        var units: [Unit] = []
        for (index, folder) in layout.folders.enumerated() where present[index] {
            units += Self.units(in: folder, index: index, layout: layout, warnings: &warnings)
        }
        let measured = await DirectorySizer(du: du).allocatedSizes(ofItems: units.map(\.url))
        warnings += measured.issues.map(\.description)
        var counts: [String: Int] = [:]
        for part in layout.parts {
            counts[part.id] = Self.count(of: part, layout: layout, present: present, units: units)
        }
        return Self.report(layout, present: present, sizes: measured.sizes, units: units, counts: counts, warnings: warnings)
    }

    // MARK: What is measured

    /// One folder's units: every byte in the folder is in exactly one of them.
    static func units(
        in folder: CodingToolLayout.Folder,
        index: Int,
        layout: CodingToolLayout,
        warnings: inout [String]
    ) -> [Unit] {
        var targets: [String: Target] = [:]
        for part in layout.parts {
            for claim in part.claims where claim.folder == folder.id {
                targets[claim.path] = Target(partID: part.id, item: claim.path, listing: part.listing)
                for suffix in claim.companions {
                    targets[claim.path + suffix] = Target(partID: part.id, item: claim.path, listing: .each)
                }
            }
        }
        if let whole = targets[""] {
            return units(of: whole, at: folder.url, relative: "", folder: index, warnings: &warnings)
        }
        return walk(folder.url, relative: "", folder: index, targets: targets, otherID: layout.other.id, warnings: &warnings)
    }

    /// The units a claimed path makes: itself, or each of its entries.
    private static func units(
        of target: Target,
        at url: URL,
        relative: String,
        folder: Int,
        warnings: inout [String]
    ) -> [Unit] {
        guard target.listing == .entries, isDirectory(url) else {
            return [Unit(url: url, folder: folder, partID: target.partID, item: target.item, isDirectory: isDirectory(url))]
        }
        return entries(of: url, warnings: &warnings).map { entry in
            Unit(url: entry, folder: folder, partID: target.partID, item: join(relative, entry.lastPathComponent),
                 isDirectory: isDirectory(entry))
        }
    }

    /// The units of `directory`'s entries: claimed ones for their part, folders on the way to a claimed path opened,
    /// everything else for the other part.
    private static func walk(
        _ directory: URL,
        relative: String,
        folder: Int,
        targets: [String: Target],
        otherID: String,
        warnings: inout [String]
    ) -> [Unit] {
        var result: [Unit] = []
        for entry in entries(of: directory, warnings: &warnings) {
            let path = join(relative, entry.lastPathComponent)
            if let target = targets[path] {
                result += units(of: target, at: entry, relative: path, folder: folder, warnings: &warnings)
            } else if isDirectory(entry), targets.keys.contains(where: { $0.hasPrefix(path + "/") }) {
                result += walk(entry, relative: path, folder: folder, targets: targets, otherID: otherID, warnings: &warnings)
            } else {
                result.append(Unit(url: entry, folder: folder, partID: otherID, item: path, isDirectory: isDirectory(entry)))
            }
        }
        return result
    }

    // MARK: Counts

    /// What `part` counts, or nil when it counts nothing or none of its paths is there.
    static func count(of part: CodingToolLayout.Part, layout: CodingToolLayout, present: [Bool], units: [Unit]) -> Int? {
        guard let count = part.count else { return nil }
        let claimed = part.claims.compactMap { claim -> URL? in
            guard let index = layout.folders.firstIndex(where: { $0.id == claim.folder }), present[index] else { return nil }
            let url = url(of: claim.path, in: layout.folders[index].url)
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }
        guard !claimed.isEmpty else { return nil }
        switch count {
        case .folders:
            return units.filter { $0.partID == part.id && $0.isDirectory && !$0.url.lastPathComponent.hasPrefix(".") }.count
        case .files:
            return claimed.reduce(0) { $0 + fileCount(under: $1) }
        case .checkouts:
            return claimed.reduce(0) { $0 + checkoutCount(in: $1) }
        }
    }

    /// Regular files anywhere under `url` (1 when it is a file itself), `.DS_Store` left out. A link to a folder is
    /// followed (the enumerator alone lists nothing inside one).
    private static func fileCount(under url: URL) -> Int {
        guard isDirectory(url) else { return 1 }
        let enumerator = FileManager.default.enumerator(
            at: URL(fileURLWithPath: CanonicalPath.resolve(url)),
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [],
            errorHandler: { _, _ in true }
        )
        var count = 0
        while let file = enumerator?.nextObject() as? URL {
            guard file.lastPathComponent != ".DS_Store" else { continue }
            if (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true {
                count += 1
            }
        }
        return count
    }

    /// Git checkouts in `folder`: each folder in it with a `.git` (a file for a linked worktree, a folder for a clone),
    /// or else each folder one level further down with one (`<task>/<repo>`).
    private static func checkoutCount(in folder: URL) -> Int {
        visibleFolders(in: folder).reduce(0) { total, entry in
            hasGit(entry) ? total + 1 : total + visibleFolders(in: entry).filter(hasGit).count
        }
    }

    private static func visibleFolders(in folder: URL) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { !$0.hasPrefix(".") }.map { folder.appending(path: $0) }.filter(isDirectory)
    }

    private static func hasGit(_ folder: URL) -> Bool {
        FileManager.default.fileExists(atPath: folder.appending(path: ".git").path)
    }

    // MARK: The report

    private static func report(
        _ layout: CodingToolLayout,
        present: [Bool],
        sizes: [String: Int64],
        units: [Unit],
        counts: [String: Int],
        warnings: [String]
    ) -> CodingToolUsageReport {
        let measured = units.compactMap { unit in sizes[unit.url.path].map { (unit: unit, bytes: $0) } }
        let folders = layout.folders.enumerated().map { index, folder in
            CodingToolUsageReport.Folder(
                path: folder.url.path,
                exists: present[index],
                bytes: measured.filter { $0.unit.folder == index }.reduce(0) { $0 + $1.bytes }
            )
        }
        let parts = layout.allParts.map { part in
            CodingToolUsageReport.Part(
                id: part.id,
                title: part.title,
                caption: part.caption,
                count: counts[part.id],
                countUnit: part.count?.unit,
                bytes: measured.filter { $0.unit.partID == part.id }.reduce(0) { $0 + $1.bytes },
                paths: part.claims.compactMap { claim in
                    layout.folders.first { $0.id == claim.folder }.map { url(of: claim.path, in: $0.url).path }
                },
                whereToClean: part.whereToClean
            )
        }
        // An item adds up its units: a database and its journals are one.
        var itemBytes: [ItemKey: Int64] = [:]
        for (unit, bytes) in measured {
            itemBytes[ItemKey(folder: unit.folder, partID: unit.partID, item: unit.item), default: 0] += bytes
        }
        let items = itemBytes.compactMap { key, bytes -> CodingToolUsageReport.Item? in
            guard bytes > 0 else { return nil }
            let url = url(of: key.item, in: layout.folders[key.folder].url)
            return CodingToolUsageReport.Item(name: url.lastPathComponent, path: url.path, partID: key.partID, bytes: bytes)
        }
        // Largest first; equal sizes by path, so the order is the same on every run.
        .sorted { $0.bytes != $1.bytes ? $0.bytes > $1.bytes : $0.path < $1.path }
        return CodingToolUsageReport(
            tool: layout.tool,
            folders: folders,
            parts: parts,
            largest: Array(items.prefix(largestItemCount)),
            warnings: warnings
        )
    }

    // MARK: Paths

    /// The entries of a folder, by name, hidden ones included (they take space too); `.DS_Store` is never one. An
    /// unreadable folder adds a warning and has none. Listed by path, which follows a folder that is a link (a
    /// `~/.cursor` moved to another disk); the URL listing can't open one. Entries keep the path as given.
    private static func entries(of directory: URL, warnings: inout [String]) -> [URL] {
        do {
            return try FileManager.default
                .contentsOfDirectory(atPath: directory.path)
                .filter { $0 != ".DS_Store" }
                .sorted()
                .map { directory.appending(path: $0) }
        } catch {
            warnings.append("\(directory.path): \(error.localizedDescription)")
            return []
        }
    }

    /// A folder, or a link to one.
    private static func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    static func url(of relative: String, in folder: URL) -> URL {
        relative.isEmpty ? folder : folder.appending(path: relative)
    }

    private static func join(_ relative: String, _ name: String) -> String {
        relative.isEmpty ? name : relative + "/" + name
    }
}
