import CleanAppModel
import CleanCore
import SwiftUI

/// The Docker & Simulators screen: what both can free as the headline, then a card each, with what it costs and its
/// one cleanup command behind a sheet. Prune is disabled with the reason (`DockerReport.pruneBlocker`) when it may
/// not run.
struct DockerSimulatorsView: View {
    @Bindable var model: DockerSimulatorsModel
    let volumes: DockerVolumesModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(title: title, subtitle: "Docker's stopped containers, unused images and build cache (volumes "
                    + "stay), and simulators Xcode can't use anymore.")
                DockerSection(model: model)
                if model.dockerStatus == .running {
                    DockerVolumesCard(model: volumes, blocker: model.pruneDisabledReason)
                }
                SimulatorsSection(model: model)
                HStack(spacing: 10) {
                    if model.isScanning {
                        ProgressView().controlSize(.small)
                    }
                    if let date = model.lastScanAt {
                        Text("Scanned \(date, format: .relative(presentation: .named))")
                            .foregroundStyle(Palette.secondaryText)
                    }
                    Spacer()
                }
                .font(.callout)
                .padding(.horizontal, 4)
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 24)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .gardenBackground()
        .navigationTitle("Docker & Simulators")
        .toolbar {
            ToolbarItem {
                Button {
                    Task {
                        await model.refresh()
                        if model.dockerStatus == .running { await volumes.refresh() }
                    }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .help("Scan again")
                .disabled(model.isScanning)
            }
        }
        .sheet(isPresented: $model.isShowingDockerSheet, onDismiss: { model.dismissDockerPrune() }) {
            DockerPruneSheet(model: model)
        }
        .sheet(isPresented: $model.isShowingSimulatorsSheet, onDismiss: { model.dismissSimulatorsDelete() }) {
            SimulatorsDeleteSheet(model: model)
        }
        .task { await model.loadIfNeeded() }
    }

    private var title: String {
        let bytes = (model.canPrune ? model.dockerReclaimableBytes ?? 0 : 0) + (model.unavailableBytes ?? 0)
        return bytes > 0 ? "Up to \(DisplayText.bytes(bytes)) to free" : "Nothing to free here"
    }
}

/// A card with an icon, a title and the section's content.
struct SectionCard<Content: View>: View {
    let systemImage: String
    let title: String
    var tone: StatusTone = .green
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            IconTile(systemImage: systemImage, tone: tone, size: 40)
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(BonsaiFont.section)
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .cardSurface()
    }
}

/// Docker: not installed, not running (with the Docker.raw size), or running with the `docker system df` table.
private struct DockerSection: View {
    let model: DockerSimulatorsModel

