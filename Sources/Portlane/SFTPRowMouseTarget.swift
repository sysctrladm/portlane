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
    let dragPayload: (FileRow) -> SFTPDragPayload?
    let canDrop: ([SFTPDragPayload], [URL], FileRow?) -> Bool
    let drop: ([SFTPDragPayload], [URL], FileRow?) -> Bool
    private static let dragType = NSPasteboard.PasteboardType("ir.rootprompt.portlane.sftp.drag")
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
        table.registerForDraggedTypes([Self.dragType, .fileURL])
        table.setDraggingSourceOperationMask(.copy, forLocal: true)
        table.contextMenuProvider = { [weak coordinator = context.coordinator, weak table] row, point in
            guard let table else { return }; coordinator?.showContextMenu(row, at: point, table: table)
        }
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
        private var menuPopover: NSPopover?
        init(_ parent: SFTPFileTable) { self.parent = parent }
        func update(_ next: SFTPFileTable, table: FileTableView, initial: Bool = false) {
            let reload = initial || parent.entries != next.entries || parent.c.light != next.c.light || parent.c.accent != next.c.accent
            if reload || next.disabled { menuPopover?.close() }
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
            let view = FileSelectionRowView(); view.tint = NSColor(parent.c.selection); view.dropTint = NSColor(parent.c.green); return view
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
        func showContextMenu(_ row: Int, at point: NSPoint, table: FileTableView) {
            guard !parent.disabled, parent.entries.indices.contains(row), LocalVault.shared.unlocked else { return }
            menuPopover?.close()
            let entry = parent.entries[row]
            let actions = parent.menu(entry)
            let selection = table.selectedRowIndexes
            let popover = NSPopover()
            popover.behavior = .transient
            popover.animates = false
            popover.appearance = NSAppearance(named: parent.c.light ? .aqua : .darkAqua)
            let menu = FileContextMenu(actions:actions, c:parent.c, dismiss: { [weak popover] in popover?.close() }) { [weak self, weak table, weak popover] index in
                popover?.close()
                guard let self, let table, LocalVault.shared.unlocked, !self.parent.disabled,
                      self.parent.entries.contains(entry), table.selectedRowIndexes == selection,
                      actions.indices.contains(index), actions[index].1 else {return}
                actions[index].2()
            }
            popover.contentViewController = NSHostingController(rootView: menu)
            popover.contentSize = NSSize(width:156,height:124)
            menuPopover = popover
            popover.show(relativeTo:NSRect(x:point.x,y:point.y,width:1,height:1),of:table,preferredEdge:.maxY)
        }
        func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
            guard !parent.disabled, LocalVault.shared.unlocked, parent.entries.indices.contains(row) else { return nil }
            let selected = tableView.selectedRowIndexes.contains(row) ? tableView.selectedRowIndexes : IndexSet(integer:row)
            guard selected.allSatisfy({ parent.entries.indices.contains($0) && parent.dragPayload(parent.entries[$0]) != nil }),
                  let payload=parent.dragPayload(parent.entries[row]), let data=try? JSONEncoder().encode(payload) else{return nil}
            let item=NSPasteboardItem();item.setData(data,forType:SFTPFileTable.dragType);return item
        }
        private func dropData(_ info:NSDraggingInfo) -> ([SFTPDragPayload],[URL])? {
            let board=info.draggingPasteboard
            if let items=board.pasteboardItems, items.contains(where:{$0.types.contains(SFTPFileTable.dragType)}) {
                guard info.draggingSource is FileTableView else{return nil}
                let payloads=items.compactMap { item -> SFTPDragPayload? in
                    guard let data=item.data(forType:SFTPFileTable.dragType) else{return nil}
                    return try? JSONDecoder().decode(SFTPDragPayload.self,from:data)
                }
                return payloads.count == items.count ? (payloads,[]) : nil
            }
            guard let urls=board.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL],!urls.isEmpty else{return nil}
            return ([],urls)
        }
        private func folder(at row:Int, operation:NSTableView.DropOperation) -> FileRow? {
            guard operation == .on, parent.entries.indices.contains(row) else{return nil}
            let entry=parent.entries[row]
            return entry.directory || entry.symlink ? entry : nil
        }
        func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation operation: NSTableView.DropOperation) -> NSDragOperation {
            guard !parent.disabled, let (payloads,urls)=dropData(info) else{return []}
            let target=folder(at:row,operation:operation)
            guard parent.canDrop(payloads,urls,target) else{return []}
            tableView.setDropRow(target == nil ? -1 : row, dropOperation:.on)
            return .copy
        }
        func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
            guard !parent.disabled, let (payloads,urls)=dropData(info) else{return false}
            return parent.drop(payloads,urls,folder(at:row,operation:dropOperation))
        }
    }
}
private struct FileContextMenu: View {
    let actions: [(String,Bool,()->Void)]
    let c: Chrome
    let dismiss: ()->Void
    let run: (Int)->Void
    var body: some View {
        VStack(spacing:1) {
            ForEach(actions.indices,id:\.self) { index in
                if index == 3 { Rectangle().fill(c.border).frame(height:1).padding(.vertical,2) }
                FileContextMenuRow(title:actions[index].0,enabled:actions[index].1,c:c) { run(index) }
            }
        }.padding(5).frame(width:156).background(c.panel).onExitCommand(perform:dismiss)
    }
}
private struct FileContextMenuRow: View {
    let title:String;let enabled:Bool;let c:Chrome;let action:()->Void
    @State private var hovered=false
    private var glyph:InterfaceGlyph {
        switch title {case "Open":return .folderOpen;case "Rename":return .pencil;case "Delete":return .trash;default:return .arrowUp}
    }
    var body: some View {
        Button(action:action) {
            HStack(spacing:8) {
                PortlaneIcon(glyph:glyph,color:enabled ? (title == "Delete" ? c.red:c.muted):c.muted)
                    .rotationEffect(.degrees(title == "Download" ? 180:0))
                Text(title).font(.system(size:12)).foregroundStyle(title == "Delete" && enabled ? c.red:c.text)
                Spacer(minLength:0)
            }.padding(.horizontal,8).frame(height:26).background(hovered && enabled ? c.selection:Color.clear,in:RoundedRectangle(cornerRadius:4))
                .contentShape(Rectangle()).opacity(enabled ? 1:0.42)
        }.buttonStyle(.plain).disabled(!enabled).onHover{hovered=$0}
    }
}

