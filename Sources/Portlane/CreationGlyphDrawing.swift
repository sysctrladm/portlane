import CoreFoundation
import CoreText
import AppKit
import SwiftUI
import PortlaneCore

/// One vector renderer for menus and all ordinary interface artwork. The path
/// is uniformly scaled using its actual curve bounds, not a symbol font box.
enum InterfaceGlyphDrawing {
    static func sourcePath(_ glyph: InterfaceGlyph) -> CGPath {
        let path = CGMutablePath()
        for command in glyph.commands {
            switch command {
            case let .move(point): path.move(to: point)
            case let .line(point): path.addLine(to: point)
            case let .quad(control, end): path.addQuadCurve(to: end, control: control)
            case let .cubic(first, second, end): path.addCurve(to: end, control1: first, control2: second)
            case .close: path.closeSubpath()
            }
        }
        return path
    }

    static func path(_ glyph: InterfaceGlyph) -> CGPath {
        let source = sourcePath(glyph)
        let bounds = source.boundingBoxOfPath
        let span = max(bounds.width, bounds.height)
        guard span > 0 else { return source }
        let scale = (glyph.paintedSpan - glyph.stroke) / span
        let center = glyph.canvas / 2
        var transform = CGAffineTransform(a: scale, b: 0, c: 0, d: scale,
                                         tx: center - bounds.midX * scale,
                                         ty: center - bounds.midY * scale)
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
        context.setStrokeColor(CGColor(gray: 0, alpha: 1))
        context.setLineWidth(glyph.stroke)
        context.setLineJoin(.round)
        context.setLineCap(.round)
        context.addPath(path(glyph))
        context.strokePath()
        return context.makeImage()
    }

    @MainActor static func selfTest() throws {
        func require(_ condition: Bool, _ message: String) throws {
            if !condition { throw NSError(domain: "Portlane.InterfaceGlyph", code: 1,
                                          userInfo: [NSLocalizedDescriptionKey: message]) }
        }
        for glyph in InterfaceGlyph.allCases {
            let vector = path(glyph).boundingBoxOfPath
            try require(abs(vector.midX - glyph.canvas / 2) < 0.001 && abs(vector.midY - glyph.canvas / 2) < 0.001,
                        "Vector not centered: \(glyph.rawValue)")
            try require(abs(max(vector.width, vector.height) + glyph.stroke - glyph.paintedSpan) < 0.001,
                        "Incorrect optical span: \(glyph.rawValue)")
            for scale in [1, 2] {
                guard let raster = bitmap(glyph, scale: scale), let data = raster.dataProvider?.data,
                      let bytes = CFDataGetBytePtr(data) else {
                    throw NSError(domain: "Portlane.InterfaceGlyph", code: 2,
                                  userInfo: [NSLocalizedDescriptionKey: "Could not rasterize \(glyph.rawValue)"])
                }
                var minX = raster.width, minY = raster.height, maxX = -1, maxY = -1
                for y in 0..<raster.height {
                    for x in 0..<raster.width where bytes[y * raster.bytesPerRow + x * 4 + 3] > 16 {
                        minX = min(minX, x); maxX = max(maxX, x)
                        minY = min(minY, y); maxY = max(maxY, y)
                    }
                }
                try require(minX >= 0 && minY >= 0 && maxX < raster.width && maxY < raster.height && maxX >= minX && maxY >= minY,
                            "Empty or invalid raster: \(glyph.rawValue)")
                // Curves and diagonal endpoints need not touch the mathematical
                // envelope at every pixel. Allow one antialiased pixel per edge.
                let painted = max(maxX - minX + 1, maxY - minY + 1)
                try require(abs(CGFloat(painted) - glyph.paintedSpan * CGFloat(scale)) <= 2,
                            "Incorrect raster size: \(glyph.rawValue) at \(scale)x")
                try require(abs(minX + maxX - (raster.width - 1)) <= 2 && abs(minY + maxY - (raster.height - 1)) <= 2,
                            "Off-center raster: \(glyph.rawValue) at \(scale)x")
            }
        }
        for glyph in [InterfaceGlyph.terminal, .server, .folder] {
            let image = FormMenuAnchor.menuIcon(glyph)
            try require(image.isTemplate && image.size == CGSize(width: glyph.canvas, height: glyph.canvas),
                        "Incorrect menu template: \(glyph.rawValue)")
            try require(image.representations.count == 2, "Missing Retina representation")
        }
        print("Native unified icon renderer self-test passed (\(InterfaceGlyph.allCases.count) glyphs, 1x and 2x).")
    }

    /// Draw a CI review sheet using the actual Core Graphics renderer. Kept
    /// out of the application bundle and GitHub Releases.
    @MainActor static func writeGallery(to url: URL) throws {
        let glyphs = InterfaceGlyph.allCases
        let columns = 5, cellWidth = 144, cellHeight = 46
        let rows = (glyphs.count + columns - 1) / columns
        let width = columns * cellWidth, height = rows * cellHeight * 2
        guard let context = CGContext(data: nil, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw CocoaError(.fileWriteUnknown)
        }
        // 2x rendering of the actual 18pt/12pt glyphs, two appearance bands.
        for mode in 0..<2 {
            let bottom = CGFloat(mode == 0 ? rows * cellHeight : 0)
            context.setFillColor(CGColor(gray: mode == 0 ? 0.94 : 0.14, alpha: 1))
            context.fill(CGRect(x: 0, y: bottom, width: CGFloat(width), height: CGFloat(rows * cellHeight)))
            for (index, glyph) in glyphs.enumerated() {
                let x = CGFloat((index % columns) * cellWidth + 8)
                let y = bottom + CGFloat((rows - index / columns - 1) * cellHeight + 5)
                let size = glyph.canvas * 2
                context.saveGState()
                context.translateBy(x: x + (36 - size) / 2, y: y + (36 + size) / 2)
                context.scaleBy(x: 2, y: -2)
                context.setStrokeColor(CGColor(gray: mode == 0 ? 0.36 : 0.72, alpha: 1))
                context.setLineWidth(glyph.stroke)
                context.setLineCap(.round); context.setLineJoin(.round)
                context.addPath(path(glyph)); context.strokePath()
                context.restoreGState()
                // A fixed-width text column, independent of symbol font metrics.
                let text = NSAttributedString(string: glyph.rawValue, attributes: [
                    .font: NSFont.systemFont(ofSize: 11),
                    .foregroundColor: mode == 0 ? NSColor.darkGray : NSColor.lightGray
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

/// The same normalized path and stroke used by the native menu renderer.
struct InterfaceGlyphView: View {
    let glyph: InterfaceGlyph
    let color: Color
    var size: CGFloat? = nil
    var body: some View {
        let dimension = size ?? glyph.canvas
        Path(InterfaceGlyphDrawing.path(glyph))
            .stroke(color, style: StrokeStyle(lineWidth: glyph.stroke, lineCap: .round, lineJoin: .round))
            .frame(width: glyph.canvas, height: glyph.canvas)
            .scaleEffect(dimension / glyph.canvas)
            .frame(width: dimension, height: dimension)
            .accessibilityHidden(true)
    }
}
