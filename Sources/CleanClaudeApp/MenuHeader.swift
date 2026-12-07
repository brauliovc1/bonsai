import CleanAppModel
import SwiftUI

/// The menu window's top line: the bonsai mark and the app's name, a "Test mode" tag while
/// BONSAI_SCAN_ROOTS is set (the folders it scans are in its tooltip), and Refresh, which turns into a
/// spinner while a scan runs.
struct MenuHeader: View {
    let app: AppModel
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 7) {
            BonsaiMark()
                .frame(width: 18, height: 18)
            Text(AppInfo.name)
                .font(BonsaiFont.display(16))
            Spacer(minLength: 8)
            if let testMode = app.testModeText {
                Text("Test mode")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Palette.orange)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Palette.tint(.orange), in: Capsule())
                    .help(testMode)
            }
            if app.isScanning {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 24, height: 24)
            } else {
                Button { app.requestRefresh() } label: {
                    Image(systemName: "arrow.clockwise")
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                        .background(hovering ? Color.primary.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain)
                .onHover { hovering = $0 }
                .help("Refresh")
                .accessibilityLabel("Refresh")
            }
        }
    }
}

/// The bonsai glyph in the app icon's colours: a celadon pot, bark, jade foliage.
struct BonsaiMark: View {
    var body: some View {
        ZStack {
            BonsaiPart(part: .pot).fill(Palette.glazeBottom)
            BonsaiPart(part: .trunk).fill(Palette.bark)
            BonsaiPart(part: .foliage).fill(Palette.leaf)
        }
        .accessibilityHidden(true)
    }
}

/// One part of `BonsaiGlyph`, scaled from its 64 x 64 grid (y down, like SwiftUI) to the frame.
private struct BonsaiPart: Shape {
    enum Part { case pot, trunk, foliage }
    let part: Part

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch part {
        case .pot: path.addPath(Path(BonsaiGlyph.pot()))
        case .trunk: path.addPath(Path(BonsaiGlyph.trunk()))
        case .foliage: for pad in BonsaiGlyph.foliage() { path.addPath(Path(pad)) }
        }
        let scale = CGAffineTransform(scaleX: rect.width / BonsaiGlyph.grid, y: rect.height / BonsaiGlyph.grid)
        return path.applying(scale).offsetBy(dx: rect.minX, dy: rect.minY)
    }
}
