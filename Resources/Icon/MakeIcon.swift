import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Draws Bonsai's app icon: the menu-bar glyph's silhouette (Sources/CleanClaudeApp/BonsaiGlyph.swift) in light
// on a deep jade macOS rounded square. `make icon` builds and runs it, then turns the PNGs into
// Resources/AppIcon.icns with iconutil:
//
//   swiftc -swift-version 6 -parse-as-library -o build/icon/make-icon \
//       Resources/Icon/MakeIcon.swift Sources/CleanClaudeApp/BonsaiGlyph.swift
//   build/icon/make-icon build/icon/AppIcon.iconset
//   iconutil -c icns -o Resources/AppIcon.icns build/icon/AppIcon.iconset
//
// Every size is drawn from the shapes, not scaled down from the largest.

@main
enum MakeIcon {
    /// iconutil's file names and their pixel sizes.
    static let files: [(name: String, pixels: Int)] = [
        ("icon_16x16", 16), ("icon_16x16@2x", 32), ("icon_32x32", 32), ("icon_32x32@2x", 64),
        ("icon_128x128", 128), ("icon_128x128@2x", 256), ("icon_256x256", 256), ("icon_256x256@2x", 512),
        ("icon_512x512", 512), ("icon_512x512@2x", 1024),
    ]

    static func main() throws {
        guard let folder = CommandLine.arguments.dropFirst().first else {
            FileHandle.standardError.write(Data("usage: make-icon <folder.iconset>\n".utf8))
            exit(2)
        }
        let output = URL(fileURLWithPath: folder, isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for file in files {
            let image = try draw(pixels: file.pixels)
            try writePNG(image, to: output.appending(path: "\(file.name).png"))
        }
        print("wrote \(files.count) images to \(output.path)")
    }

    static func draw(pixels: Int) throws -> CGImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw IconError.context }
        let scale = CGFloat(pixels) / 1024
        // A 1024-point canvas with y going down, like the glyph's grid.
        context.translateBy(x: 0, y: CGFloat(pixels))
        context.scaleBy(x: scale, y: -scale)
        let small = pixels <= 32
        IconArt(context: context, detailed: !small).draw()
        guard let image = context.makeImage() else { throw IconError.context }
        return image
    }

    static func writePNG(_ image: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw IconError.write(url.path) }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw IconError.write(url.path) }
    }

    enum IconError: Error {
        case context
        case write(String)
    }
}

/// The picture on a 1024 canvas (y down): Apple's macOS grid puts the 824-point rounded square 100 points in. A deep
/// jade square lit from the top left, a pale disc, and the bonsai in light: mint foliage, a pale bark trunk, a celadon
/// pot. The same garden as the app's Overview, so the Dock and the window look like one thing.
struct IconArt {
    let context: CGContext
    /// Shadows, the glass edge and the small highlights; left out at 16 and 32 pixels, where they only blur the shape.
    let detailed: Bool

    static let body = CGRect(x: 100, y: 100, width: 824, height: 824)

    func draw() {
        let square = Self.squircle(in: Self.body)
        if detailed {
            context.saveGState()
            context.setShadow(offset: CGSize(width: 0, height: 12), blur: 24, color: color(0x000000, 0.3))
            context.addPath(square)
            context.setFillColor(color(0x15523A))
            context.fillPath()
            context.restoreGState()
        }
        context.saveGState()
        context.addPath(square)
        context.clip()
        gradient([color(0x2F9467), color(0x176B48), color(0x0C3D29)], from: CGPoint(x: 200, y: 120), to: CGPoint(x: 820, y: 924))
        if detailed {
            // Light from the top left.
            radial(color(0xFFFFFF, 0.2), at: CGPoint(x: 300, y: 230), radius: 520)
            // The disc the tree stands against.
            fill(CGPath(ellipseIn: CGRect(x: 512 - 300, y: 470 - 300, width: 600, height: 600), transform: nil),
                 color(0xD6F5E2, 0.13))
        }
        drawTree()
        context.restoreGState()
        if detailed {
            // A glass edge: bright along the top, fading down.
            context.saveGState()
            context.addPath(square)
            context.setLineWidth(6)
            context.replacePathWithStrokedPath()
            context.clip()
            gradient([color(0xFFFFFF, 0.45), color(0xFFFFFF, 0.04), color(0xFFFFFF, 0.12)],
                     from: CGPoint(x: 512, y: 100), to: CGPoint(x: 512, y: 924))
            context.restoreGState()
        }
    }

