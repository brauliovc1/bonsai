import CleanAppModel
import SwiftUI

/// The one review: everything the Overview's total counts, looked at again, in a group per part (largest first) with
/// each group's size and why it is safe. Every item is ticked except worktrees you may still be using. A group can be
/// ticked or unticked, or opened to change single items.
/// One confirm runs them all; the groups tick off as they finish, and Stop leaves the rest alone after the item in
/// progress. The result is the pruning moment: the freed total counting up, the disk before and after, and each group's
/// own result with what was left alone and why.
///
/// Return never deletes anything (as in every sheet of the app): ⌘Return prunes, Esc cancels, and Esc stops a run.
struct CleanAllSheet: View {
    let model: CleanAllModel
    @State private var expanded: Set<ReclaimSummary.Part> = []

    var body: some View {
        Group {
            if let report = model.report {
                resultPage(report)
            } else if let review = model.review {
                reviewPage(review)
            } else {
                SheetProgress(text: "Looking at everything again…") { model.dismiss() }
            }
        }
        .padding(22)
        .frame(width: 660)
        .frame(minHeight: 320, idealHeight: 600, maxHeight: 780)
        .interactiveDismissDisabled(model.isRunning)
    }

    // MARK: - Review

    private func reviewPage(_ review: CleanAllReview) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SheetTitle(
                systemImage: "scissors",
                tone: review.cleanableBytes > 0 || review.includedCount > 0 ? .green : .orange,
                title: title(review),
                subtitle: subtitle(review)
            )
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(review.groups) { group in
                        GroupCard(
                            group: group, review: review, model: model,
                            isExpanded: Binding(
                                get: { expanded.contains(group.part) },
                                set: { open in if open { expanded.insert(group.part) } else { expanded.remove(group.part) } }
                            )
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            footer(review)
            buttons(review)
        }
    }

    private func subtitle(_ review: CleanAllReview) -> String {
        if model.isRunning { return "Each item is checked again right before it goes. Stop leaves the rest alone." }
        if review.groups.isEmpty { return "Everything Bonsai counted changed since it looked. Nothing can go right now." }
        let start = "Everything here passed Bonsai's safety checks. Untick anything you want to keep."
        let count = review.startedUntickedCount
        guard count > 0 else { return start }
        return start + (count == 1 ? " 1 worktree isn't ticked because you may still be using it."
            : " \(count) worktrees aren't ticked because you may still be using them.")
    }

    private func title(_ review: CleanAllReview) -> String {
        if model.isRunning { return "Pruning…" }
        if review.groups.isEmpty { return "Nothing to prune" }
        return review.includedCount > 0 ? "\(review.confirmTitle)?" : "Nothing ticked"
    }

