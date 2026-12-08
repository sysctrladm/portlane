import CoreFoundation
import AppKit
import SwiftUI
import PortlaneCore

/// Stable creation-menu artwork; the terminal also shares its path with SwiftUI.
/// Workspace folders use their original native SF Symbols.
enum CreationGlyphDrawing {
    static func paths(_ glyph: CreationMenuGlyph) -> (outline: CGPath, dots: CGPath) {
        let outline = CGMutablePath()
        let dots = CGMutablePath()
        for element in glyph.elements {
            switch element {
            case let .roundedRect(rect, radius):
                outline.addRoundedRect(in: rect, cornerWidth: radius, cornerHeight: radius)
            case let .polyline(points, closed):
                guard let first = points.first else { continue }
                outline.move(to: first)
                for point in points.dropFirst() { outline.addLine(to: point) }
                if closed { outline.closeSubpath() }
            case let .dot(center, radius):
                dots.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius,
                                           width: radius * 2, height: radius * 2))
            }
        }
        return (outline, dots)
    }

    static func bitmap(_ glyph: CreationMenuGlyph, scale: Int) -> CGImage? {
        guard scale == 1 || scale == 2 else { return nil }
        let size = CreationMenuGlyph.menuCanvasSize
        let width = Int(size.width) * scale, height = Int(size.height) * scale
        guard let context = CGContext(data: nil, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return nil }
        context.clear(CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
        let rect = CreationMenuGlyph.menuOpticalRect
        // The vector paths use top-left coordinates, just like SwiftUI.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))
        context.translateBy(x: rect.minX, y: rect.minY)
        context.setStrokeColor(CGColor(gray: 0, alpha: 1))
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.setLineWidth(CreationMenuGlyph.strokeWidth)
        context.setLineJoin(.round)
        context.setLineCap(.round)
        let paths = paths(glyph)
        context.addPath(paths.outline)
        context.strokePath()
        context.addPath(paths.dots)
        context.fillPath()
        return context.makeImage()
    }

    /// Run the actual bitmap renderer on macOS CI, rather than only testing
    /// geometry in the platform-independent core.
    @MainActor static func selfTest() throws {
        func require(_ condition: Bool, _ message: String) throws {
            if !condition { throw NSError(domain: "Portlane.MenuGlyph", code: 1,
                                          userInfo: [NSLocalizedDescriptionKey: message]) }
        }
        for glyph in CreationMenuGlyph.allCases {
            let image = FormMenuAnchor.menuIcon(glyph)
            try require(image.isTemplate && image.size == CreationMenuGlyph.menuCanvasSize,
                        "Incorrect native menu template size for \(glyph.rawValue)")
            try require(image.representations.count == 2, "Missing Retina menu representation")
            for scale in [1, 2] {
                guard let raster = bitmap(glyph, scale: scale),
                      let data = raster.dataProvider?.data,
                      let bytes = CFDataGetBytePtr(data) else {
                    throw NSError(domain: "Portlane.MenuGlyph", code: 2,
                                  userInfo: [NSLocalizedDescriptionKey: "Could not rasterize menu glyph"])
                }
                var minX = raster.width, minY = raster.height, maxX = -1, maxY = -1
                for y in 0..<raster.height {
                    for x in 0..<raster.width where bytes[y * raster.bytesPerRow + x * 4 + 3] > 16 {
                        minX = min(minX, x); maxX = max(maxX, x)
                        minY = min(minY, y); maxY = max(maxY, y)
                    }
                }
                try require(abs((maxX - minX + 1) - 15 * scale) <= 2 &&
                            abs((maxY - minY + 1) - 14 * scale) <= 2,
                            "Incorrect visible glyph bounds for \(glyph.rawValue) at \(scale)x")
                try require(abs(minX + maxX - (raster.width - 1)) <= 2 &&
                            abs(minY + maxY - (raster.height - 1)) <= 2,
                            "Off-center menu glyph for \(glyph.rawValue)")
            }
        }
        print("Native creation-menu template glyph self-test passed (1x and 2x).")
    }
}

struct CreationGlyphView: View {
    let glyph: CreationMenuGlyph
    let color: Color
    var body: some View {
        let paths = CreationGlyphDrawing.paths(glyph)
        ZStack(alignment: .topLeading) {
            Path(paths.outline).stroke(color, style: StrokeStyle(lineWidth: CreationMenuGlyph.strokeWidth,
                                                                 lineCap: .round, lineJoin: .round))
            Path(paths.dots).fill(color)
        }
    }
}