    private func drawTree() {
        // The glyph's 64 grid, its shape centred in the square with room around it.
        context.saveGState()
        // A little larger at 16 and 32 pixels, where every pixel of the shape counts.
        let unit: CGFloat = detailed ? 11.2 : 12.8
        context.translateBy(x: 512 - 31 * unit, y: 524 - 30 * unit)
        context.scaleBy(x: unit, y: unit)

        if detailed {
            fill(CGPath(ellipseIn: CGRect(x: 12, y: 55.4, width: 40, height: 4), transform: nil), color(0x04190F, 0.35))
        }
        // Back to front: pot, soil, trunk (its foot hidden behind the rim), rim, foliage.
        let pot = BonsaiGlyph.pot()
        shaded(pot, base: color(0x7FBFA9), light: color(0xB9E6D4), shift: CGSize(width: -0.8, height: -0.9))
        if detailed {
            fill(CGPath(ellipseIn: CGRect(x: 17, y: 43.2, width: 30, height: 2), transform: nil), color(0x2B4A35))
        }
        clipped(to: CGPath(rect: CGRect(x: 0, y: 0, width: BonsaiGlyph.grid, height: 46), transform: nil)) {
            shaded(BonsaiGlyph.trunk(), base: color(0xB98D66), light: color(0xEBD3B5), shift: CGSize(width: -0.7, height: -0.4))
        }
        fill(CGPath(roundedRect: CGRect(x: 13, y: 44, width: 38, height: 4.5), cornerWidth: 1.5, cornerHeight: 1.5,
                    transform: nil), color(0xCDEFE2))

        for pad in BonsaiGlyph.foliage() {
            if detailed {
                // Each pad casts a soft shadow on what is behind it.
                context.saveGState()
                context.setShadow(offset: CGSize(width: 0, height: 0.9), blur: 1.6, color: color(0x04190F, 0.45))
                fill(pad, color(0x7FD3A0))
                context.restoreGState()
            }
            shaded(pad, base: color(0x7FD3A0), light: color(0xD9F7E3), shift: CGSize(width: -0.9, height: -1.4))
            if detailed {
                clipped(to: pad) {
                    var move = CGAffineTransform(translationX: -2.2, y: -2.8)
                    fill(pad.copy(using: &move) ?? pad, color(0xFFFFFF, 0.45))
                }
            }
        }
        context.restoreGState()
    }

    /// The base colour, then the lighter colour shifted up-left inside the shape: lit from the top left.
    private func shaded(_ path: CGPath, base: CGColor, light: CGColor, shift: CGSize) {
        fill(path, base)
        clipped(to: path) {
            var move = CGAffineTransform(translationX: shift.width, y: shift.height)
            fill(path.copy(using: &move) ?? path, light)
        }
    }

    private func clipped(to path: CGPath, _ body: () -> Void) {
        context.saveGState()
        context.addPath(path)
        context.clip()
        body()
        context.restoreGState()
    }

    private func fill(_ path: CGPath, _ fillColor: CGColor) {
        context.addPath(path)
        context.setFillColor(fillColor)
        context.fillPath()
    }

    private func radial(_ tint: CGColor, at center: CGPoint, radius: CGFloat) {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let clear = tint.copy(alpha: 0) ?? tint
        guard let gradient = CGGradient(colorsSpace: space, colors: [tint, clear] as CFArray, locations: nil) else { return }
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }

    private func gradient(_ colors: [CGColor], from start: CGPoint, to end: CGPoint) {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil) else { return }
        context.drawLinearGradient(gradient, start: start, end: end, options: [])
    }

    private func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha
        )
    }

    /// A superellipse (|x|^5 + |y|^5 = 1), close to the continuous corners of macOS icons.
    static func squircle(in rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let steps = 720
        let exponent = 2.0 / 5.0
        for step in 0..<steps {
            let angle = Double(step) / Double(steps) * 2 * .pi
            let cosine = cos(angle), sine = sin(angle)
            let x = rect.midX + rect.width / 2 * CGFloat(copysign(pow(abs(cosine), exponent), cosine))
            let y = rect.midY + rect.height / 2 * CGFloat(copysign(pow(abs(sine), exponent), sine))
            if step == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        path.closeSubpath()
        return path
    }
}
