import CleanCore
import Foundation
import Observation

/// The Docker screen's card and sheet for unnamed volumes no container uses (`DockerVolumeScanner`). They can hold a
/// database, so nothing starts ticked, they count in no total, and a delete can't be undone.
///
/// Listing them is quick, so the screen does it when it opens. Measuring them makes Docker read every file, so that waits
/// until the sheet opens.
@MainActor
@Observable
public final class DockerVolumesModel {
    /// What the sheet shows once it ran.
    public struct Report: Sendable, Equatable {
        public var result: DockerVolumeCleaner.Result?
        /// Why nothing was run.
        public var error: String?
        /// Docker's sizes of the deleted ones, added up; nil when it hadn't measured them all.
        public var deletedBytes: Int64?

        public var succeeded: Bool { result?.deleted.isEmpty == false }

        /// "Deleted 40 volumes. Docker counted 3.1 GB in them. Docker Desktop can take a while to give the space back."
        public var summary: String {
            if let error { return "Nothing was deleted. \(error)" }
            guard let result, !result.deleted.isEmpty else { return "Nothing was deleted." }
            let counted = deletedBytes.map { " Docker counted \(DisplayText.bytes($0)) in \(result.deleted.count == 1 ? "it" : "them")." }
            return "Deleted \(DockerVolumesModel.volumes(result.deleted.count))." + (counted ?? "") + " "
                + DockerPruneConfirmation.slowLine
        }

        /// One line per volume left alone or not deleted.
        public var problems: [String] {
            guard let result else { return [] }
            let left = result.leftAlone.count
            return (left > 0 ? ["\(DockerVolumesModel.volumes(left)) left alone: in use or gone since you picked."] : [])
                + result.failures
                + (result.logError.map { ["Not written to the log: \($0)"] } ?? [])
        }
    }

    public let app: AppModel
    @ObservationIgnored let runner: CommandRunner
    @ObservationIgnored private let loop = ScanLoop()
    @ObservationIgnored private var measuring: Task<Void, Never>?

    /// The volumes, largest first once measured, else oldest first; nil until Docker has listed them.
    public private(set) var volumes: [DockerVolume]?
    /// Why they could not be listed.
    public private(set) var problem: String?
    public private(set) var isMeasuring = false
    /// Why their sizes are missing.
    public private(set) var sizeProblem: String?
    public var isShowingSheet = false
    /// The ticked volumes, by name. Empty each time the sheet opens.
    public private(set) var picked: Set<DockerVolume.ID> = []
    public private(set) var isDeleting = false
    public private(set) var report: Report?

    public init(app: AppModel, runner: CommandRunner = .live) {
        self.app = app
        self.runner = runner
    }

    // MARK: - What the card says

    /// "520 unnamed volumes, 37.1 GB", without the size until Docker has measured them all; nil when there is none.
    public var title: String? {
        guard let volumes, !volumes.isEmpty else { return nil }
        let count = volumes.count == 1 ? "1 unnamed volume" : "\(volumes.count) unnamed volumes"
        return count + (Self.total(volumes).map { ", \(DisplayText.bytes($0))" } ?? "")
    }

    public var detail: String {
        if let problem { return "Bonsai couldn't list Docker's volumes: \(problem)" }
        guard let volumes else { return "Looking for unnamed volumes…" }
        if volumes.isEmpty { return "No unnamed volumes are left over." }
        return "No container uses \(volumes.count == 1 ? "it" : "them"), but a volume can hold a database. So Bonsai never "
            + "ticks one for you, and leaves them out of what it says it can free."
    }

    /// "Made 3 months ago".
    public func ageText(_ volume: DockerVolume) -> String {
        volume.createdAt.map { "Made \(DisplayText.timeAgo($0, now: app.environment.now()))" } ?? "Made at an unknown time"
    }

    /// Every size known: their sum.
    private static func total(_ volumes: [DockerVolume]) -> Int64? {
        let sizes = volumes.compactMap(\.bytes)
        return sizes.count == volumes.count ? sizes.reduce(0, +) : nil
    }

    nonisolated static func volumes(_ count: Int) -> String { count == 1 ? "1 volume" : "\(count) volumes" }

    // MARK: - Looking

