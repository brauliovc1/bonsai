import CleanAppModel
import SwiftUI

/// The Overview (PLAN §8.3), led by what Bonsai can free. The tree is the hero: one pad of foliage per category, sized
/// by what it can free, with the total in large type beside it and the one button that starts the cleanup. Under it the
/// disk as a bar, a row per category with something to free (largest first), one line for the empty categories, and the
/// auto clean row. A narrow window stacks the tree above the number.
struct OverviewView: View {
    let model: OverviewModel
    let settings: SettingsModel
    let cleanAll: CleanAllModel
    let codeFolders: CodeFoldersModel

    var body: some View {
        VStack(spacing: 0) {
            TestModeBanner(app: model.app)
            LaunchNoticeBanner(app: model.app)
            ScrollView {
                content
                    .padding(.horizontal, 36)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                    .frame(maxWidth: 1000, alignment: .leading)
                    .frame(maxWidth: .infinity)
            }
        }
        .gardenBackground()
        .navigationTitle("Overview")
        .toolbar {
            ToolbarItem {
                Button { Task { await model.refresh() } } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .labelStyle(.titleAndIcon)
                .help("Measure everything again (⌘R)")
                .keyboardShortcut("r")
                .disabled(model.isRefreshing)
            }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 26) {
            if let problem = model.app.problem {
                ProblemBanner(text: problem)
            }
            if needsFolders {
                WelcomeCard(codeFolders: codeFolders)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 34) {
                        tree(height: 330)
                        heroText
                            .frame(minWidth: 380, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: 18) {
                        tree(height: 250)
                            .frame(maxWidth: .infinity)
                        heroText
                    }
                }
            }
            if foundNoRepos {
                NoReposCard(model: codeFolders)
            }
            if let space = model.space {
                VStack(alignment: .leading, spacing: 10) {
                    // With nothing to free the bar would only be free space: the disk line says it in words.
                    if space.canFreeBytes > 0 {
                        SpaceBreakdownBar(space: space, segments: segments, level: model.level)
                    }
                    legend(space)
                }
            }
            categories
            lines
            if !needsFolders {
                AutoCleanRow(line: model.autoClean, settings: settings)
            }
        }
    }

    /// A first run: a scan has happened and found no folder to look in (none saved and no ~/Documents/GitHub).
    private var needsFolders: Bool {
        model.app.problem == nil && model.app.lastScanAt != nil && !model.app.isScanning && model.app.roots.isEmpty
    }

    /// The scan looked in its folders and found no git repo there: the folders on this Mac that hold some are offered
    /// under the tree, which still shows what the other categories can free.
    private var foundNoRepos: Bool {
        codeFolders.needsCodeFolders && !model.app.roots.isEmpty
    }

    // MARK: - Hero

    private func tree(height: CGFloat) -> some View {
        BonsaiTree(pads: BonsaiTree.pads(model.summary), height: height) { category in
            model.open(category)
        }
    }

    @ViewBuilder
    private var heroText: some View {
        let cards = model.cards
        let tidy = cards.isEmpty && model.measuringText == nil
        VStack(alignment: .leading, spacing: 8) {
            Text(tidy ? "All pruned" : "Ready to prune")
                .font(BonsaiFont.display(18, weight: .medium))
                .foregroundStyle(Palette.secondaryText)
            if tidy {
                Text("Nothing to free")
                    .font(BonsaiFont.display(44))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } else {
                Text(model.summary.totalText)
                    .font(BonsaiFont.hero)
                    .monospacedDigit()
                    .foregroundStyle(Palette.jadeText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText(value: Double(model.summary.totalBytes)))
                    .animation(.snappy, value: model.summary.totalBytes)
            }
            heroLine
            if !cards.isEmpty {
                HStack(spacing: 12) {
                    Button { Task { await cleanAll.begin() } } label: {
                        Label("Review and clean", systemImage: "scissors")
                            .font(.headline)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                    }
                    .prominentButton()
                    .controlSize(.extraLarge)
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.app.isCleaningUp)
                    .help(model.app.isCleaningUp ? model.app.busySentence
                        : "Everything Bonsai can free in one list. Worktrees you used this week start unticked, and you "
                            + "confirm before anything is deleted.")
                    Text(cards.count == 1 ? "One list, you confirm first" : "All \(cards.count) in one list, you confirm first")
                        .font(.callout)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                }
                .padding(.top, 12)
            }
        }
    }

    /// One calm sentence under the number: the result and why it is safe, or what is still being measured.
    @ViewBuilder
    private var heroLine: some View {
        if let measuring = model.measuringText {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(measuring)
            }
            .font(.title3)
            .foregroundStyle(Palette.secondaryText)
        } else if model.cards.isEmpty {
            Text("Bonsai found nothing it can free right now. It looks again after every scan.")
                .font(.title3)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if let outcome = outcomeLine {
                    Text(outcome)
                        .font(.title3)
                        .fixedSize(horizontal: false, vertical: true)
                        .help(SizeText.estimateHelp)
                }
                if let upTo = model.summary.upToText {
                    Text(upTo)
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .help("Docker only says the most it could free. It often frees less, so it isn't in the total.")
                }
                Label("Every item passed Bonsai's safety checks", systemImage: "checkmark.shield")
                    .font(.callout)
                    .foregroundStyle(Palette.secondaryText)
            }
        }
    }

    /// "Takes Macintosh HD from 64.6 GB to 85.3 GB free."
    private var outcomeLine: String? {
        guard let space = model.space, space.canFreeBytes > 0 else { return nil }
        let disk = model.disk.volumeName ?? "the disk"
        let after = space.freeBytes + space.canFreeBytes
        return "Takes \(disk) from \(DisplayText.bytes(space.freeBytes)) to \(DisplayText.bytes(after)) free."
    }

    // MARK: - Bar and legend

    private var segments: [SpaceBreakdownBar.Segment] {
        // Docker's upper bound isn't in the bar's total, so it isn't drawn either.
        model.cards.enumerated().compactMap { index, card in
            let bytes = card.bytes - card.upToBytes
            return bytes > 0 ? .init(id: card.category.rawValue, bytes: bytes, color: Palette.moss(index)) : nil
        }
    }

    /// The bar's two parts in its order, then the disk in words: how big and how full it is, which the bar leaves out.
    private func legend(_ space: SpaceBreakdown) -> some View {
        HStack(spacing: 18) {
            if space.canFreeBytes > 0 {
                LegendDot(color: SpaceBreakdownBar.freeColor(model.level), text: "\(DisplayText.bytes(space.freeBytes)) free now")
                LegendDot(color: Palette.moss(0), text: "\(DisplayText.bytes(space.canFreeBytes)) can go")
            }
            if model.level == .low || model.level == .veryLow {
                Badge(text: "Low on space", tone: model.level == .veryLow ? .red : .orange)
            }
            Spacer(minLength: 8)
            // The whole line when it fits; in a narrow window the disk's size and how full it is, without the rest.
            ViewThatFits(in: .horizontal) {
                Text(diskLine(space, short: false))
                Text(diskLine(space, short: true))
            }
            .lineLimit(1)
        }
        .font(.callout)
        .foregroundStyle(Palette.secondaryText)
        .monospacedDigit()
    }

    /// "Macintosh HD · 460 GB · 86% used · Scanned 3 minutes ago"; short: "460 GB · 86% used". With nothing to free it
    /// leads with the free space, the one number the hidden bar would have shown.
    private func diskLine(_ space: SpaceBreakdown, short: Bool) -> String {
        var parts: [String] = []
        if space.canFreeBytes == 0 { parts.append("\(DisplayText.bytes(space.freeBytes)) free") }
        if !short, let volume = model.disk.volumeName { parts.append(volume) }
        parts.append(FreeSpaceText.label(space.totalBytes))
        parts.append("\(space.usedPercent)% used")
        if short { return parts.joined(separator: " · ") }
        if model.app.isScanning {
            parts.append(DisplayText.progress(model.app.progress))
        } else if let scanned = model.app.lastScanAt {
            parts.append("Scanned \(scanned.formatted(.relative(presentation: .named)))")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - Categories

    @ViewBuilder
    private var categories: some View {
        let cards = model.cards
        if !cards.isEmpty {
            VStack(spacing: 0) {
                ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                    if index > 0 {
                        Divider().padding(.leading, 74)
                    }
                    CategoryRow(
                        systemImage: card.category.systemImage,
                        title: card.title,
                        detail: shortDetail(card),
                        safety: safety(card.category),
                        sizeText: card.sizeText
                    ) {
                        model.open(card.category)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .cardSurface()
        }
    }

    /// What the size is made of, in a few words (the reason it is safe is the tag beside it).
    private func shortDetail(_ card: OverviewCard) -> String {
        let summary = model.summary
        switch card.category {
        case .worktrees:
            return "\(DisplayText.worktrees(summary.count(.worktrees))) you can remove"
        case .projectFolders:
            return "Dependencies of \(DisplayText.projects(summary.count(.projectFolders))) idle \(model.projects.threshold)+ days"
        case .toolCaches:
            let count = summary.count(.toolCaches)
            return "\(count) package \(count == 1 ? "cache" : "caches")"
        case .dockerSimulators:
            return card.detail
        case .derivedData:
            return "\(DisplayText.folders(summary.count(.derivedData))) of deleted projects"
        }
    }

    /// Why the category is safe to clean, as a tag (the one review's groups say the same).
    private func safety(_ category: OverviewCategory) -> String {
        switch category {
        case .worktrees: ReclaimSummary.Part.worktrees.safetyTag
        case .projectFolders: ReclaimSummary.Part.projectFolders.safetyTag
        case .toolCaches: ReclaimSummary.Part.toolCaches.safetyTag
        case .dockerSimulators: ReclaimSummary.Part.docker.safetyTag
        case .derivedData: ReclaimSummary.Part.derivedData.safetyTag
        }
    }

    // MARK: - Lines under the categories

    @ViewBuilder
    private var lines: some View {
        // With no category at all the hero says it; the line would only list every category.
        let nothing = model.cards.isEmpty ? nil : model.nothingText
        // The problem banner already says it; don't say it twice.
        let notCounted = model.notCountedText.flatMap { text in
            model.app.problem.map { text.contains($0) } == true ? nil : text
        }
        if nothing != nil || notCounted != nil {
            VStack(alignment: .leading, spacing: 6) {
                if let nothing {
                    NothingLine(text: nothing)
                }
                if let notCounted {
                    Label(notCounted, systemImage: "info.circle")
                        .font(.callout)
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 4)
        }
    }
}

/// A coloured dot and its words.
private struct LegendDot: View {
    let color: Color
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).lineLimit(1)
        }
    }
}
