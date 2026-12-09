import Foundation

/// Layout of the optional biometric action inside the compact secure field.
public enum VaultFieldAccessoryLayout {
    /// Keep a native single-line text control at its natural height.
    public static func singleLineHeight(nativeHeight: CGFloat, fittingHeight: CGFloat,
                                        fallbackHeight: CGFloat, fieldHeight: CGFloat) -> CGFloat {
        let measured = [nativeHeight, fittingHeight, fallbackHeight].first { $0.isFinite && $0 > 0 } ?? fieldHeight
        return min(fieldHeight, ceil(measured))
    }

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
