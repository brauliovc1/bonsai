import CleanAppModel
import SwiftUI

/// The Overview (PLAN §8.3), led by what Bonsai can free: that one number as the hero with the one button that
/// starts the cleanup, the disk as a bar split by category, then a row per category with something to free (largest
/// first; each row's swatch is its segment in the bar), one line for the empty categories, and the auto clean row.
struct OverviewView: View {
    let model: OverviewModel
    let settings: SettingsModel

    var body: some View {
        VStack(spacing: 0) {
            TestModeBanner(app: model.app)
            LaunchNoticeBanner(app: model.app)
            ScrollView {
                content
                    .padding(.horizontal, 32)
                    .padding(.top, 28)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 920, alignment: .leading)
                    .frame(maxWidth: .infinity)
            }
        }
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
                WelcomeCard(settings: settings)
            } else {
                hero
            }
            if let space = model.space {
                VStack(alignment: .leading, spacing: 10) {
                    SpaceBreakdownBar(space: space, segments: segments, level: model.level)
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

    // MARK: - Hero

    @ViewBuilder
    private var hero: some View {
        let cards = model.cards
        HStack(alignment: .bottom, spacing: 24) {
            VStack(alignment: .leading, spacing: 4) {
                Text(cards.isEmpty ? "Disk space" : "Ready to free")
                    .font(.headline)
                    .foregroundStyle(Palette.secondaryText)
                if cards.isEmpty, model.measuringText == nil {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(Palette.green)
                        Text("All tidy")
                    }
                    .font(.system(size: 40, weight: .semibold, design: .rounded))
                } else {
                    Text(DisplayText.bytes(model.summary.totalBytes))
                        .font(.system(size: 52, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Palette.green)
                        .contentTransition(.numericText())
                }
                heroLine
            }
            Spacer(minLength: 16)
            if let first = cards.first {
                Button { model.open(first.category) } label: {
                    Label("Review and clean", systemImage: "leaf")
                        .padding(.horizontal, 6)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Palette.green)
                .keyboardShortcut(.defaultAction)
                .help("Start with \(first.title), the largest. You confirm before anything is deleted.")
                .padding(.bottom, 6)
            }
        }
    }

    /// One calm sentence under the number: why it is safe, or what is still being measured.
    @ViewBuilder
    private var heroLine: some View {
        if let measuring = model.measuringText {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text(measuring)
            }
            .font(.callout)
            .foregroundStyle(Palette.secondaryText)
        } else if model.cards.isEmpty {
            Text("Bonsai found nothing it can free right now. It looks again after every scan.")
                .font(.callout)
                .foregroundStyle(Palette.secondaryText)
        } else {
            Text(outcomeLine)
                .font(.callout)
                .foregroundStyle(Palette.secondaryText)
                .help(SizeText.estimateHelp)
        }
    }

    /// "Takes Macintosh HD from 64.6 GB to 85.3 GB free. Every item passed Bonsai's safety checks.": the result,
    /// then why it is safe.
    private var outcomeLine: String {
        let safe = "Every item passed Bonsai's safety checks."
        guard let space = model.space, space.canFreeBytes > 0 else { return safe }
        let disk = model.disk.volumeName ?? "the disk"
        let after = space.freeBytes + space.canFreeBytes
        return "Takes \(disk) from \(DisplayText.bytes(space.freeBytes)) to \(DisplayText.bytes(after)) free. \(safe)"
    }

    // MARK: - Bar and legend

    private var segments: [SpaceBreakdownBar.Segment] {
        model.cards.enumerated().map { index, card in
            .init(id: card.category.rawValue, bytes: card.bytes, color: Palette.moss(index))
        }
    }

    private func legend(_ space: SpaceBreakdown) -> some View {
        HStack(spacing: 16) {
            LegendDot(color: Palette.level(model.level), text: "\(DisplayText.bytes(space.usedBytes)) used")
            if space.canFreeBytes > 0 {
                LegendDot(color: Palette.moss(0), text: "\(DisplayText.bytes(space.canFreeBytes)) can go")
            }
            LegendDot(color: Palette.track, text: "\(DisplayText.bytes(space.freeBytes)) free")
            if model.level == .low || model.level == .veryLow {
                Badge(text: "Low on space", tone: model.level == .veryLow ? .red : .orange)
            }
            Spacer(minLength: 8)
            Text(diskLine)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .font(.callout)
        .foregroundStyle(Palette.secondaryText)
        .monospacedDigit()
    }

    /// "Macintosh HD · 460 GB · Scanned 3 minutes ago".
    private var diskLine: String {
        var parts: [String] = []
        if let volume = model.disk.volumeName { parts.append(volume) }
        if let total = model.disk.totalBytes { parts.append(FreeSpaceText.label(total)) }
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
            let total = Double(max(model.summary.totalBytes, 1))
            VStack(spacing: 0) {
                ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                    if index > 0 {
                        Divider().padding(.leading, 60)
                    }
                    CategoryRow(
                        systemImage: card.category.systemImage,
                        title: card.title,
                        detail: shortDetail(card),
                        safety: safety(card.category),
                        sizeText: card.sizeText,
                        share: Double(card.bytes) / total,
                        swatch: Palette.moss(index)
                    ) {
                        model.open(card.category)
                    }
                }
            }
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.stroke))
            .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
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

    /// Why the category is safe to clean, as a tag.
    private func safety(_ category: OverviewCategory) -> String {
        switch category {
        case .worktrees: "Branches kept"
        case .projectFolders: "Reinstall anytime"
        case .toolCaches: "Re-download on demand"
        case .dockerSimulators: "Volumes untouched"
        case .derivedData: "Rebuilt if needed"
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
