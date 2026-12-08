import Foundation

/// Shared optical bounds for workspace and native creation-menu symbols.
public enum InterfaceIconMetrics {
    public static let opticalSize = CGSize(width: 15, height: 14)
    public static let slotSize = CGSize(width: 18, height: 18)
    public static let symbolPointSize: CGFloat = 14

    public static func fittedRect(for source: CGSize) -> CGRect? {
        guard source.width.isFinite, source.height.isFinite,
              source.width > 0, source.height > 0 else { return nil }
        let scale = min(opticalSize.width / source.width, opticalSize.height / source.height)
        let size = CGSize(width: source.width * scale, height: source.height * scale)
        return CGRect(x: (slotSize.width - size.width) / 2,
                      y: (slotSize.height - size.height) / 2,
                      width: size.width, height: size.height)
    }
}

/// Compact navigational marks have identical geometry in every orientation.
public enum InterfaceDisclosureGlyph: String, CaseIterable {
    case up = "chevron.up", down = "chevron.down", right = "chevron.right", left = "chevron.left"
    public static let canvasSize = CGSize(width: 10, height: 10)
    public static let strokeWidth: CGFloat = 1.4
    public var points: [CGPoint] {
        switch self {
        case .up: return [CGPoint(x: 1, y: 7), CGPoint(x: 5, y: 3), CGPoint(x: 9, y: 7)]
        case .down: return [CGPoint(x: 1, y: 3), CGPoint(x: 5, y: 7), CGPoint(x: 9, y: 3)]
        case .right: return [CGPoint(x: 3, y: 1), CGPoint(x: 7, y: 5), CGPoint(x: 3, y: 9)]
        case .left: return [CGPoint(x: 7, y: 1), CGPoint(x: 3, y: 5), CGPoint(x: 7, y: 9)]
        }
    }
}

/// Layout of the optional biometric action inside the compact secure field.
public enum VaultFieldAccessoryLayout {
    public static func textFrame(width: CGFloat, height: CGFloat, textHeight: CGFloat,
                                 hasBiometric: Bool) -> CGRect {
        CGRect(x: 10, y: (height - textHeight) / 2,
               width: max(0, width - (hasBiometric ? 46 : 10) - 10), height: textHeight)
    }
    public static func buttonFrame(width: CGFloat, height: CGFloat) -> CGRect {
        CGRect(x: width - 34, y: 0, width: 30, height: height)
    }
    public static func separatorFrame(width: CGFloat, height: CGFloat) -> CGRect {
        CGRect(x: width - 39, y: (height - 22) / 2, width: 1, height: 22)
    }
}
