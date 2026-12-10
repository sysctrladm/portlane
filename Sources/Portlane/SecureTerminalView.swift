import AppKit
import SwiftTerm

final class SecureTerminalView: LocalProcessTerminalView {
    override func paste(_ sender:Any) {
        guard LocalVault.shared.unlocked else {return}
        let board=NSPasteboard.general
        let stamp=board.changeCount
        let confirm=UserDefaults.standard.object(forKey:"confirmMultilinePaste") as? Bool ?? true
        if confirm,let text=board.string(forType:.string),text.contains(where:{$0.isNewline}) {
            guard MainActor.assumeIsolated({ PortlaneModal.confirm(title:"Paste Multiple Lines?",
                message:"Pasting line breaks into a terminal may immediately execute commands. Continue only if you trust the clipboard contents.",
                action:"Paste",destructive:true) }),board.changeCount==stamp,process.running else {return}
        }
        super.paste(sender)
    }
}
