import Foundation

/// Stable outline artwork, expressed in the same 15 × 14 point optical space
/// as the workspace toolbar. No SF Symbol bearings or baseline metrics.
public enum CreationMenuGlyph: String, CaseIterable {
    case terminal, server, folder

    public enum Element: Equatable {
        case roundedRect(CGRect, radius: CGFloat)
        case polyline([CGPoint], closed: Bool)
        case dot(center: CGPoint, radius: CGFloat)
    }

    public static let strokeWidth: CGFloat = 1.2
    // Native menus normally reserve a 16-point image column. Avoid an additional
    // 18-point padded image which AppKit may shrink to that column.
    public static let menuCanvasSize = CGSize(width: 16, height: 16)
    public static var menuOpticalRect: CGRect {
        CGRect(x: (menuCanvasSize.width - InterfaceIconMetrics.opticalSize.width) / 2,
               y: (menuCanvasSize.height - InterfaceIconMetrics.opticalSize.height) / 2,
               width: InterfaceIconMetrics.opticalSize.width,
               height: InterfaceIconMetrics.opticalSize.height)
    }

    private static func line(_ points: [(CGFloat, CGFloat)], closed: Bool = false) -> Element {
        .polyline(points.map { CGPoint(x: $0.0, y: $0.1) }, closed: closed)
    }

    public var elements: [Element] {
        switch self {
        case .terminal:
            return [
                .roundedRect(CGRect(x: 0.6, y: 0.6, width: 13.8, height: 12.8), radius: 1.8),
                Self.line([(3.2, 4.5), (5.8, 7), (3.2, 9.5)]),
                Self.line([(7.7, 9.5), (11.5, 9.5)])
            ]
        case .server:
            // Two independent horizontal server units (not Apple's rack/list icon).
            return [
                .roundedRect(CGRect(x: 0.6, y: 0.6, width: 13.8, height: 5.2), radius: 1.3),
                .roundedRect(CGRect(x: 0.6, y: 8.2, width: 13.8, height: 5.2), radius: 1.3),
                .dot(center: CGPoint(x: 3.5, y: 3.2), radius: 0.7),
                .dot(center: CGPoint(x: 3.5, y: 10.8), radius: 0.7)
            ]
        case .folder:
            return [Self.line([(0.6, 2.0), (0.6, 0.6), (5.6, 0.6),
                               (7.5, 3.0), (14.4, 3.0), (14.4, 13.4),
                               (0.6, 13.4)], closed: true)]
        }
    }
}
