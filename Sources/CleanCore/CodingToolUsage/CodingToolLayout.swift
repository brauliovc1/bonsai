import Foundation

/// Where a coding tool keeps its own data and what each part of it is: the folders Bonsai measures, the parts the usage
/// screen shows as tiles, and where the tool itself cleans each part. A description only: nothing here changes a file.
/// Whatever is in the folders that no part names belongs to the `other` part, so a new folder a tool starts writing is
/// still counted.
public struct CodingToolLayout: Sendable {
    /// One folder the tool keeps data in (`~/.codex`, `~/Library/Application Support/Cursor`).
    public struct Folder: Sendable, Hashable {
        public var id: String
        public var url: URL

        public init(id: String, url: URL) {
            self.id = id
            self.url = url
        }
    }

    /// A path a part names, inside one of the folders.
    public struct Claim: Sendable, Hashable {
        /// The folder's `id`.
        public var folder: String
        /// Relative to the folder; "" is the whole folder.
        public var path: String
        /// Files named `path` plus each suffix that go with it: a database's `-wal` and `-shm` journals.
        public var companions: [String]

        public init(_ folder: String, _ path: String, companions: [String] = []) {
            self.folder = folder
            self.path = path
            self.companions = companions
        }
    }

    /// How a part's bytes appear in the list of largest items.
    public enum Listing: Sendable {
        /// Each claimed path is one item, its companions included (a database, a store).
        case each
        /// Each entry inside the claimed folder is an item (task folders, extensions, worktrees).
        case entries
    }

    /// What the number under a part's title counts.
    public enum Count: Sendable, Equatable {
        /// Folders directly inside the claimed folders, hidden ones left out: "9 folders", "34 extensions".
        case folders(unit: String)
        /// Files anywhere inside the claimed paths: "393 transcripts".
        case files(unit: String)
        /// Git checkouts in the claimed folders or one level further down (`<task>/<repo>`): "6 checkouts".
        case checkouts

        /// The counted thing, singular.
        public var unit: String {
            switch self {
            case .folders(let unit), .files(let unit): unit
            case .checkouts: "checkout"
            }
        }
    }

    /// One part of the tool's data: a tile on the usage screen.
    public struct Part: Sendable {
        public var id: String
        public var title: String
        /// Under the title when the part counts nothing: "checkpoints".
        public var caption: String?
        public var count: Count?
        public var claims: [Claim]
        public var listing: Listing
        /// Where the tool itself cleans this part, or that it doesn't.
        public var whereToClean: String

        public init(
            id: String,
            title: String,
            caption: String? = nil,
            count: Count? = nil,
            claims: [Claim],
            listing: Listing = .each,
            whereToClean: String
        ) {
            self.id = id
            self.title = title
            self.caption = caption
            self.count = count
            self.claims = claims
            self.listing = listing
            self.whereToClean = whereToClean
        }
    }

    public var tool: CodingTool
    public var folders: [Folder]
    /// The named parts, in the order the screen shows them. No path is claimed twice or inside another claimed path,
    /// and a part that claims a whole folder ("") is the only one claiming in it.
    public var parts: [Part]
    /// Everything in the folders that no part claims. It has no claims of its own.
    public var other: Part

    public init(tool: CodingTool, folders: [Folder], parts: [Part], other: Part) {
        self.tool = tool
        self.folders = folders
        self.parts = parts
        self.other = other
    }

    /// The named parts, then the other part.
    public var allParts: [Part] { parts + [other] }
}

// MARK: - The two layouts

extension CodingToolLayout {
    /// The layout of `tool` on the machine `environment` describes.
    public static func of(_ tool: CodingTool, in environment: CleanEnvironment) -> CodingToolLayout {
        switch tool {
        case .codex: codex(environment)
        case .cursor: cursor(environment)
        }
    }