final class FileTableView: NSTableView {
    var contextMenuProvider: ((Int,NSPoint) -> Void)?
    var onActivate: (() -> Void)?
    override func mouseDown(with event: NSEvent) {
        let hit=row(at:convert(event.locationInWindow,from:nil)), start=ProcessInfo.processInfo.systemUptime
        onActivate?(); super.mouseDown(with:event)
        if hit >= 0 { Diagnostics.shared.record(.uiRowClicked,.debug,code:hit,durationMS:Int((ProcessInfo.processInfo.systemUptime-start)*1000),selectedRow:selectedRow) }
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        guard isEnabled else { return nil }
        guard let hit = selectContextRow(at:convert(event.locationInWindow,from:nil)) else { return nil }
        contextMenuProvider?(hit,convert(event.locationInWindow,from:nil))
        return nil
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
    var dropTint = NSColor.controlAccentColor
    override func drawDraggingDestinationFeedback(in dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect:bounds.insetBy(dx:1,dy:1),xRadius:4,yRadius:4)
        dropTint.withAlphaComponent(0.12).setFill(); path.fill()
        dropTint.setStroke(); path.lineWidth=1;path.stroke()
    }
    override func drawSelection(in dirtyRect: NSRect) {
        guard isSelected else { return }
        tint.setFill(); NSBezierPath(rect:bounds).fill()
    }
}

private final class SelectionTestRows: NSObject, NSTableViewDataSource {
    func numberOfRows(in tableView:NSTableView)->Int { 9 }
    func tableView(_ tableView:NSTableView,objectValueFor tableColumn:NSTableColumn?,row:Int)->Any? { "File \(row)" }
}
