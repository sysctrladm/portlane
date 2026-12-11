import CoreFoundation
import CoreText
import AppKit
import SwiftUI
import PortlaneCore

/// The single Lucide renderer used by SwiftUI, AppKit menus and CI.
/// Apply the original 2-unit round stroke on the 24-unit design grid, then scale uniformly.
enum InterfaceGlyphDrawing {
    static func sourcePath(_ glyph: InterfaceGlyph) -> CGPath {
        let path = CGMutablePath()
        for command in LucideArtwork.commands(for: glyph) {
            switch command {
            case let .move(point): path.move(to: point)
            case let .line(point): path.addLine(to: point)
            case let .quad(control, end): path.addQuadCurve(to: end, control: control)
            case let .cubic(first, second, end): path.addCurve(to: end, control1: first, control2: second)
            case .close: path.closeSubpath()
            }
        }
        let stroked = path.copy(strokingWithWidth: InterfaceGlyph.sourceStrokeWidth,
                                lineCap: .round, lineJoin: .round, miterLimit: 10)
        let factor = glyph.canvas / InterfaceGlyph.sourceCanvas
        var transform = CGAffineTransform(scaleX: factor, y: factor)
        return stroked.copy(using: &transform) ?? stroked
    }


    static func path(_ glyph: InterfaceGlyph, size: CGFloat = InterfaceGlyph.actionCanvas) -> CGPath {
        let source = sourcePath(glyph)
        guard size != glyph.canvas else { return source }
        var transform = CGAffineTransform(scaleX: size / glyph.canvas, y: size / glyph.canvas)
        return source.copy(using: &transform) ?? source
    }