    /// `$CODEX_HOME` (`~/.codex`) and the Codex app's folder.
    static func codex(_ environment: CleanEnvironment) -> CodingToolLayout {
        CodingToolLayout(
            tool: .codex,
            folders: [
                Folder(id: "home", url: environment.codexHomeDirectory),
                Folder(id: "app", url: environment.codexAppDirectory),
            ],
            parts: [
                Part(
                    id: "tmp", title: "Temporary files", count: .folders(unit: "folder"),
                    claims: [Claim("home", "tmp")], listing: .entries,
                    whereToClean: "Folders Codex's tasks left behind. Codex has no setting that clears them; Bonsai's Codex usage "
                        + "screen moves the old ones you pick to the Trash."
                ),
                Part(
                    id: "sessions", title: "Sessions", count: .files(unit: "transcript"),
                    claims: [Claim("home", "sessions"), Claim("home", "archived_sessions")],
                    whereToClean: "A transcript of every chat, archived ones included. Codex has no setting that deletes them."
                ),
                Part(
                    id: "worktrees", title: "Worktrees", count: .checkouts,
                    claims: [Claim("home", "worktrees")], listing: .entries,
                    whereToClean: "Codex deletes a worktree it made when you archive its chat, and keeps only the 15 "
                        + "most recent unless you change that in its settings."
                ),
                Part(
                    id: "app", title: "Codex app data", caption: "browser data, caches",
                    claims: [Claim("app", "")], listing: .entries,
                    whereToClean: "The Codex app's browser sessions, components and caches, which the app manages itself."
                ),
            ],
            other: Part(
                id: "other", title: "Other Codex data", caption: "databases, logs, plugins", claims: [],
                whereToClean: "Codex's databases, logs, caches and plugins, which Codex manages itself."
            )
        )
    }

    /// The Cursor app's folder and `~/.cursor`.
    static func cursor(_ environment: CleanEnvironment) -> CodingToolLayout {
        let globalStorage = "User/globalStorage"
        return CodingToolLayout(
            tool: .cursor,
            folders: [
                Folder(id: "app", url: environment.cursorAppDirectory),
                Folder(id: "home", url: environment.cursorHomeDirectory),
            ],
            parts: [
                Part(
                    id: "chats", title: "Chat database", caption: "chats and agent state",
                    claims: [Claim("app", globalStorage + "/state.vscdb", companions: ["-wal", "-shm"])],
                    whereToClean: "In Cursor's Command Palette, \"GC Agent KV Blobs\" frees agent data no chat uses, "
                        + "and \"Developer: Delete Old Chats…\" deletes chats older than you choose."
                ),
                Part(
                    id: "snapshots", title: "Snapshots", caption: "checkpoints",
                    claims: [Claim("app", "snapshots")],
                    whereToClean: "Cursor's checkpoints of agent edits. Cursor has no setting that clears them."
                ),
                Part(
                    id: "extensions", title: "Extensions", count: .folders(unit: "extension"),
                    claims: [Claim("home", "extensions")], listing: .entries,
                    whereToClean: "Uninstall the ones you don't use in Cursor's Extensions view."
                ),
                Part(
                    id: "agent", title: "Cursor agent", caption: "chats, projects, versions",
                    claims: [
                        Claim("home", "chats"), Claim("home", "projects"),
                        Claim("app", globalStorage + "/anysphere.cursor-agent-worker"),
                    ],
                    whereToClean: "The agent's chats, project data and copies of its command-line tool. Bonsai's "
                        + "Tool caches screen cleans the old copies."
                ),
                Part(
                    id: "worktrees", title: "Worktrees", count: .checkouts,
                    claims: [Claim("home", "worktrees")], listing: .entries,
                    whereToClean: "Bonsai's Worktrees screen lists these with your other worktrees and removes the "
                        + "finished ones."
                ),
            ],
            other: Part(
                id: "other", title: "Other Cursor data", caption: "history, workspaces, caches", claims: [],
                whereToClean: "Cursor's file history, per-project state and caches. Bonsai's Tool caches screen "
                    + "cleans the caches and Cursor's old state backup."
            )
        )
    }
}