    var body: some View {
        SectionCard(systemImage: "shippingbox", title: "Docker", tone: model.dockerStatus == .running ? .green : .grey) {
            Text(model.dockerStatusText)
            if let image = model.dockerDiskImageText {
                Label(image, systemImage: "internaldrive").foregroundStyle(Palette.secondaryText)
            }
            if let hint = model.startDockerHint {
                Label(hint, systemImage: "power").foregroundStyle(Palette.secondaryText)
            }
            if model.dockerStatus == .running {
                usageTable
            }
            ForEach(model.dockerWarnings, id: \.self) { warning in
                Label(warning, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(Palette.orange)
            }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Button("Prune…") { Task { await model.beginDockerPrune() } }
                    .glassButton()
                    .disabled(!model.canPrune)
                    .help(model.pruneDisabledReason ?? "Run \(DockerPruneConfirmation.command) after you confirm")
                Text(model.pruneDisabledReason
                    ?? "Up to \(DisplayText.bytes(model.dockerReclaimableBytes)) (an estimate; volumes and tagged images stay).")
                    .font(.callout)
                    .foregroundStyle(Palette.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 4)
        }
    }

    private var usageTable: some View {
        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
            GridRow {
                Text("Type").foregroundStyle(Palette.secondaryText)
                Text("Count").foregroundStyle(Palette.secondaryText)
                Text("Size").foregroundStyle(Palette.secondaryText).gridColumnAlignment(.trailing)
                Text("Reclaimable").foregroundStyle(Palette.secondaryText).gridColumnAlignment(.trailing)
            }
            Divider().gridCellUnsizedAxes(.horizontal)
            ForEach(model.dockerUsage) { line in
                GridRow {
                    Text(line.type)
                    Text(line.countText).foregroundStyle(Palette.secondaryText)
                    Text(line.sizeText).monospacedDigit()
                    Text(line.reclaimableText).monospacedDigit()
                }
            }
        }
        .font(.callout)
        .padding(12)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Simulators: device and cache sizes, the unavailable devices, and the installed runtimes (read-only).
private struct SimulatorsSection: View {
    let model: DockerSimulatorsModel

    var body: some View {
        SectionCard(systemImage: "iphone", title: "Simulators", tone: model.unavailableDevices.isEmpty ? .grey : .green) {
            if model.noXcode {
                Label("Xcode isn't installed (xcode-select -p fails), so simulators aren't looked at.",
                      systemImage: "hammer")
                    .foregroundStyle(Palette.secondaryText)
            } else if model.simulators == nil {
                Text("Not scanned yet.").foregroundStyle(Palette.secondaryText)
            } else {
                sizes
                unavailable
                runtimes
            }
            ForEach(model.simulatorWarnings, id: \.self) { warning in
                Label(warning, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(Palette.orange)
            }
        }
    }

    private var sizes: some View {
        HStack(spacing: 28) {
            figure("Devices", DisplayText.bytes(model.devicesBytes))
            figure("Caches", DisplayText.bytes(model.cachesBytes))
        }
    }

    private func figure(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value == "–" ? "Not measured" : value)
                .font(value == "–" ? .callout : BonsaiFont.rowNumber)
                .foregroundStyle(value == "–" ? Palette.secondaryText : Color.primary)
                .monospacedDigit()
            Text(label).font(.callout).foregroundStyle(Palette.secondaryText)
        }
    }

    private var unavailable: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Unavailable devices (their runtime is gone)").font(.headline).padding(.top, 6)
            if model.unavailableDevices.isEmpty {
                Label("None. Every simulator has its runtime.", systemImage: "leaf")
                    .foregroundStyle(Palette.secondaryText)
            } else {
                ForEach(model.unavailableDevices) { device in
                    HStack(alignment: .firstTextBaseline) {
                        Text(device.name)
                        Text(device.runtimeName).foregroundStyle(Palette.secondaryText)
                        Spacer()
                        Text(DisplayText.bytes(device.sizeBytes)).font(BonsaiFont.listNumber).monospacedDigit()
                    }
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Button("Delete unavailable…") { Task { await model.beginSimulatorsDelete() } }
                    .glassButton()
                    .disabled(!model.canDeleteUnavailable)
                    .help("Run \(SimulatorsConfirmation.command) after you confirm")
                Text(model.unavailableDevices.isEmpty ? "Nothing to delete." : "Up to \(DisplayText.bytes(model.unavailableBytes))")
                    .font(.callout)
                    .foregroundStyle(Palette.secondaryText)
            }
            .padding(.top, 4)
        }
    }

    private var runtimes: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Runtimes (read-only)").font(.headline).padding(.top, 6)
            if model.runtimeLines.isEmpty {
                Text("None found.").foregroundStyle(Palette.secondaryText)
            } else {
                ForEach(model.runtimeLines) { runtime in
                    HStack(alignment: .firstTextBaseline) {
                        Text(runtime.name)
                        Text(runtime.kindText).foregroundStyle(Palette.secondaryText)
                        Spacer()
                        Text(runtime.sizeText).font(BonsaiFont.listNumber).monospacedDigit()
                    }
                }
            }
            Text(DockerSimulatorsModel.runtimesHint)
                .font(.callout)
                .foregroundStyle(Palette.secondaryText)
        }
    }
}
