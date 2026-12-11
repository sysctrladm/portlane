import AppKit
import SwiftUI
import PortlaneCore

// Native table hit testing replaces the window-wide mouse monitor.
struct SFTPFileTable: NSViewRepresentable {
    let entries: [FileRow]
    let selection: Set<String>
    let disabled: Bool
    let c: Chrome
    let activate: () -> Void
    let select: (Set<String>) -> Void
    let open: (FileRow) -> Void
    let menu: (FileRow) -> [(String, Bool, () -> Void)]
    let dragPayload: (FileRow) -> String
    let canDrop: (String) -> Bool
    let drop: (String) -> Bool
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        let table = FileTableView()
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("file"))
        column.resizingMask = .autoresizingMask
        column.minWidth = 0
        table.addTableColumn(column)
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.headerView = nil
        table.rowHeight = WorkspaceToolbarLayout.fileRowHeight
        table.usesAutomaticRowHeights = false
        table.style = .plain
        table.intercellSpacing = .zero
        table.allowsMultipleSelection = true
        table.allowsEmptySelection = true
        table.selectionHighlightStyle = .regular
        table.delegate = context.coordinator
        table.dataSource = context.coordinator
        table.target = context.coordinator
        table.doubleAction = #selector(Coordinator.doubleClick(_:))
        table.registerForDraggedTypes([.string])
        table.setDraggingSourceOperationMask(.copy, forLocal: true)
        table.contextMenuProvider = { [weak coordinator = context.coordinator] row in coordinator?.contextMenu(row) }
        table.onActivate = { [weak coordinator = context.coordinator] in coordinator?.parent.activate() }
        scroll.documentView = table
        table.autoresizingMask = [.width]
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        context.coordinator.update(self, table: table, initial: true)
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let table = scroll.documentView as? FileTableView else { return }
        context.coordinator.update(self, table: table)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSScrollView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 220, height: proposal.height ?? 160)
    }
    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        var parent: SFTPFileTable
        private var updating = false
        init(_ parent: SFTPFileTable) { self.parent = parent }
        func update(_ next: SFTPFileTable, table: FileTableView, initial: Bool = false) {
            let reload = initial || parent.entries != next.entries || parent.c.light != next.c.light || parent.c.accent != next.c.accent
            parent = next
            updating = true
            defer { updating = false }
            table.isEnabled = !next.disabled
            table.backgroundColor = NSColor(next.c.terminal)
            if reload { table.reloadData() }
            let indexes = IndexSet(next.entries.indices.filter { next.selection.contains(next.entries[$0].id) })
            if table.selectedRowIndexes != indexes { table.selectRowIndexes(indexes, byExtendingSelection: false) }
        }
        func numberOfRows(in tableView: NSTableView) -> Int { parent.entries.count }
        func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { !parent.disabled }
        func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
            let view = FileSelectionRowView(); view.tint = NSColor(parent.c.selection); return view
        }
        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            guard parent.entries.indices.contains(row) else { return nil }
            let item = parent.entries[row]
            let cell = FileDisplayCell()
            let host = NSHostingView(rootView: HStack(spacing:WorkspaceToolbarLayout.actionGap) {
                HStack(spacing:WorkspaceToolbarLayout.labelGap) {
                    PortlaneIcon(glyph:item.symbol,color:item.directory ? parent.c.sage:parent.c.muted)
                    Text(item.name).foregroundStyle(parent.c.text).lineLimit(1)
                }
                Spacer(minLength:0)
                Text(item.sizeText).foregroundStyle(parent.c.muted).frame(width:WorkspaceToolbarLayout.fileSizeColumnWidth,alignment:.trailing)
                Text(item.modified?.formatted(date:.abbreviated,time:.omitted) ?? "—").foregroundStyle(parent.c.muted).lineLimit(1).frame(width:WorkspaceToolbarLayout.fileModifiedColumnWidth,alignment:.trailing)
            }.font(.system(size:11)).padding(.horizontal,WorkspaceToolbarLayout.contentInset).frame(height:WorkspaceToolbarLayout.fileRowHeight))
            host.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(host)
            NSLayoutConstraint.activate([host.leadingAnchor.constraint(equalTo:cell.leadingAnchor),host.trailingAnchor.constraint(equalTo:cell.trailingAnchor),host.topAnchor.constraint(equalTo:cell.topAnchor),host.bottomAnchor.constraint(equalTo:cell.bottomAnchor)])
            cell.toolTip = "Permissions: \(item.permissionText) · \(item.sizeText) · \(item.modified?.formatted() ?? "Unknown date")"
            cell.setAccessibilityLabel(item.name)
            return cell
        }
        func tableViewSelectionDidChange(_ notification: Notification) {
            guard !updating, !parent.disabled, let table = notification.object as? NSTableView else { return }
            let ids = Set(table.selectedRowIndexes.compactMap { parent.entries.indices.contains($0) ? parent.entries[$0].id : nil })
            parent.select(ids)
            Diagnostics.shared.record(.uiSelectionChanged,.debug,code:table.selectedRowIndexes.count,selectedRow:table.selectedRow)
        }
        @objc func doubleClick(_ sender: NSTableView) {
            guard !parent.disabled, parent.entries.indices.contains(sender.clickedRow) else { return }
            parent.open(parent.entries[sender.clickedRow])
        }
        func contextMenu(_ row: Int) -> NSMenu? {
            guard !parent.disabled, parent.entries.indices.contains(row) else { return nil }
            let result = NSMenu(); result.autoenablesItems = false
            for (title, enabled, action) in parent.menu(parent.entries[row]) {
                let item = NSMenuItem(title:title,action:#selector(runMenu(_:)),keyEquivalent:"")
                item.target = self; item.isEnabled = enabled; item.representedObject = MenuAction(parent.entries[row].id, action)
                result.addItem(item)
            }
            return result
        }
        @objc private func runMenu(_ item: NSMenuItem) {
            guard !parent.disabled, let action=item.representedObject as? MenuAction, parent.entries.contains(where:{$0.id == action.id}) else{return}
            action.run()
        }
        func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
            guard !parent.disabled, parent.entries.indices.contains(row) else { return nil }
            // Preserve the original single-file drag action, even after a multi-selection.
            if tableView.selectedRowIndexes.count > 1 && row != tableView.clickedRow { return nil }
            let item = NSPasteboardItem(); item.setString(parent.dragPayload(parent.entries[row]), forType:.string); return item
        }
        func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation operation: NSTableView.DropOperation) -> NSDragOperation {
            guard info.draggingPasteboard.pasteboardItems?.count == 1, let text = info.draggingPasteboard.string(forType:.string), parent.canDrop(text) else { return [] }
            tableView.setDropRow(-1, dropOperation:.on); return .copy
        }
        func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
            guard info.draggingPasteboard.pasteboardItems?.count == 1, let text = info.draggingPasteboard.string(forType:.string) else { return false }
            return parent.drop(text)
        }
    }
}
private final class MenuAction: NSObject {
    let id: String
    let run: () -> Void
    init(_ id: String, _ run: @escaping () -> Void) { self.id=id; self.run = run }
}
final class FileTableView: NSTableView {
    var contextMenuProvider: ((Int) -> NSMenu?)?
    var onActivate: (() -> Void)?
    override func mouseDown(with event: NSEvent) {
        let hit=row(at:convert(event.locationInWindow,from:nil)), start=ProcessInfo.processInfo.systemUptime
        onActivate?(); super.mouseDown(with:event)
        if hit >= 0 { Diagnostics.shared.record(.uiRowClicked,.debug,code:hit,durationMS:Int((ProcessInfo.processInfo.systemUptime-start)*1000),selectedRow:selectedRow) }
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        guard isEnabled else { return nil }
        guard let hit = selectContextRow(at:convert(event.locationInWindow,from:nil)) else { return nil }
        return contextMenuProvider?(hit)
    }
    // Shared by real contextual events and the macOS geometry regression check.
    func selectContextRow(at point: NSPoint) -> Int? {
        guard isEnabled else { return nil }
        let hit = row(at:point)
        guard hit >= 0, hit < numberOfRows else { return nil }
        onActivate?()
        if !selectedRowIndexes.contains(hit) { selectRowIndexes(IndexSet(integer:hit),byExtendingSelection:false) }
        if window != nil {
            Diagnostics.shared.record(.uiContextRow,.debug,code:hit,selectedRow:selectedRow)
            if !selectedRowIndexes.contains(hit) { Diagnostics.shared.record(.uiSelectionMismatch,.warning,code:hit,selectedRow:selectedRow) }
        }
        return hit
    }
    @MainActor static func selectionSelfTest() throws {
        _ = NSApplication.shared
        let source = SelectionTestRows()
        let scroll = NSScrollView(frame:NSRect(x:0,y:0,width:350,height:81))
        let table = FileTableView(frame:NSRect(x:0,y:0,width:350,height:243))
        let column = NSTableColumn(identifier:NSUserInterfaceItemIdentifier("test"))
        column.width = 350; table.addTableColumn(column); table.headerView=nil
        table.rowHeight=WorkspaceToolbarLayout.fileRowHeight; table.intercellSpacing = .zero; table.allowsMultipleSelection=true
        table.dataSource=source; scroll.documentView=table; table.reloadData()
        table.layoutSubtreeIfNeeded()
        func point(_ row:Int)->NSPoint { let rect=table.rect(ofRow:row); return NSPoint(x:rect.midX,y:rect.midY) }
        func check(_ condition:Bool) throws {
            if !condition { throw NSError(domain:"Portlane native file selection",code:1,userInfo:[NSLocalizedDescriptionKey:"Native file table row mapping or contextual selection failed."]) }
        }
        for row in [0,5,8,2] {
            try check(table.selectContextRow(at:point(row)) == row && table.selectedRowIndexes == IndexSet(integer:row))
        }
        table.selectRowIndexes(IndexSet([1,4]),byExtendingSelection:false)
        try check(table.selectContextRow(at:point(4)) == 4 && table.selectedRowIndexes == IndexSet([1,4]))
        scroll.contentView.scroll(to:NSPoint(x:0,y:table.rect(ofRow:5).minY))
        let clipPoint=scroll.contentView.convert(point(5),from:table)
        try check(table.selectContextRow(at:table.convert(clipPoint,from:scroll.contentView)) == 5 && table.selectedRowIndexes == IndexSet(integer:5))
        print("Native file table geometry and contextual selection self-test passed.")
    }

}
private final class FileDisplayCell: NSTableCellView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
private final class FileSelectionRowView: NSTableRowView {
    var tint = NSColor.clear
    override func drawSelection(in dirtyRect: NSRect) {
        guard isSelected else { return }
        tint.setFill(); NSBezierPath(rect:bounds).fill()
    }
}

private final class SelectionTestRows: NSObject, NSTableViewDataSource {
    func numberOfRows(in tableView:NSTableView)->Int { 9 }
    func tableView(_ tableView:NSTableView,objectValueFor tableColumn:NSTableColumn?,row:Int)->Any? { "File \(row)" }
}
