import CleanAppModel
import Testing

@Suite("Sidebar app icons")
struct SidebarSectionAppTests {
    @Test func onlyTheToolUsageScreensBorrowAnAppIcon() {
        let withApps = SidebarSection.allCases.filter { !$0.appBundleIdentifiers.isEmpty }
        #expect(Set(withApps) == [.claudeUsage, .codexUsage, .cursorUsage])
        #expect(SidebarSection.claudeUsage.appBundleIdentifiers == ["com.anthropic.claudefordesktop"])
        #expect(SidebarSection.codexUsage.appBundleIdentifiers == ["com.openai.codex"])
        #expect(SidebarSection.cursorUsage.appBundleIdentifiers == ["com.todesktop.230313mzl4w4u92"])
    }
}
