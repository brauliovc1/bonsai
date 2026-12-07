import AppKit
import SwiftUI

/// What stops a screen from showing anything (unreadable settings, no git), said the way a person would: a short
/// title, the detail in a sentence with the home folder as "~", and the one action that helps. The raw text was a
/// lowercase line with the full path ("cannot read /var/folders/…/settings.json: idleThresholdDays must be…").
struct ProblemBanner: View {
    let text: String

    var body: some View {
        let problem = ProblemText(text)
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Palette.red)
                .imageScale(.large)
            // A width from the HStack, then up to three lines: a fixedSize text here is measured at no width and
            // makes the screen thousands of points tall (see MessageBar).
            VStack(alignment: .leading, spacing: 3) {
                Text(problem.title).font(.headline)
                Text(problem.detail)
                    .foregroundStyle(Palette.secondaryText)
                    .textSelection(.enabled)
                    .lineLimit(3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let file = problem.file {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
            }
        }
        .font(.callout)
        .padding(14)
        .background(Palette.tint(.red), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.color(.red).opacity(0.25)))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

/// A problem's text split into a title, a detail and the file it is about.
struct ProblemText {
    let title: String
    let detail: String
    let file: URL?

    init(_ text: String) {
        // "cannot read <path>: <message>" (SettingsStore.LoadError)
        if text.hasPrefix("cannot read "), let colon = text.range(of: ": ", range: text.index(text.startIndex, offsetBy: 12)..<text.endIndex) {
            let path = String(text[text.index(text.startIndex, offsetBy: 12)..<colon.lowerBound])
            let message = String(text[colon.upperBound...])
            let isSettings = path.hasSuffix("settings.json")
            title = isSettings ? "Bonsai can't read its settings" : "Bonsai can't read a file it needs"
            detail = "\(Self.sentence(message)) In \(TildePathText.short(URL(fileURLWithPath: path)))."
            file = URL(fileURLWithPath: path)
        } else if text.hasPrefix("git not found") {
            title = "Git isn't installed"
            detail = "Bonsai needs git to look at worktrees: install the Xcode Command Line Tools or Homebrew git."
            file = nil
        } else {
            title = "Something stopped the scan"
            detail = Self.sentence(text)
            file = nil
        }
    }

    /// The first letter in capitals and a full stop at the end; a leading settings key ("idleThresholdDays must
    /// be…") keeps its spelling and gets quotes instead.
    private static func sentence(_ text: String) -> String {
        guard let first = text.first else { return text }
        let firstWord = text.prefix { $0 != " " }
        let isKey = firstWord.dropFirst().contains { $0.isUppercase }
        let opened = isKey ? "“\(firstWord)”" + text.dropFirst(firstWord.count) : first.uppercased() + text.dropFirst()
        return opened.hasSuffix(".") ? opened : opened + "."
    }
}
