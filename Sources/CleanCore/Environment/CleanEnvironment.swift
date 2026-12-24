import Foundation

/// Everything CleanCore needs to know about the machine it runs on.
///
/// This is the only place that reads `ProcessInfo` and the real home directory (apart from
/// `ProcessRunner`, which passes the inherited environment on to child processes). Every other type
/// takes an environment, so tests can point all of it at a temp folder.
public struct CleanEnvironment: Sendable {
    public var homeDirectory: URL
    /// `$CLAUDE_CONFIG_DIR`, else `~/.claude`. Read-only for Bonsai.
    public var claudeConfigDirectory: URL
    /// `~/Library/Application Support/Claude`. Read-only for Bonsai.
    public var claudeDesktopDirectory: URL
    /// `~/.cursor/worktrees`.
    public var cursorWorktreesDirectory: URL
    /// `$CODEX_HOME`, else `~/.codex`: Codex's own data (sessions, worktrees, temporary files). Read-only for Bonsai,
    /// but for the old folders in `tmp` that a person moves to the Trash (`CodexTempCleaner`).
    public var codexHomeDirectory: URL
    /// `~/Library/Application Support/Codex`: the Codex app's data. Read-only for Bonsai.
    public var codexAppDirectory: URL
    /// `~/Library/Application Support/Cursor`: the Cursor app's data (its chat database, snapshots). Read-only for
    /// Bonsai, apart from the Tool caches entries that name paths inside it.
    public var cursorAppDirectory: URL
    /// `~/.cursor`: Cursor's extensions, its agent's chats and projects, and its worktrees.
    public var cursorHomeDirectory: URL
    /// `$BONSAI_SETTINGS_DIR`, else `~/Library/Application Support/Bonsai` (`launch` may pick the old
    /// `clean-claude` folder for one run; see `SettingsFolderMove`).
    public var settingsDirectory: URL
    /// `$BONSAI_SCAN_ROOTS` split on `:`; nil when unset or empty. Both read through `EnvironmentName`.
    public var scanRootsOverride: [URL]?
    public var now: @Sendable () -> Date
    public var tools: ToolPaths
    /// What git and lsof get, when they are run with these `tools`.
    public var timeouts = ToolTimeouts()

    public init(
        homeDirectory: URL,
        claudeConfigDirectory: URL,
        claudeDesktopDirectory: URL,
        cursorWorktreesDirectory: URL,
        settingsDirectory: URL,
        scanRootsOverride: [URL]? = nil,
        now: @escaping @Sendable () -> Date = { Date() },
        tools: ToolPaths,
        codexHomeDirectory: URL? = nil,
        codexAppDirectory: URL? = nil,
        cursorAppDirectory: URL? = nil,
        cursorHomeDirectory: URL? = nil
    ) {
        let library = homeDirectory.appending(path: "Library/Application Support", directoryHint: .isDirectory)
        self.homeDirectory = homeDirectory
        self.claudeConfigDirectory = claudeConfigDirectory
        self.claudeDesktopDirectory = claudeDesktopDirectory
        self.cursorWorktreesDirectory = cursorWorktreesDirectory
        self.codexHomeDirectory = codexHomeDirectory ?? homeDirectory.appending(path: ".codex", directoryHint: .isDirectory)
        self.codexAppDirectory = codexAppDirectory ?? library.appending(path: "Codex", directoryHint: .isDirectory)
        self.cursorAppDirectory = cursorAppDirectory ?? library.appending(path: "Cursor", directoryHint: .isDirectory)
        self.cursorHomeDirectory = cursorHomeDirectory ?? homeDirectory.appending(path: ".cursor", directoryHint: .isDirectory)
        self.settingsDirectory = settingsDirectory
        self.scanRootsOverride = scanRootsOverride
        self.now = now
        self.tools = tools
    }

    /// The environment of the running process: real home, real environment variables, resolved tools.
    public static func live() -> CleanEnvironment {
        make(
            homeDirectory: FileManager.default.homeDirectoryForCurrentUser,
            variables: ProcessInfo.processInfo.environment,
            tools: .resolve()
        )
    }

    /// Builds an environment from a home folder and a set of environment variables.
    public static func make(
        homeDirectory: URL,
        variables: [String: String],
        tools: ToolPaths,
        now: @escaping @Sendable () -> Date = { Date() }
    ) -> CleanEnvironment {
        let home = homeDirectory.standardized
        let library = home.appending(path: "Library/Application Support", directoryHint: .isDirectory)

        func directory(_ value: String?) -> URL? {
            guard let value, !value.isEmpty else { return nil }
            return expand(value, home: home)
        }

        let scanRoots = EnvironmentName.scanRoots.value(in: variables)?
            .split(separator: ":", omittingEmptySubsequences: true)
            .map { expand(String($0), home: home) }

        return CleanEnvironment(
            homeDirectory: home,
            claudeConfigDirectory: directory(variables["CLAUDE_CONFIG_DIR"])
                ?? home.appending(path: ".claude", directoryHint: .isDirectory),
            claudeDesktopDirectory: library.appending(path: "Claude", directoryHint: .isDirectory),
            cursorWorktreesDirectory: home.appending(path: ".cursor/worktrees", directoryHint: .isDirectory),
            settingsDirectory: directory(EnvironmentName.settingsDirectory.value(in: variables))
                ?? library.appending(path: SettingsFolderMove.newName, directoryHint: .isDirectory),
            scanRootsOverride: (scanRoots?.isEmpty ?? true) ? nil : scanRoots,
            now: now,
            tools: tools,
            codexHomeDirectory: directory(variables["CODEX_HOME"])
        )
    }

    /// The live environment at launch (the app and the CLI, once per process). When no settings folder variable
    /// is in the environment (new or old name, even empty), the old `clean-claude` folder is first moved to
    /// `Bonsai` (PLAN §10.2), and the folder the move says is used. `notice` is what to tell the person, once.
    /// `lockTimeout`: the wait for both of the old folder's locks together (the app passes a short one).
    public static func launch(
        lockTimeout: Duration = SettingsFolderMove.lockTimeout
    ) -> (environment: CleanEnvironment, notice: String?) {
        launch(
            homeDirectory: FileManager.default.homeDirectoryForCurrentUser,
            variables: ProcessInfo.processInfo.environment,
            tools: .resolve(),
            lockTimeout: lockTimeout
        )
    }

    /// `launch()` for a given home folder and environment variables (tests use a temp home).
    public static func launch(
        homeDirectory: URL,
        variables: [String: String],
        tools: ToolPaths,
        lockTimeout: Duration = SettingsFolderMove.lockTimeout
    ) -> (environment: CleanEnvironment, notice: String?) {
        var environment = make(homeDirectory: homeDirectory, variables: variables, tools: tools)
        // Present at all, even empty, means a folder was chosen by hand: nothing is moved.
        guard !EnvironmentName.settingsDirectory.isPresent(in: variables) else { return (environment, nil) }
        let library = environment.settingsDirectory.deletingLastPathComponent()
        let move = SettingsFolderMove.run(in: library, lockTimeout: lockTimeout)
        environment.settingsDirectory = move.folder
        return (environment, move.notice)
    }

    /// Expands a leading `~` against `home` and makes the path absolute and lexically standardized.
    public static func expand(_ path: String, home: URL) -> URL {
        if path == "~" { return home }
        if path.hasPrefix("~/") {
            return home.appending(path: String(path.dropFirst(2))).standardized
        }
        return URL(fileURLWithPath: path).standardized
    }
}
