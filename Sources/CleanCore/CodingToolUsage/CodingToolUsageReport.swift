import Foundation

/// Where a coding tool's own data takes disk space, part by part (`CodingToolLayout`). Read-only: Bonsai only measures
/// these folders and says where the tool itself cleans each part.
public struct CodingToolUsageReport: Sendable, Codable, Equatable {
    /// One of the tool's folders and what it holds in all.
    public struct Folder: Sendable, Codable, Hashable {
        public var path: String
        public var exists: Bool
        public var bytes: Int64

        public init(path: String, exists: Bool, bytes: Int64) {
            self.path = path
            self.exists = exists
            self.bytes = bytes
        }
    }

    /// One part: a tile on the usage screen.
    public struct Part: Sendable, Codable, Hashable, Identifiable {
        public var id: String
        public var title: String
        public var caption: String?
        /// What the part counts (folders, transcripts, checkouts); nil when it counts nothing or isn't there.
        public var count: Int?
        /// The counted thing, singular: "transcript".
        public var countUnit: String?
        public var bytes: Int64
        /// The paths the part names, whether or not they exist; empty for the other part.
        public var paths: [String]
        public var whereToClean: String

        public init(
            id: String,
            title: String,
            caption: String? = nil,
            count: Int? = nil,
            countUnit: String? = nil,
            bytes: Int64,
            paths: [String] = [],
            whereToClean: String
        ) {
            self.id = id
            self.title = title
            self.caption = caption
            self.count = count
            self.countUnit = countUnit
            self.bytes = bytes
            self.paths = paths
            self.whereToClean = whereToClean
        }

        /// "393 transcripts", "1 checkout"; nil when there is no count.
        public var countText: String? {
            guard let count, let countUnit else { return nil }
            return "\(count) \(count == 1 ? countUnit : countUnit + "s")"
        }

        /// Under the title: the count, else the caption.
        public var detail: String? { countText ?? caption }
    }

    /// One of the largest files or folders.
    public struct Item: Sendable, Codable, Hashable, Identifiable {
        /// Its own name: `state.vscdb`, a task folder's name.
        public var name: String
        public var path: String
        /// The part it belongs to.
        public var partID: String
        public var bytes: Int64

        public init(name: String, path: String, partID: String, bytes: Int64) {
            self.name = name
            self.path = path
            self.partID = partID
            self.bytes = bytes
        }

        public var id: String { path }
    }

    public var tool: CodingTool
    public var folders: [Folder]
    /// Every part in the layout's order, the other part last; parts with nothing in them included.
    public var parts: [Part]
    /// The largest items, largest first; empty ones left out.
    public var largest: [Item]
    /// Things that went wrong without stopping the scan (an unreadable folder, a failed `du`).
    public var warnings: [String]

    public init(tool: CodingTool, folders: [Folder] = [], parts: [Part] = [], largest: [Item] = [], warnings: [String] = []) {
        self.tool = tool
        self.folders = folders
        self.parts = parts
        self.largest = largest
        self.warnings = warnings
    }

    public var totalBytes: Int64 { parts.reduce(0) { $0 + $1.bytes } }

    /// Whether any of the tool's folders is on this Mac. False: the tool isn't installed here, or has never run.
    public var hasData: Bool { folders.contains(where: \.exists) }

    public func part(_ id: String) -> Part? {
        parts.first { $0.id == id }
    }
}
