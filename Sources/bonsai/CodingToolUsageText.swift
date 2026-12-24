import CleanCore
import Foundation

/// The `codex-usage` and `cursor-usage` report as text: the total, a line per part, the largest items, where the tool
/// cleans each part, and the folders Bonsai read.
struct CodingToolUsageText {
    let report: CodingToolUsageReport
    let homeDirectory: URL

    func render() -> String {
        let name = report.tool.name
        guard report.hasData else {
            return "No \(name) data on this Mac: looked in \(folderList(withSizes: false))."
        }
        var lines = ["\(name) data: \(ByteFormatting.string(report.totalBytes)) in total. This only reads the folders.", ""]

        let parts = report.parts.filter { $0.bytes > 0 }
        lines += AlignedColumns.lines(
            parts.map { ["  " + ByteFormatting.string($0.bytes), $0.title, $0.detail ?? ""] },
            rightAligned: [0]
        )

        if !report.largest.isEmpty {
            lines += ["", "Largest items:"]
            let titles = Dictionary(uniqueKeysWithValues: report.parts.map { ($0.id, $0.title) })
            lines += AlignedColumns.lines(
                report.largest.map { item in
                    ["  " + ByteFormatting.string(item.bytes), TildePath.abbreviate(item.path, home: homeDirectory),
                     "(\(titles[item.partID] ?? item.partID))"]
                },
                rightAligned: [0]
            )
        }

        if !parts.isEmpty {
            // The app can move Codex's old temporary folders to the Trash; nothing else here is ever deleted.
            lines += ["", report.tool == .codex ? "Where to clean:" : "Where to clean (Bonsai never deletes \(name)'s data):"]
            lines += parts.map { "  \($0.title): \($0.whereToClean)" }
        }

        lines += ["", "Read \(folderList(withSizes: true))."]
        return lines.joined(separator: "\n")
    }

    /// "~/.codex (19.2 GB) and ~/Library/Application Support/Codex (410.3 MB)"; a folder that isn't there says so.
    private func folderList(withSizes: Bool) -> String {
        let names = report.folders.map { folder in
            let path = TildePath.abbreviate(folder.path, home: homeDirectory)
            guard withSizes else { return path }
            return path + (folder.exists ? " (\(ByteFormatting.string(folder.bytes)))" : " (not there)")
        }
        switch names.count {
        case 0: return "nothing"
        case 1: return names[0]
        default: return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
        }
    }
}
