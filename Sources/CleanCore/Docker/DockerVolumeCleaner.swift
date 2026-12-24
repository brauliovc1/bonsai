import Foundation

/// Deletes the unnamed volumes a person picked, with `docker volume rm`. Never `-f`, never a named volume, and only
/// ones Docker still says no container uses, asked again right before; docker itself refuses one that is in use.
/// With `DockerCleaner`'s prune, the only docker commands in the codebase that change anything.
public struct DockerVolumeCleaner: Sendable {
    public struct Result: Sendable, Equatable {
        /// The volumes docker says it deleted.
        public var deleted: [String] = []
        /// Picked, but in use, named or gone when Docker was asked again; not touched.
        public var leftAlone: [String] = []
        /// What docker said about the ones it could not delete.
        public var failures: [String] = []
        /// Free space after minus before, never negative. Docker Desktop shrinks its disk image some time later, so this
        /// can be 0 right after.
        public var freedBytes: Int64?
        public var logError: String?
    }

    /// Names in one `docker volume rm`.
    static let batch = 100

    let scanner: DockerVolumeScanner
    let freeSpace: FreeSpaceProbe
    let log: RemovalLog
    let now: @Sendable () -> Date
    var timeout: Duration = .seconds(300)

    static func arguments(_ names: [String]) -> [String] { ["volume", "rm"] + names }

    /// nil when docker is not installed.
    public init?(environment: CleanEnvironment, runner: CommandRunner = .live) {
        guard let scanner = DockerVolumeScanner(environment: environment, runner: runner) else { return nil }
        self.init(
            scanner: scanner, freeSpace: .volume(containing: environment.homeDirectory),
            log: RemovalLog(environment: environment), now: environment.now
        )
    }

    init(
        scanner: DockerVolumeScanner,
        freeSpace: FreeSpaceProbe,
        log: RemovalLog,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.scanner = scanner
        self.freeSpace = freeSpace
        self.log = log
        self.now = now
    }

    /// Deletes `picked`, given a `report` made just now that says Docker Desktop is running (`pruneBlocker`). Throws, with
    /// nothing deleted, when it may not run or Docker can't say what is unused.
    public func delete(_ picked: [DockerVolume], report: DockerReport) async throws -> Result {
        if let reason = report.pruneBlocker { throw DockerVolumeScanner.Failure(description: reason) }
        let unused = Set(try await scanner.unusedNames())
        let names = picked.map(\.name).uniqued()
        let allowed = names.filter(unused.contains)
        var result = Result(leftAlone: names.filter { !unused.contains($0) })
        guard !allowed.isEmpty else { return result }

        let before = freeSpace.availableBytes()
        for start in stride(from: 0, to: allowed.count, by: Self.batch) {
            let names = Array(allowed[start..<min(start + Self.batch, allowed.count)])
            do {
                let ran = try await scanner.runner.run(scanner.docker, Self.arguments(names), timeout: timeout)
                // docker prints each name it deleted, whatever happened to the others.
                let printed = Set(ran.stdoutString.split(whereSeparator: \.isNewline).map(String.init))
                result.deleted += names.filter(printed.contains)
                result.failures += ran.stderr.split(whereSeparator: \.isNewline).map(String.init)
                if ran.timedOut {
                    result.failures.append("docker volume rm timed out")
                    break
                }
            } catch {
                result.failures.append("docker could not be started: \(error)")
                break
            }
        }
        if let before, let after = freeSpace.availableBytes() { result.freedBytes = max(0, after - before) }
        if !result.deleted.isEmpty { record(&result, picked: picked) }
        return result
    }

    private func record(_ result: inout Result, picked: [DockerVolume]) {
        let deleted = Set(result.deleted)
        let count = result.deleted.count
        let names = result.deleted.prefix(10).map { String($0.prefix(12)) }.joined(separator: ", ")
        var notes = ["docker volume rm: deleted \(count) unnamed \(count == 1 ? "volume" : "volumes")",
                     names + (count > 10 ? " and \(count - 10) more" : "")]
        if !result.failures.isEmpty { notes.append("\(result.failures.count) not deleted") }
        do {
            try log.append(RemovalLogEntry(
                date: now(),
                mode: .manual,
                action: .dockerVolumesDelete,
                repoPath: scanner.docker.path,
                path: scanner.docker.path,
                estimatedBytes: picked.filter { deleted.contains($0.name) }.compactMap(\.bytes).reduce(0, +),
                freedBytes: result.freedBytes,
                notes: notes
            ))
        } catch {
            result.logError = "\(error)"
        }
    }
}
