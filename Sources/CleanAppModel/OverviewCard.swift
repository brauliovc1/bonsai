/// One card of the Overview: a category with something to free, how much, what it is in one line, and the button
/// that opens its screen already filtered to what the card counted.
public struct OverviewCard: Identifiable, Hashable, Sendable {
    public let category: OverviewCategory
    public let bytes: Int64
    /// The part of `bytes` that is only an upper bound (Docker's), which the Overview's total leaves out.
    public let upToBytes: Int64
    /// One line: what the size is made of.
    public let detail: String

    public init(category: OverviewCategory, bytes: Int64, upToBytes: Int64 = 0, detail: String) {
        self.category = category
        self.bytes = bytes
        self.upToBytes = upToBytes
        self.detail = detail
    }

    public var id: OverviewCategory { category }
    public var title: String { category.title }
    /// "6.9 GB"; "Up to 12.7 GB" with Docker in it.
    public var sizeText: String { (upToBytes > 0 ? "Up to " : "") + DisplayText.bytes(bytes) }
    public var buttonTitle: String { "Review and clean" }
}
