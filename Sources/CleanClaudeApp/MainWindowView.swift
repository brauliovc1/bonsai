import CleanAppModel
import SwiftUI

/// The main window: the sidebar in two groups ("Clean up" with what each screen can free as a badge, "History
/// and info") and the selected screen. It opens on the Overview and measures what the total needs once. The one review
/// (`CleanAllSheet`) is the window's own sheet, so it opens over any screen: from the Overview, the menu window or a
/// notification.
struct MainWindowView: View {
    let models: ScreenModels
    @Bindable private var navigation: NavigationModel
    @Bindable private var cleanAll: CleanAllModel
    /// The usage screens of coding tools that aren't on this Mac, left out of the sidebar; looked at again on opening.
    @State private var hiddenSections: Set<SidebarSection>

    init(models: ScreenModels) {
        self.models = models
        navigation = models.navigation
        cleanAll = models.cleanAll
        _hiddenSections = State(initialValue: models.sectionsWithoutData())
    }

    var body: some View {
        NavigationSplitView {
            AppSidebar(summary: models.overview.summary, selection: $navigation.section, hidden: hiddenSections)
                .navigationSplitViewColumnWidth(min: 214, ideal: 240)
        } detail: {
            detail
        }
        .frame(minWidth: 860, minHeight: 480)
        .modifier(DockIconWhileOpen())
        .task { await models.overview.loadIfNeeded() }
        .sheet(isPresented: $cleanAll.isShowingSheet, onDismiss: { cleanAll.dismiss() }) {
            CleanAllSheet(model: cleanAll)
        }
        // A review asked for from the menu window or a notification starts here, with the window on screen. Not a
        // `.task(id:)`: starting it changes the id, which would cancel the fresh look it starts.
        .onAppear {
            hiddenSections = models.sectionsWithoutData()
            Task { await cleanAll.startRequestedReview() }
        }
        .onChange(of: cleanAll.isReviewRequested) { _, requested in
            if requested { Task { await cleanAll.startRequestedReview() } }
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch navigation.section ?? .overview {
        case .overview:
            OverviewView(
                model: models.overview, settings: models.settings, cleanAll: models.cleanAll,
                codeFolders: models.codeFolders
            )
        case .worktrees: WorktreesView(model: models.worktrees, navigation: models.navigation)
        case .projects: ProjectsView(model: models.projects, navigation: models.navigation)
        case .caches: CachesView(model: models.caches)
        case .dockerSimulators: DockerSimulatorsView(model: models.dockerSimulators, volumes: models.dockerVolumes)
        case .derivedData: DerivedDataView(model: models.derivedData)
        case .recentlyRemoved: RecentlyRemovedView(model: models.removals)
        case .claudeUsage: ClaudeUsageView(model: models.claudeUsage)
        case .codexUsage: CodingToolUsageView(model: models.codexUsage, tempFolders: models.codexTemp)
        case .cursorUsage: CodingToolUsageView(model: models.cursorUsage)
        }
    }
}

/// The sidebar: "Clean up" with what each screen can free as a trailing badge, then "History and info". `hidden`: screens
/// with nothing to show on this Mac (a coding tool that isn't installed).
struct AppSidebar: View {
    let summary: ReclaimSummary
    @Binding var selection: SidebarSection?
    var hidden: Set<SidebarSection> = []

    var body: some View {
        List(selection: $selection) {
            ForEach(SidebarSection.Group.allCases) { group in
                Section(group.title) {
                    ForEach(group.sections.filter { !hidden.contains($0) }) { section in
                        SidebarRow(section: section, badge: section.badge(in: summary))
                            .tag(section)
                    }
                }
            }
        }
        .listStyle(.sidebar)
    }
}

/// One sidebar item: its icon in a fixed-width column so every title lines up, and what the screen can free as
/// a trailing badge. The Claude, Codex and Cursor usage screens show the tool's own app icon when it is installed
/// (`InstalledAppIcon`), and their symbol otherwise.
private struct SidebarRow: View {
    let section: SidebarSection
    let badge: String?

    var body: some View {
        Label {
            // "Docker & Simulators" beside "≤ 14.6 GB" is a few points too wide: it tightens before it is cut off.
            Text(section.title).lineLimit(1).allowsTightening(true).minimumScaleFactor(0.88)
        } icon: {
            if let appIcon = InstalledAppIcon.icon(for: section) {
                Image(nsImage: appIcon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 19, height: 19)
                    .frame(width: 20, height: 18)
            } else {
                Image(systemName: section.systemImage)
                    .font(.system(size: 13))
                    .frame(width: 20, height: 18)
            }
        }
        .badge(badge.map { Text($0).monospacedDigit() })
    }
}
