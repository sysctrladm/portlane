import Foundation

/// Layout of the optional biometric action inside the compact secure field.
public enum VaultFieldAccessoryLayout {
    /// Keep a native single-line text control at its natural height.
    public static func singleLineHeight(nativeHeight: CGFloat, fittingHeight: CGFloat,
                                        fallbackHeight: CGFloat, fieldHeight: CGFloat) -> CGFloat {
        let measured = [nativeHeight, fittingHeight, fallbackHeight].first { $0.isFinite && $0 > 0 } ?? fieldHeight
        return min(fieldHeight, ceil(measured))
    }

    public static let fieldTrailingInset: CGFloat = 3
    public static let accessoryGap: CGFloat = WorkspaceToolbarLayout.actionGap
    public static let fieldLeadingInset: CGFloat = 10
    public static let separatorHeight: CGFloat = 20

    public static func textFrame(width: CGFloat, height: CGFloat, textHeight: CGFloat,
                                 hasBiometric: Bool) -> CGRect {
        let eye = eyeFrame(width: width, height: height, hasBiometric: hasBiometric)
        return CGRect(x: fieldLeadingInset, y: (height - textHeight) / 2,
                      width: max(0, eye.minX - accessoryGap - fieldLeadingInset), height: textHeight)
    }
    public static func buttonFrame(width: CGFloat, height: CGFloat) -> CGRect {
        CGRect(x: width - fieldTrailingInset - InterfaceGlyph.toolbarHitWidth,
               y: (height - InterfaceGlyph.toolbarHitWidth) / 2,
               width: InterfaceGlyph.controlSize.width, height: InterfaceGlyph.controlSize.height)
    }
    public static func separatorFrame(width: CGFloat, height: CGFloat) -> CGRect {
        CGRect(x: buttonFrame(width: width, height: height).minX - accessoryGap - 1,
               y: (height - separatorHeight) / 2, width: 1, height: separatorHeight)
    }
    public static func eyeFrame(width: CGFloat, height: CGFloat, hasBiometric: Bool) -> CGRect {
        let right = buttonFrame(width: width, height: height)
        guard hasBiometric else { return right }
        return CGRect(x: separatorFrame(width: width, height: height).minX - accessoryGap - right.width,
                      y: right.minY, width: right.width, height: right.height)
    }
}
