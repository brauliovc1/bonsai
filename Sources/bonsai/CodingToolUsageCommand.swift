import ArgumentParser
import CleanCore
import Foundation

struct CodexUsageCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "codex-usage",
        abstract: "Show how much disk space Codex's temporary files, sessions, worktrees and app data take. Read-only."
    )

    @Flag(help: "Print the report as JSON.")
    var json = false

    func run() async throws {
        try await CodingToolUsageOutput.print(.codex, json: json)
    }
}

struct CursorUsageCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "cursor-usage",
        abstract: "Show how much disk space Cursor's chats, snapshots, extensions and agent data take. Read-only."
    )

    @Flag(help: "Print the report as JSON.")
    var json = false

    func run() async throws {
        try await CodingToolUsageOutput.print(.cursor, json: json)
    }
}

/// What `codex-usage` and `cursor-usage` do: measure the tool's folders, warn on stderr, print text or JSON.
enum CodingToolUsageOutput {
    static func print(_ tool: CodingTool, json: Bool) async throws {
        let environment = Launch.environment
        let report = await CodingToolUsageScanner(environment: environment).scan(tool)
        for warning in report.warnings {
            StandardError.write("warning: \(warning)")
        }
        if json {
            let data = try CleanJSON.encoder().encode(report)
            Swift.print(String(decoding: data, as: UTF8.self))
        } else {
            Swift.print(CodingToolUsageText(report: report, homeDirectory: environment.homeDirectory).render())
        }
    }
}
