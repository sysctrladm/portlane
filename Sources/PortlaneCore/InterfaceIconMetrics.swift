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