    static func bitmap(_ glyph: InterfaceGlyph, scale: Int) -> CGImage? {
        guard scale == 1 || scale == 2 else { return nil }
        let width = Int(glyph.canvas) * scale
        guard let context = CGContext(data: nil, width: width, height: width,
                                      bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return nil }
        context.clear(CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(width)))
        context.translateBy(x: 0, y: CGFloat(width))
        context.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.addPath(path(glyph))
        context.fillPath()
        return context.makeImage()
    }

    /// Keep Apple's native biometric artwork, but fit it into the same square
    /// canvas as Lucide templates instead of using its intrinsic symbol size.
    @MainActor static func biometricImage() -> NSImage? {
        guard let symbol = NSImage(systemSymbolName: "touchid", accessibilityDescription: "Unlock With Touch ID") else { return nil }
        let source = symbol.withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: InterfaceGlyph.actionCanvas, weight: .regular)) ?? symbol
        let dimension = InterfaceGlyph.actionCanvas
        guard source.size.width > 0, source.size.height > 0 else { return nil }
        let image = NSImage(size: NSSize(width: dimension, height: dimension), flipped: false) { rect in
            let factor = min(rect.width / source.size.width, rect.height / source.size.height)
            let width = source.size.width * factor, height = source.size.height * factor
            source.draw(in: NSRect(x: rect.midX - width / 2, y: rect.midY - height / 2,
                                   width: width, height: height), from: .zero,
                        operation: .sourceOver, fraction: 1)
            return true
        }
        image.isTemplate = true
        return image
    }

    @MainActor static func selfTest() throws {
        func require(_ condition: Bool, _ message: String) throws {
            if !condition { throw NSError(domain: "Portlane.InterfaceGlyph", code: 1,
                                          userInfo: [NSLocalizedDescriptionKey: message]) }
        }
        let canvas = InterfaceGlyph.actionCanvas
        if let biometric = biometricImage() {
            try require(biometric.isTemplate && biometric.size == CGSize(width: canvas, height: canvas),
                        "Incorrect native biometric canvas")
        }
        for glyph in InterfaceGlyph.allCases {
            let vector = path(glyph).boundingBoxOfPath
            try require(!vector.isEmpty && vector.minX >= -0.01 && vector.minY >= -0.01
                        && vector.maxX <= canvas + 0.01 && vector.maxY <= canvas + 0.01,
                        "Lucide artwork outside display grid: \(glyph.rawValue)")
            for scale in [1, 2] {
                guard let raster = bitmap(glyph, scale: scale), let data = raster.dataProvider?.data,
                      let bytes = CFDataGetBytePtr(data) else {
                    throw NSError(domain: "Portlane.InterfaceGlyph", code: 2,
                                  userInfo: [NSLocalizedDescriptionKey: "Could not rasterize \(glyph.rawValue)"])
                }
                var minX = raster.width, minY = raster.height, maxX = -1, maxY = -1, painted = 0
                for y in 0..<raster.height {
                    for x in 0..<raster.width where bytes[y * raster.bytesPerRow + x * 4 + 3] > 16 {
                        minX = min(minX, x); maxX = max(maxX, x)
                        minY = min(minY, y); maxY = max(maxY, y); painted += 1
                    }
                }
                try require(raster.width == Int(canvas) * scale && raster.height == Int(canvas) * scale,
                            "Incorrect raster size: \(glyph.rawValue)")
                try require(painted >= 4 * scale * scale && maxX >= minX && maxY >= minY,
                            "Empty raster: \(glyph.rawValue) at \(scale)x")
                // Preserve upstream optical offsets; do not force every glyph
                // to the same painted extent or center its ink independently.
                try require(abs(CGFloat(maxX - minX + 1) - vector.width * CGFloat(scale)) <= 2
                            && abs(CGFloat(maxY - minY + 1) - vector.height * CGFloat(scale)) <= 2,
                            "Raster envelope differs from native outline: \(glyph.rawValue)")
            }
            let image = FormMenuAnchor.menuIcon(glyph)
            try require(image.isTemplate && image.size == CGSize(width: canvas, height: canvas),
                        "Incorrect menu template: \(glyph.rawValue)")
            try require(image.representations.count == 2, "Missing Retina representation: \(glyph.rawValue)")
        }
        try require(LucideArtwork.commands(for: .split) != LucideArtwork.commands(for: .splitDown), "Missing split direction")
        try require(LucideArtwork.commands(for: .folder) != LucideArtwork.commands(for: .folderOpen), "Missing open folder artwork")
        try require(LucideArtwork.commands(for: .close) != LucideArtwork.commands(for: .closePane), "Missing close pane artwork")
        for glyph in InterfaceGlyph.allCases where glyph.isDisclosure {
            let bounds = path(glyph).boundingBoxOfPath
            try require(max(bounds.width, bounds.height) <= 11 && min(bounds.width, bounds.height) <= 6,
                        "Disclosure icon unexpectedly enlarged: \(glyph.rawValue)")
        }
        print("Native Lucide renderer self-test passed (\(InterfaceGlyph.allCases.count) glyphs, 1x and 2x).")
    }

    /// Review sheet from the actual native renderer: 1x/2x, light/dark.
    @MainActor static func writeGallery(to url: URL) throws {
        let glyphs = InterfaceGlyph.allCases
        let columns = 5, cellWidth = 144, cellHeight = 46
        let rows = (glyphs.count + columns - 1) / columns
        let width = columns * cellWidth, height = rows * cellHeight * 4
        guard let context = CGContext(data: nil, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw CocoaError(.fileWriteUnknown)
        }
        for band in 0..<4 {
            let light = band % 2 == 0
            let scale: CGFloat = band < 2 ? 1 : 2
            let bottom = CGFloat((3 - band) * rows * cellHeight)
            context.setFillColor(CGColor(gray: light ? 0.94 : 0.14, alpha: 1))
            context.fill(CGRect(x: 0, y: bottom, width: CGFloat(width), height: CGFloat(rows * cellHeight)))
            for (index, glyph) in glyphs.enumerated() {
                let x = CGFloat((index % columns) * cellWidth + 8)
                let y = bottom + CGFloat((rows - index / columns - 1) * cellHeight + 5)
                let size = glyph.canvas * scale
                context.saveGState()
                context.translateBy(x: x + (36 - size) / 2, y: y + (36 + size) / 2)
                context.scaleBy(x: scale, y: -scale)
                context.setFillColor(CGColor(gray: light ? 0.36 : 0.72, alpha: 1))
                context.addPath(path(glyph))
                context.fillPath()
                context.restoreGState()
                let label = "\(glyph.rawValue) \(Int(scale))x"
                let text = NSAttributedString(string: label, attributes: [
                    .font: NSFont.systemFont(ofSize: 11),
                    .foregroundColor: light ? NSColor.darkGray : NSColor.lightGray
                ])
                let line = CTLineCreateWithAttributedString(text as CFAttributedString)
                context.textPosition = CGPoint(x: x + 43, y: y + 13)
                CTLineDraw(line, context)
            }
        }
        guard let image = context.makeImage(),
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try png.write(to: url, options: .atomic)
    }
}

/// Ordinary interface icons cannot override the shared canvas.
struct PortlaneIcon: View {
    let glyph: InterfaceGlyph
    let color: Color
    var body: some View {
        PortlaneIconArtwork(glyph: glyph, color: color, size: InterfaceGlyph.actionCanvas)
    }
}

/// Separate renderer for illustrations and inset checkbox marks.
struct PortlaneIconArtwork: View {
    let glyph: InterfaceGlyph
    let color: Color
    let size: CGFloat
    var body: some View {
        Path(InterfaceGlyphDrawing.path(glyph, size: size))
            .fill(color, style: FillStyle(eoFill: false))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

extension View {
    func portlaneIconControlFrame() -> some View {
        frame(width: InterfaceGlyph.controlSize.width, height: InterfaceGlyph.controlSize.height)
    }
}

struct PortlaneStatusIndicator: View {
    let color: Color
    var diameter: CGFloat = InterfaceGlyph.statusDiameter
    var canvasAlignment: Alignment = .center
    var body: some View {
        Circle().fill(color)
            .frame(width: diameter, height: diameter)
            .frame(width: InterfaceGlyph.actionCanvas, height: InterfaceGlyph.actionCanvas, alignment: canvasAlignment)
            .portlaneIconControlFrame()
    }
}
