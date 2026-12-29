import Foundation

/// Semantic names for the original Lucide SVG artwork.
/// All ordinary symbols use the original 24-unit design grid in a 16-point slot.
/// See Resources/InterfaceIcons-LICENSE.txt for source and attribution.
public enum InterfaceGlyph: String, CaseIterable {
    case terminal, server, folder, folderOpen, folderPlus, plus, sort, sidebar, split, splitDown, settings, serial, file, fileText, fileUp, download, refresh, reset, arrowUp, external, swap, close, closeCircle, checkCircle, info, eye, eyeOff, pencil, trash, shield, warningShield, lock, sshKey, unlock, paintbrush, network, keyboard, bug, chevronUp, chevronDown, chevronLeft, chevronRight, check, closePane

    public enum Command: Equatable {
        case move(CGPoint), line(CGPoint), quad(CGPoint, CGPoint)
        case cubic(CGPoint, CGPoint, CGPoint), close
    }
    public static let sourceCanvas: CGFloat = 24
    public static let sourceStrokeWidth: CGFloat = 2
    public static let actionCanvas: CGFloat = 16
    public static let menuCanvas: CGFloat = 16
    public static let disclosureCanvas: CGFloat = 16
    public static let toolbarHitWidth: CGFloat = 28
    public static let controlInset: CGFloat = (toolbarHitWidth - actionCanvas) / 2
    public static let controlSize = CGSize(width: toolbarHitWidth, height: toolbarHitWidth)
    /// A solid status dot has a one-point optical inset in the shared canvas.
    public static let statusDiameter: CGFloat = actionCanvas - 2
    /// A passive connection indicator is intentionally smaller than toolbar artwork.
    public static let connectionStatusDiameter: CGFloat = 6
    public static let labelSpacing: CGFloat = 8
    public var canvas: CGFloat { Self.actionCanvas }
    public var isDisclosure: Bool { [.chevronUp, .chevronDown, .chevronLeft, .chevronRight].contains(self) }
    public var lucideName: String {
        switch self {
        case .terminal: return "square-terminal"
        case .server: return "server"
        case .folder: return "folder"
        case .folderOpen: return "folder-open"
        case .folderPlus: return "folder-plus"
        case .plus: return "plus"
        case .sort: return "arrow-down-up"
        case .sidebar: return "panel-left"
        case .split: return "columns-2"
        case .splitDown: return "rows-2"
        case .settings: return "settings"
        case .serial: return "circuit-board"
        case .file: return "file"
        case .fileText: return "file-text"
        case .fileUp: return "file-up"
        case .download: return "download"
        case .refresh: return "refresh-cw"
        case .reset: return "rotate-ccw"
        case .arrowUp: return "arrow-up"
        case .external: return "external-link"
        case .swap: return "arrow-left-right"
        case .close: return "x"
        case .closeCircle: return "circle-x"
        case .checkCircle: return "circle-check"
        case .info: return "info"
        case .eye: return "eye"
        case .eyeOff: return "eye-off"
        case .pencil: return "pencil"
        case .trash: return "trash-2"
        case .shield: return "shield"
        case .warningShield: return "shield-alert"
        case .lock: return "lock"
        case .sshKey: return "key-square"
        case .unlock: return "lock-open"
        case .paintbrush: return "paintbrush"
        case .network: return "network"
        case .keyboard: return "keyboard"
        case .bug: return "bug"
        case .chevronUp: return "chevron-up"
        case .chevronDown: return "chevron-down"
        case .chevronLeft: return "chevron-left"
        case .chevronRight: return "chevron-right"
        case .check: return "check"
        case .closePane: return "square-x"
        }
    }
}
