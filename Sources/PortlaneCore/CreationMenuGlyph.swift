import Foundation

/// Semantic names for the bundled Microsoft Codicons outlines.
/// All ordinary symbols share the original 16-point design grid.
/// See Resources/InterfaceIcons-LICENSE.txt for source and attribution.
public enum InterfaceGlyph: String, CaseIterable {
    case terminal, server, folder, folderOpen, folderPlus, plus, sort, sidebar, split, splitDown, settings, serial, file, fileText, fileUp, refresh, reset, arrowUp, external, swap, close, closeCircle, checkCircle, info, eye, eyeOff, pencil, trash, shield, warningShield, lock, unlock, paintbrush, network, keyboard, bug, chevronUp, chevronDown, chevronLeft, chevronRight, check, closePane

    public enum Command: Equatable {
        case move(CGPoint), line(CGPoint), quad(CGPoint, CGPoint)
        case cubic(CGPoint, CGPoint, CGPoint), close
    }
    public static let actionCanvas: CGFloat = 16
    public static let menuCanvas: CGFloat = 16
    public static let disclosureCanvas: CGFloat = 16
    public static let toolbarHitWidth: CGFloat = 28
    public static let labelSpacing: CGFloat = 8
    public var canvas: CGFloat { Self.actionCanvas }
    public var isDisclosure: Bool { [.chevronUp, .chevronDown, .chevronLeft, .chevronRight].contains(self) }
    public var codiconName: String {
        switch self {
        case .terminal: return "terminal"
        case .server: return "server"
        case .folder: return "folder"
        case .folderOpen: return "folder-opened"
        case .folderPlus: return "new-folder"
        case .plus: return "add"
        case .sort: return "sort-precedence"
        case .sidebar: return "layout-sidebar-left"
        case .split: return "split-horizontal"
        case .splitDown: return "split-vertical"
        case .settings: return "gear"
        case .serial: return "circuit-board"
        case .file: return "file"
        case .fileText: return "note"
        case .fileUp: return "go-to-file"
        case .refresh: return "refresh"
        case .reset: return "discard"
        case .arrowUp: return "arrow-up"
        case .external: return "link-external"
        case .swap: return "arrow-swap"
        case .close: return "close"
        case .closeCircle: return "error"
        case .checkCircle: return "pass"
        case .info: return "info"
        case .eye: return "eye"
        case .eyeOff: return "eye-closed"
        case .pencil: return "edit"
        case .trash: return "trash"
        case .shield: return "shield"
        case .warningShield: return "workspace-untrusted"
        case .lock: return "lock"
        case .unlock: return "unlock"
        case .paintbrush: return "paintcan"
        case .network: return "type-hierarchy"
        case .keyboard: return "record-keys"
        case .bug: return "bug"
        case .chevronUp: return "chevron-up"
        case .chevronDown: return "chevron-down"
        case .chevronLeft: return "chevron-left"
        case .chevronRight: return "chevron-right"
        case .check: return "check"
        case .closePane: return "close-all"
        }
    }
}