    /// Lists the volumes now, keeping the sizes already known; returns when done. Nothing when Docker isn't installed.
    public func refresh() async {
        guard let scanner = DockerVolumeScanner(environment: app.environment, runner: runner) else { return }
        await loop.run { [self] in
            do {
                let listed = try await scanner.list()
                let sizes = Dictionary((volumes ?? []).compactMap { volume in volume.bytes.map { (volume.name, $0) } },
                                       uniquingKeysWith: { first, _ in first })
                show(listed, sizes: sizes)
                problem = nil
            } catch {
                volumes = nil
                picked = []
                problem = "\(error)"
            }
        }
    }

    /// Lists them when Docker runs and they weren't listed yet.
    public func loadIfNeeded() async {
        if volumes == nil { await refresh() }
    }

    /// Asks Docker for the sizes, unless it is already measuring; returns when done.
    public func measure() async {
        if let measuring { return await measuring.value }
        guard volumes?.contains(where: { $0.bytes == nil }) == true,
              let scanner = DockerVolumeScanner(environment: app.environment, runner: runner) else { return }
        isMeasuring = true
        sizeProblem = nil
        let task = Task {
            do {
                let sizes = try await scanner.sizes()
                if let volumes { show(volumes, sizes: sizes) }
            } catch {
                sizeProblem = "Docker didn't say how big they are: \(error)"
            }
            isMeasuring = false
            measuring = nil
        }
        measuring = task
        await task.value
    }

    private func show(_ listed: [DockerVolume], sizes: [String: Int64]) {
        let measured = listed.map { volume in
            DockerVolume(name: volume.name, createdAt: volume.createdAt, bytes: sizes[volume.name] ?? volume.bytes)
        }
        volumes = measured.sorted { first, second in
            if first.bytes != second.bytes { return (first.bytes ?? -1) > (second.bytes ?? -1) }
            if first.createdAt != second.createdAt { return (first.createdAt ?? .distantPast) < (second.createdAt ?? .distantPast) }
            return first.name < second.name
        }
        picked.formIntersection(measured.map(\.name))
    }

    // MARK: - Picking

    /// Opens the sheet with nothing ticked, and measures the volumes if they weren't.
    public func begin() async {
        guard !isDeleting else { return }
        report = nil
        picked = []
        isShowingSheet = true
        await refresh()
        await measure()
    }

    public func dismiss() {
        guard !isDeleting else { return }
        isShowingSheet = false
        report = nil
        picked = []
    }

    public func toggle(_ id: DockerVolume.ID) {
        guard !isDeleting else { return }
        if picked.remove(id) == nil, volumes?.contains(where: { $0.id == id }) == true { picked.insert(id) }
    }

    public func pickAll() { if !isDeleting { picked = Set((volumes ?? []).map(\.id)) } }
    public func pickNone() { if !isDeleting { picked = [] } }

    private var pickedVolumes: [DockerVolume] { (volumes ?? []).filter { picked.contains($0.id) } }

    /// "3 ticked, 1.2 GB"; "3 ticked" until all of them are measured.
    public var pickedText: String {
        guard !picked.isEmpty else { return "None ticked" }
        return "\(picked.count) ticked" + (Self.total(pickedVolumes).map { ", \(DisplayText.bytes($0))" } ?? "")
    }

    /// "Delete 3 volumes".
    public var confirmTitle: String { picked.isEmpty ? "Delete" : "Delete \(Self.volumes(picked.count))" }

    public var canDelete: Bool { !picked.isEmpty && !isDeleting && !app.isCleaningUp && !app.isQuitting }

    // MARK: - Deleting

    /// Deletes the ticked volumes, after asking Docker again that it is Docker Desktop and that no container uses them.
    @discardableResult
    public func deletePicked() async -> Report? {
        guard canDelete else { return nil }
        let chosen = pickedVolumes
        isDeleting = true
        let finished = await app.cleaningUp { () -> Report in
            guard let cleaner = DockerVolumeCleaner(environment: app.environment, runner: runner) else {
                return Report(error: "Docker is not installed.")
            }
            let docker = await DockerScanner(environment: app.environment, runner: runner).scan()
            do {
                let result = try await cleaner.delete(chosen, report: docker)
                let deleted = Set(result.deleted)
                return Report(result: result, deletedBytes: Self.total(chosen.filter { deleted.contains($0.name) }))
            } catch {
                return Report(error: "\(error)")
            }
        }
        let result = finished ?? Report(error: app.busySentence)
        isDeleting = false
        report = result
        if finished != nil {
            app.reloadLog()
            app.disk.refresh()
            await refresh()
        }
        return result
    }
}
