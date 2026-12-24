@testable import CleanAppModel
import CleanCore
import CleanTestSupport
import Foundation
import Testing

/// The Docker screen's unnamed volumes: listed without measuring, never ticked for you, in no total, deleted only when
/// ticked.
@Suite("Docker's unnamed volumes on screen")
@MainActor
struct DockerVolumesModelTests {
    private let small = FakeToolchain.Volume.unnamed("a", size: "2MB", createdAt: "2026-05-01T00:00:00Z")
    private let large = FakeToolchain.Volume.unnamed("b", size: "1.5GB")
    private let named = FakeToolchain.Volume(name: "shop_postgres", size: "9GB")

    private func makeWorld() throws -> (home: FakeHome, toolchain: FakeToolchain, models: ScreenModels) {
        let home = try FakeHome()
        let toolchain = FakeToolchain()
        toolchain.volumes = [small, named, large]
        let app = AppModel(environment: home.environment().withFakeTools())
        return (home, toolchain, ScreenModels(app: app, runner: toolchain.runner, processes: ScriptedProcesses().source))
    }

    /// Measuring makes Docker read every volume, so neither the screen nor the Overview asks for it: only the sheet.
    @Test func theScreenOnlyListsAndTheSheetMeasures() async throws {
        let (home, toolchain, models) = try makeWorld()
        defer { home.remove() }
        let model = models.dockerVolumes
        await models.dockerSimulators.refresh()
        #expect(toolchain.calls.allSatisfy { !$0.arguments.contains("volume") && !$0.arguments.contains("-v") })
        #expect(model.title == nil && model.detail == "Looking for unnamed volumes…")

        await model.loadIfNeeded()
        #expect(model.title == "2 unnamed volumes")
        #expect(model.volumes?.map(\.name) == [small.name, large.name], "oldest first until measured; the named one isn't here")
        #expect(toolchain.calls.allSatisfy { !$0.arguments.contains("-v") })
        #expect(models.overview.summary.bytes(.docker) == 6_200_000_000, "volumes count in no total")

        await model.begin()
        #expect(model.isShowingSheet && !model.isMeasuring && model.picked.isEmpty, "nothing is ticked for you")
        #expect(model.volumes?.map(\.name) == [large.name, small.name], "largest first")
        #expect(model.title == "2 unnamed volumes, \(DisplayText.bytes(1_502_000_000))")
        #expect(model.pickedText == "None ticked" && !model.canDelete && model.confirmTitle == "Delete")
        #expect(toolchain.changingCalls.isEmpty)
    }

    @Test func onlyTheTickedOnesAreDeleted() async throws {
        let (home, toolchain, models) = try makeWorld()
        defer { home.remove() }
        let model = models.dockerVolumes
        await model.begin()
        #expect(await model.deletePicked() == nil, "nothing ticked: nothing to do")
        model.toggle(named.name)
        #expect(model.picked.isEmpty, "only what is listed can be ticked")
        model.pickAll()
        model.toggle(large.name)
        #expect(model.pickedText == "1 ticked, \(DisplayText.bytes(2_000_000))" && model.confirmTitle == "Delete 1 volume")

        let report = try #require(await model.deletePicked())
        #expect(report.succeeded && report.problems.isEmpty)
        #expect(report.summary == "Deleted 1 volume. Docker counted \(DisplayText.bytes(2_000_000)) in it. "
            + DockerPruneConfirmation.slowLine)
        #expect(toolchain.changingCalls.map(\.arguments) == [["volume", "rm", small.name]])
        #expect(toolchain.volumes.map(\.name) == [named.name, large.name])
        #expect(model.volumes?.map(\.name) == [large.name])
        #expect(models.app.logEntries.map(\.action) == [.dockerVolumesDelete])
        #expect(!models.app.isCleaningUp && !model.isDeleting)
    }

    /// A container started with one of them after the sheet opened, or another Docker answers now: left alone.
    @Test func aVolumeInUseByNowOrAnotherDockerIsLeftAlone() async throws {
        let (home, toolchain, models) = try makeWorld()
        defer { home.remove() }
        let model = models.dockerVolumes
        await model.begin()
        model.pickAll()
        toolchain.volumes = toolchain.volumes.map { volume in
            var volume = volume
            if volume.name == large.name { volume.isInUse = true }
            return volume
        }
        let report = try #require(await model.deletePicked())
        #expect(report.result?.deleted == [small.name] && report.result?.leftAlone == [large.name])
        #expect(report.problems == ["1 volume left alone: in use or gone since you picked."])

        toolchain.volumes = [small]
        await model.begin()
        model.pickAll()
        toolchain.daemonOS = "Alpine Linux v3.19"
        let refused = try #require(await model.deletePicked())
        #expect(refused.summary.hasPrefix("Nothing was deleted. ") && toolchain.volumes.count == 1)
        toolchain.daemonOS = "Docker Desktop"

        model.dismiss()
        await model.begin()
        model.pickAll()
        let lock = try #require(try CleanupLock.tryAcquire(environment: models.app.environment))
        let busy = try #require(await model.deletePicked())
        lock.release()
        #expect(busy.summary.hasPrefix("Nothing was deleted. ") && toolchain.volumeRemoveCalls.count == 1)
    }

    @Test func withoutSizesTheyAreStillListed() async throws {
        let (home, toolchain, models) = try makeWorld()
        defer { home.remove() }
        toolchain.volumeSizesFailure = "daemon error"
        let model = models.dockerVolumes
        await model.begin()
        #expect(model.volumes?.count == 2 && model.sizeProblem?.contains("daemon error") == true)
        #expect(model.title == "2 unnamed volumes")
        model.pickAll()
        #expect(model.pickedText == "2 ticked", "no size is made up")

        toolchain.volumes = []
        await model.refresh()
        #expect(model.title == nil && model.detail == "No unnamed volumes are left over." && model.picked.isEmpty)
    }
}
