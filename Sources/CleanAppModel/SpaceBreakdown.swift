/// The Overview's bar (PLAN §8.3): the free space Bonsai would leave, as free space now and the part Bonsai can free.
/// Used space it can't free (macOS, apps, your own files) isn't part of the bar: nothing on screen could act on it,
/// so the disk's size and how full it is are words in the disk line instead.
public struct SpaceBreakdown: Equatable, Sendable {
    public let totalBytes: Int64
    public let freeBytes: Int64
    /// What Bonsai can free, at most the used space.
    public let canFreeBytes: Int64

    /// nil when the disk's size or free space is unknown.
    public init?(free: Int64?, total: Int64?, canFree: Int64) {
        guard let free, let total, total > 0 else { return nil }
        totalBytes = total
        freeBytes = min(max(free, 0), total)
        canFreeBytes = min(max(canFree, 0), total - freeBytes)
    }

    public var usedBytes: Int64 { totalBytes - freeBytes }

    /// Free once everything Bonsai can free is freed: the bar's whole length ("from 64.6 GB to 85.3 GB free").
    public var afterBytes: Int64 { freeBytes + canFreeBytes }

    /// Free space now and what can go as shares of the bar: 0...1, together 1; both 0 when the bar has no length.
    public var freeFraction: Double { afterBytes > 0 ? Double(freeBytes) / Double(afterBytes) : 0 }
    public var canFreeFraction: Double { afterBytes > 0 ? Double(canFreeBytes) / Double(afterBytes) : 0 }

    /// How full the disk is, for the disk line ("86% used").
    public var usedPercent: Int { Int((Double(usedBytes) / Double(totalBytes) * 100).rounded()) }

    public var freeText: String { "Free \(DisplayText.bytes(freeBytes))" }
    public var canFreeText: String { "Can free \(DisplayText.bytes(canFreeBytes))" }
    public var afterText: String { "\(DisplayText.bytes(afterBytes)) free after cleaning" }
}
