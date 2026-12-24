@testable import CleanCore
import CleanTestSupport
import Foundation
import Testing

/// Docker's unnamed volumes: which ones are listed, and the only command that deletes any.
@Suite("Docker's unnamed volumes")
struct DockerVolumesTests {
    private static let docker = URL(fileURLWithPath: "/fake/bin/docker")
    private static let desktop = DockerReport(state: .running, daemonOperatingSystem: "Docker Desktop")
    private static let first = String(repeating: "a1", count: 32)
    private static let second = String(repeating: "b2", count: 32)

    private static func listed(_ names: [String], driver: String = "local") -> String {
        names.map { #"{"Driver":"\#(driver)","Labels":"com.docker.volume.anonymous=","Name":"\#($0)","Size":"N/A"}"# + "\n" }.joined()
    }

    private func scanner(_ runner: ScriptedCommandRunner) -> DockerVolumeScanner {
        DockerVolumeScanner(docker: Self.docker, runner: runner.runner)
    }

    @Test func listsOnlyUnnamedLocalVolumesWithTheirDates() async throws {
        let runner = ScriptedCommandRunner { call in
            switch call.arguments {
            case DockerVolumeScanner.listArguments:
                return ScriptedCommandRunner.result(stdout: Self.listed([Self.first, "myapp_postgres", Self.second, "ABCDEF"])
                    + Self.listed([String(repeating: "c", count: 64)], driver: "nfs") + "WARNING: not json\n")
            case DockerVolumeScanner.inspectArguments([Self.first, Self.second]):
                // The second one went meanwhile: docker exits 1 and still prints the first.
                return ScriptedCommandRunner.result(
                    exitCode: 1, stdout: #"{"CreatedAt":"2026-09-13T21:00:37Z","Labels":null,"Name":"\#(Self.first)"}"# + "\n",
                    stderr: "Error response from daemon: get \(Self.second): no such volume"
                )
            default: throw ScriptedCommandRunner.StartFailure()
            }
        }
        let volumes = try await scanner(runner).list()
        #expect(volumes.map(\.name) == [Self.first, Self.second], "a volume somebody named is never listed")
        #expect(volumes.map(\.createdAt) == [Date(timeIntervalSince1970: 1_789_333_237), nil])
        #expect(volumes.map(\.shortName) == ["a1a1a1a1a1a1", "b2b2b2b2b2b2"] && volumes.allSatisfy { $0.bytes == nil })
        #expect(DockerVolumeScanner.listArguments.contains("dangling=true"), "only ones no container uses")
    }

    @Test func readsDockersSizesAndSaysWhyWhenItCant() async throws {
        let json = #"[{"Links":"0","Name":"\#(Self.first)","Size":"315.1MB"},{"Links":"2","Name":"named","Size":"0B"},{"Name":"odd","Size":"N/A"}]"#
        let runner = ScriptedCommandRunner { _ in ScriptedCommandRunner.result(stdout: json + "\n") }
        #expect(try await scanner(runner).sizes() == [Self.first: 315_100_000, "named": 0])
        #expect(runner.calls.map(\.arguments) == [["system", "df", "-v", "--format", "{{json .Volumes}}"]])
        #expect(try #require(runner.calls.first).timeout >= .seconds(300), "it took 87 s for 537 volumes on a busy Mac")

        let none = ScriptedCommandRunner { _ in ScriptedCommandRunner.result(stdout: "null\n") }
        #expect(try await scanner(none).sizes().isEmpty)
        for (result, words) in [
            (ScriptedCommandRunner.result(exitCode: 1, stderr: "daemon error"), "daemon error"),
            (ScriptedCommandRunner.result(exitCode: 15, timedOut: true), "timed out"),
            (ScriptedCommandRunner.result(stdout: "oops"), "can't read"),
        ] {
            let failing = ScriptedCommandRunner { _ in result }
            await #expect { _ = try await scanner(failing).sizes() } throws: { "\($0)".contains(words) }
        }
    }

    // MARK: - Deleting

    private func cleaner(_ runner: ScriptedCommandRunner, log: RemovalLog, freeSpace: [Int64?] = [10, 25]) -> DockerVolumeCleaner {
        DockerVolumeCleaner(scanner: scanner(runner), freeSpace: ScriptedFreeSpace(freeSpace).probe, log: log)
    }

    @Test func deletesOnlyWhatDockerStillSaysIsUnusedAndLogsIt() async throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let log = RemovalLog(directory: folder.url)
        let third = String(repeating: "c3", count: 32)
        let runner = ScriptedCommandRunner { call in
            switch call.arguments {
            // The second is in use by now, so docker doesn't list it.
            case DockerVolumeScanner.listArguments: return ScriptedCommandRunner.result(stdout: Self.listed([Self.first, third]))
            case ["volume", "rm", Self.first, third]:
                return ScriptedCommandRunner.result(
                    exitCode: 1, stdout: Self.first + "\n", stderr: "Error response from daemon: remove \(third): volume is in use\n"
                )
            default: throw ScriptedCommandRunner.StartFailure()
            }
        }
        let picked = [
            DockerVolume(name: Self.first, bytes: 700), DockerVolume(name: Self.second, bytes: 50), DockerVolume(name: third, bytes: 9),
            DockerVolume(name: "myapp_postgres", bytes: 1),
        ]
        let result = try await cleaner(runner, log: log).delete(picked, report: Self.desktop)
        #expect(result.deleted == [Self.first] && result.leftAlone == [Self.second, "myapp_postgres"])
        #expect(result.failures == ["Error response from daemon: remove \(third): volume is in use"])
        #expect(result.freedBytes == 15 && result.logError == nil)
        #expect(runner.calls.allSatisfy { !$0.arguments.contains("-f") && !$0.arguments.contains("--force") })

        let entry = try #require(try log.entries().first)
        #expect(entry.action == .dockerVolumesDelete && entry.estimatedBytes == 700 && entry.freedBytes == 15)
        #expect(entry.notes == ["docker volume rm: deleted 1 unnamed volume", "a1a1a1a1a1a1", "1 not deleted"])
    }

