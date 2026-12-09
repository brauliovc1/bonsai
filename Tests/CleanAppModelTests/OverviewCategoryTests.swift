import CleanAppModel
import Testing

@Suite("Overview categories")
struct OverviewCategoryTests {
    @Test func everyCategoryHasItsOwnHint() {
        let hints = OverviewCategory.allCases.map(\.hint)
        #expect(hints.allSatisfy { !$0.isEmpty && $0.hasSuffix(".") }, "each tooltip says what its pad is")
        #expect(Set(hints).count == hints.count, "and no two say the same")
    }
}
