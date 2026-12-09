import CleanCore
import Foundation

/// One part of a coding tool's data, as a tile and as a line of where the tool cleans it.
public struct CodingToolPartTile: Identifiable, Hashable, Sendable {
    public let part: CodingToolUsageReport.Part

    public init(part: CodingToolUsageReport.Part) {
        self.part = part
    }

    public var id: String { part.id }
    public var title: String { part.title }
    /// Under the title: the count ("393 transcripts") or the caption ("checkpoints").
    public var detail: String? { part.detail }
    public var bytes: Int64 { part.bytes }
    public var sizeText: String { DisplayText.bytes(bytes) }
    public var whereToClean: String { part.whereToClean }
}

/// One of the largest files or folders of a coding tool's data.
public struct CodingToolItemRow: Identifiable, Hashable, Sendable {
    public let item: CodingToolUsageReport.Item
    /// The title of the part it belongs to: "Temporary files".
    public let partTitle: String
    /// The folder it is in, home as "~": "~/.codex/tmp".
    public let folderText: String

    public init(item: CodingToolUsageReport.Item, partTitle: String, folderText: String) {
        self.item = item
        self.partTitle = partTitle
        self.folderText = folderText
    }

    public var id: String { item.path }
    public var title: String { item.name }
    public var bytes: Int64 { item.bytes }
    public var sizeText: String { DisplayText.bytes(bytes) }
}