    @ViewBuilder
    private func footer(_ review: CleanAllReview) -> some View {
        if review.includedCount > 0 {
            VStack(alignment: .leading, spacing: 4) {
                if let line = outcomeLine(review) {
                    Text(line).font(.title3).fixedSize(horizontal: false, vertical: true)
                }
                Text("Sizes are estimates\(review.hasUnknownSizes ? " (some unknown)" : ""); freed space is measured "
                    + "afterwards. Worktrees can be restored from Recently removed, and the rest comes back when your tools "
                    + "need it.")
                    .font(.callout)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// "Takes Macintosh HD from 62.4 GB to about 85.6 GB free. Docker may free up to 12.7 GB more."
    private func outcomeLine(_ review: CleanAllReview) -> String? {
        guard let free = model.app.disk.freeBytes else { return nil }
        let disk = model.app.disk.volumeName ?? "the disk"
        let docker = review.includedUpToBytes > 0 ? "Docker may free up to \(DisplayText.bytes(review.includedUpToBytes))" : nil
        guard review.includedBytes > 0 else { return docker.map { $0 + "." } }
        return "Takes \(disk) from \(DisplayText.bytes(free)) to about \(DisplayText.bytes(free + review.includedBytes)) free."
            + (docker.map { " \($0) more." } ?? "")
    }

    private func buttons(_ review: CleanAllReview) -> some View {
        HStack(spacing: 10) {
            if model.isRunning {
                ProgressView().controlSize(.small)
                Text(runningText).foregroundStyle(Palette.secondaryText).lineLimit(1)
                Spacer()
                Button(model.stopRequested ? "Stopping…" : "Stop") { model.stop() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(model.stopRequested)
                    .help("Stop after the item in progress; the rest is left alone")
            } else {
                if model.app.isCleaningUp {
                    Text(model.app.busySentence).font(.callout).foregroundStyle(Palette.orange).lineLimit(2)
                }
                Spacer()
                Button("Cancel", role: .cancel) { model.dismiss() }
                    .keyboardShortcut(.cancelAction)
                if review.includedCount > 0 {
                    // Not the default button: Return never deletes anything. ⌘Return does, on purpose.
                    Button(role: .destructive) {
                        Task { await model.confirm() }
                    } label: {
                        Label(review.confirmTitle, systemImage: "scissors")
                    }
                    .prominentButton(tint: Palette.emberFill)
                    .keyboardShortcut(.return, modifiers: .command)
                    .help("Prune everything ticked (⌘Return). Each item is checked again right before it goes.")
                    .disabled(model.app.isCleaningUp)
                }
            }
        }
        .controlSize(.large)
    }

    private var runningText: String {
        guard let progress = model.progress else { return "Starting…" }
        let verb = progress.part == .worktrees ? "Removing" : "Cleaning"
        guard progress.total > 1 else { return "\(verb) \(progress.part.title)…" }
        return "\(verb) \(progress.part.title): \(min(progress.done + 1, progress.total)) of \(progress.total)…"
    }

    // MARK: - Result

    private func resultPage(_ report: CleanAllReport) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ResultHeader(summary: report.summary, freedBytes: report.freedBytes, succeeded: report.cleanedCount > 0)
            if let line = report.diskLine {
                Label(line, systemImage: "internaldrive")
                    .font(.title3)
                    .foregroundStyle(Palette.secondaryText)
            }
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(report.groups) { group in
                        ResultGroupRow(group: group)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            Text("Freed space is measured from the disk, so it can be lower than the estimate. Removed worktrees are in "
                + "Recently removed.")
                .font(.caption)
                .foregroundStyle(Palette.secondaryText)
            HStack {
                if model.isUpdatingScreens {
                    ProgressView().controlSize(.small)
                    Text("Updating the lists…").foregroundStyle(Palette.secondaryText)
                }
                Spacer()
                Button("Done") { model.dismiss() }
                    .prominentButton()
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
    }
}

// MARK: - A group

/// One group: its checkbox (mixed when some items are unticked), icon, title and safety tag, what it holds, its size,
/// and a disclosure for its items. While the run goes on its status replaces the size.
private struct GroupCard: View {
    let group: CleanAllReview.Group
    let review: CleanAllReview
    let model: CleanAllModel
    @Binding var isExpanded: Bool

    /// One item and nothing left alone: it shows in the header; no disclosure.
    private var isSingle: Bool { group.items.count == 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if isExpanded && !isSingle {
                Divider()
                items
            }
        }
        .padding(12)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
        .opacity(model.isRunning && review.ticks(group.part) == .none ? 0.55 : 1)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            if group.cleanable.isEmpty {
                Image(systemName: "nosign")
                    .foregroundStyle(Palette.secondaryText)
                    .frame(width: 16)
                    .accessibilityHidden(true)
            } else {
                Toggle(sources: itemBindings, isOn: \.self) { EmptyView() }
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .disabled(model.isRunning)
                    .accessibilityLabel("\(group.title), \(group.safetyTag)")
                    .accessibilityValue(ticksText)
            }
            IconTile(systemImage: Self.symbol(group.part), size: 34)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(group.title).font(.headline)
                    Badge(text: group.safetyTag, tone: .green)
                }
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if isSingle, let item = group.items.first {
                    ForEach(item.notes, id: \.self) { note in
                        Text(note).font(.caption).foregroundStyle(Palette.secondaryText)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            status
            if !isSingle {
                Button {
                    withAnimation(.snappy) { isExpanded.toggle() }
                } label: {
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityLabel(isExpanded ? "Hide the items of \(group.title)" : "Show the items of \(group.title)")
                .help(isExpanded ? "Hide the items" : "Show the items, to tick or untick single ones")
            }
        }
    }

    /// "5 worktrees", "3 of 5 worktrees", "1 left alone"; for one item, what it is.
    private var subtitle: String {
        if isSingle, let item = group.items.first {
            return item.leftAlone ?? item.detail ?? item.title
        }
        let all = group.cleanable.count
        let ticked = review.included(in: group.part).count
        var text = ticked == all ? Self.count(group.part, all) : "\(ticked) of \(Self.count(group.part, all))"
        // Notes say what goes with an item (a Claude session's folder, files not in git): worth opening the group for.
        let noted = group.cleanable.filter { !$0.notes.isEmpty }.count
        if noted > 0, group.part == .worktrees { text += ", \(noted) with a note to read" }
        if !group.leftAlone.isEmpty { text += ", \(group.leftAlone.count) left alone" }
        return text
    }

    private var ticksText: String {
        let all = group.cleanable.count
        let ticked = review.included(in: group.part).count
        return "\(ticked) of \(all) ticked, \(review.includedText(in: group.part))"
    }

    @ViewBuilder
    private var status: some View {
        if let done = model.finishedGroups[group.part] {
            let ok = done.problems.isEmpty && !done.notStarted
            let freed = done.freedBytes.flatMap { $0 > 0 ? "Freed \(DisplayText.bytes($0))" : nil }
            Label(done.notStarted ? "Not started" : freed ?? "Done",
                  systemImage: ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(ok ? Palette.jadeText : Palette.orange)
                .font(.callout.weight(.medium))
                .monospacedDigit()
        } else if model.isRunning, model.progress?.part == group.part {
            ProgressView().controlSize(.small)
        } else if model.isRunning, review.ticks(group.part) != .none {
            Text("Waiting").font(.callout).foregroundStyle(Palette.secondaryText)
        } else if !group.cleanable.isEmpty {
            Text(review.includedText(in: group.part))
                .font(BonsaiFont.listNumber)
                .monospacedDigit()
                .foregroundStyle(review.ticks(group.part) == .none ? Palette.secondaryText : Color.primary)
        }
    }

    private var items: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(group.cleanable) { item in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Toggle(isOn: binding(item)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).fontWeight(.medium)
                            if let detail = item.detail {
                                Text(detail)
                                    .font(.caption)
                                    .foregroundStyle(Palette.secondaryText)
                                    .lineLimit(2)
                                    .truncationMode(.middle)
                            }
                            ForEach(item.notes, id: \.self) { note in
                                Label(note, systemImage: "info.circle")
                                    .font(.caption)
                                    .foregroundStyle(Palette.secondaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .toggleStyle(.checkbox)
                    .disabled(model.isRunning)
                    Spacer(minLength: 8)
                    Text(DisplayText.bytes(item.bytes))
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(Palette.secondaryText)
                }
            }
            if !group.leftAlone.isEmpty {
                Text("Left alone")
                    .font(.subheadline.weight(.semibold))
                    .padding(.top, 4)
                ForEach(group.leftAlone) { item in
                    Label {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title).fontWeight(.medium)
                            Text(item.leftAlone ?? "")
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } icon: {
                        Image(systemName: "nosign")
                    }
                    .foregroundStyle(Palette.secondaryText)
                }
            }
        }
        .padding(.leading, 28)
    }

    private var itemBindings: [Binding<Bool>] { group.cleanable.map(binding) }

    private func binding(_ item: CleanAllReview.Item) -> Binding<Bool> {
        let part = group.part
        return Binding(
            get: { model.review?.isIncluded(item, in: part) ?? false },
            set: { model.setIncluded($0, item: item, in: part) }
        )
    }

    static func symbol(_ part: ReclaimSummary.Part) -> String {
        switch part {
        case .worktrees: OverviewCategory.worktrees.systemImage
        case .projectFolders: OverviewCategory.projectFolders.systemImage
        case .toolCaches: OverviewCategory.toolCaches.systemImage
        case .docker: "shippingbox"
        case .derivedData: OverviewCategory.derivedData.systemImage
        case .simulators: "iphone"
        }
    }

    /// "5 worktrees", "2 projects", "14 caches", "3 folders", "1 command".
    static func count(_ part: ReclaimSummary.Part, _ count: Int) -> String {
        switch part {
        case .worktrees: DisplayText.worktrees(count)
        case .projectFolders: DisplayText.projects(count)
        case .toolCaches: count == 1 ? "1 cache" : "\(count) caches"
        case .derivedData: DisplayText.folders(count)
        case .docker, .simulators: count == 1 ? "1 command" : "\(count) commands"
        }
    }
}

// MARK: - A group's result

private struct ResultGroupRow: View {
    let group: CleanAllReport.Group

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            IconTile(systemImage: GroupCard.symbol(group.part), tone: tone, size: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(group.title).font(.headline)
                Text(group.summary)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                let problems = group.problems
                ForEach(problems.prefix(6), id: \.self) { line in
                    Label(line, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(Palette.orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                if problems.count > 6 {
                    Text("and \(problems.count - 6) more").font(.callout).foregroundStyle(Palette.secondaryText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let freed = group.freedBytes, freed > 0 {
                Text(DisplayText.bytes(freed))
                    .font(BonsaiFont.listNumber)
                    .monospacedDigit()
                    .foregroundStyle(Palette.jadeText)
            }
        }
        .padding(12)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    private var tone: StatusTone {
        if group.notStarted { return .grey }
        return group.problems.isEmpty ? .green : .orange
    }
}
