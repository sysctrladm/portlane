import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Local window geometry, independent of exported connection/configuration data.
public enum WorkspaceWindowLayout {
    public static let storageKey = "workspaceWindowContentSize.v1"
    public static let defaultContentSize = CGSize(width: 1160, height: 800)
    public static let minimumContentSize = CGSize(width: 750, height: 480)

    public static func validated(_ size: CGSize) -> CGSize? {
        guard size.width.isFinite, size.height.isFinite,
              size.width > 0, size.height > 0,
              size.width <= 100_000, size.height <= 100_000 else { return nil }
        return CGSize(width: max(minimumContentSize.width, size.width),
                      height: max(minimumContentSize.height, size.height))
    }

    public static func savedSize(in defaults: UserDefaults = .standard) -> CGSize {
        guard let values = defaults.array(forKey: storageKey) as? [Double], values.count == 2,
              let size = validated(CGSize(width: values[0], height: values[1])) else { return defaultContentSize }
        return size
    }

    public static func save(_ size: CGSize, in defaults: UserDefaults = .standard) {
        guard let size = validated(size) else { return }
        defaults.set([Double(size.width), Double(size.height)], forKey: storageKey)
    }

    /// Keep the native window's existing top-left placement where possible.
    /// A smaller display may require shrinking the frame or shifting it on-screen.
    public static func restoredFrame(contentSize: CGSize, currentFrame: CGRect,
                                     decoration: CGSize, minimum: CGSize = minimumContentSize,
                                     visibleFrame: CGRect?) -> CGRect {
        let requested = validated(contentSize) ?? defaultContentSize
        let minWidth = max(minimumContentSize.width, minimum.width) + decoration.width
        let minHeight = max(minimumContentSize.height, minimum.height) + decoration.height
        var width = max(minWidth, requested.width + decoration.width)
        var height = max(minHeight, requested.height + decoration.height)
        var origin = CGPoint(x: currentFrame.minX, y: currentFrame.maxY - height)
        if let visible = visibleFrame, !visible.isEmpty {
            width = max(minWidth, min(width, visible.width))
            height = max(minHeight, min(height, visible.height))
            origin.x = max(visible.minX, min(currentFrame.minX, visible.maxX - width))
            // If the screen is smaller than the minimum, keep the title bar reachable.
            origin.y = min(visible.maxY - height, max(visible.minY, currentFrame.maxY - height))
        }
        return CGRect(origin: origin, size: CGSize(width: width, height: height))
    }
}
