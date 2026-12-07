import AppKit
import SwiftTerm

final class SecureTerminalView: LocalProcessTerminalView {
    override func paste(_ sender:Any) {
        let board=NSPasteboard.general
        let stamp=board.changeCount
        let confirm=UserDefaults.standard.object(forKey:"confirmMultilinePaste") as? Bool ?? true
        if confirm,let text=board.string(forType:.string),text.contains(where:{$0.isNewline}) {
            let alert=NSAlert()
            alert.messageText="Paste multiple lines?"
            alert.informativeText="Pasting line breaks into a terminal may immediately execute commands. Continue only if you trust the clipboard contents."
            alert.addButton(withTitle:"Cancel")
            alert.addButton(withTitle:"Paste")
            guard alert.runModal() == .alertSecondButtonReturn,board.changeCount==stamp,process.running else {return}
        }
        super.paste(sender)
    }
}