    @Test func manyVolumesGoInBatches() async throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let names = (0..<230).map { String(format: "%064x", $0) }
        let runner = ScriptedCommandRunner { call in
            call.arguments == DockerVolumeScanner.listArguments
                ? ScriptedCommandRunner.result(stdout: Self.listed(names))
                : ScriptedCommandRunner.result(stdout: call.arguments.dropFirst(2).map { $0 + "\n" }.joined())
        }
        let log = RemovalLog(directory: folder.url)
        let result = try await cleaner(runner, log: log).delete(names.map { DockerVolume(name: $0) }, report: Self.desktop)
        #expect(result.deleted == names && result.failures.isEmpty)
        #expect(runner.calls.dropFirst().map { $0.arguments.count - 2 } == [100, 100, 30])
        #expect(try log.entries().count == 1, "one line in the log, however many")
        #expect(try #require(try log.entries().first?.notes.last).hasSuffix(" and 220 more"))
    }

    /// Nothing is deleted when the Docker isn't Docker Desktop, isn't running, or can't say what is unused.
    @Test func anythingUnsureDeletesNothing() async throws {
        let folder = try TemporaryDirectory()
        defer { folder.remove() }
        let log = RemovalLog(directory: folder.url)
        let failing = ScriptedCommandRunner { _ in ScriptedCommandRunner.result(exitCode: 1, stderr: "daemon error") }
        let picked = [DockerVolume(name: Self.first)]
        for report in [DockerReport(state: .notRunning), DockerReport(state: .running, daemonOperatingSystem: "Alpine Linux")] {
            await #expect(throws: DockerVolumeScanner.Failure.self) {
                _ = try await cleaner(failing, log: log).delete(picked, report: report)
            }
        }
        #expect(failing.calls.isEmpty)
        await #expect(throws: DockerVolumeScanner.Failure.self) {
            _ = try await cleaner(failing, log: log).delete(picked, report: Self.desktop)
        }
        #expect(failing.calls.map(\.arguments) == [DockerVolumeScanner.listArguments])
        #expect(try log.entries().isEmpty)
    }
}
