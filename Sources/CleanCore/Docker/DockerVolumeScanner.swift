import Foundation

/// Lists Docker's unnamed volumes that no container uses, and asks Docker for their sizes. Read-only.
public struct DockerVolumeScanner: Sendable {
    public struct Failure: Error, Sendable, Equatable, CustomStringConvertible {
        public var description: String
    }

    let docker: URL
    let runner: CommandRunner
    var listTimeout: Duration = .seconds(30)
    /// Docker reads every file of every volume for this: half a minute for 500 volumes, more on a busy Mac.
    var sizeTimeout: Duration = .seconds(600)

    static let listArguments = ["volume", "ls", "--filter", "dangling=true", "--format", "{{json .}}"]
    static let sizeArguments = ["system", "df", "-v", "--format", "{{json .Volumes}}"]
    static func inspectArguments(_ names: [String]) -> [String] { ["volume", "inspect", "--format", "{{json .}}"] + names }

    /// nil when docker is not installed.
    public init?(environment: CleanEnvironment, runner: CommandRunner = .live) {
        guard let docker = environment.tools.docker else { return nil }
        self.init(docker: docker, runner: runner)
    }

    init(docker: URL, runner: CommandRunner) {
        self.docker = docker
        self.runner = runner
    }

    private struct Listed: Decodable {
        var Name: String
        var Driver: String?
    }

    private struct Inspected: Decodable {
        var Name: String
        var CreatedAt: String?
    }

    private struct Measured: Decodable {
        var Name: String
        var Size: String?
    }

    /// The unnamed, unused local volumes, with the day each was made; sizes come from `sizes()`. Fast.
    public func list() async throws -> [DockerVolume] {
        let names = try await unusedNames()
        guard !names.isEmpty else { return [] }
        // Only for the dates: a volume that went meanwhile makes docker exit 1, and the others are still printed.
        var dates: [String: Date] = [:]
        if let result = try? await runner.run(docker, Self.inspectArguments(names), timeout: listTimeout) {
            for line in Self.lines(result.stdoutString, as: Inspected.self) {
                dates[line.Name] = line.CreatedAt.flatMap(Self.date)
            }
        }
        return names.map { DockerVolume(name: $0, createdAt: dates[$0]) }
    }

    /// The names of the unnamed local volumes no container uses, as Docker says now.
    func unusedNames() async throws -> [String] {
        let output = try await run(Self.listArguments, timeout: listTimeout, called: "docker volume ls")
        return Self.lines(output, as: Listed.self)
            .filter { ($0.Driver ?? "local") == "local" && DockerVolume.isUnnamed($0.Name) }
            .map(\.Name).uniqued()
    }

    /// The size of every volume Docker has, by name. Slow.
    public func sizes() async throws -> [String: Int64] {
        let output = try await run(Self.sizeArguments, timeout: sizeTimeout, called: "docker system df -v")
        guard let volumes = try? JSONDecoder().decode([Measured]?.self, from: Data(output.utf8)) ?? [] else {
            throw Failure(description: "docker system df -v printed something Bonsai can't read")
        }
        return Dictionary(volumes.compactMap { volume in
            volume.Size.flatMap(DockerSizeParser.bytes(from:)).map { (volume.Name, $0) }
        }, uniquingKeysWith: { first, _ in first })
    }

    private func run(_ arguments: [String], timeout: Duration, called name: String) async throws -> String {
        let result: ProcessResult
        do {
            result = try await runner.run(docker, arguments, timeout: timeout)
        } catch {
            throw Failure(description: "docker could not be started: \(error)")
        }
        if result.timedOut { throw Failure(description: "\(name) timed out") }
        guard result.succeeded else {
            let message = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw Failure(description: "\(name) failed (exit \(result.exitCode))" + (message.isEmpty ? "" : ": \(message)"))
        }
        return result.stdoutString
    }

    private static func lines<Line: Decodable>(_ output: String, as type: Line.Type) -> [Line] {
        let decoder = JSONDecoder()
        return output.split(whereSeparator: \.isNewline).compactMap { try? decoder.decode(type, from: Data($0.utf8)) }
    }

    /// "2026-09-13T21:00:37Z", "2026-09-13T21:00:37+02:00".
    private static func date(_ text: String) -> Date? { ISO8601DateFormatter().date(from: text) }
}
