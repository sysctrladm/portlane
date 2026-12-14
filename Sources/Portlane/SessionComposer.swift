import SwiftUI
import AppKit
import PortlaneCore

// A native plain-text editor keeps selection and undo local to each editor.
struct SessionComposer: View {
    @ObservedObject var session: Session
    @ObservedObject var draftStore: ComposerDraft
    let c: Chrome
    let height: Double
    let run: (String) -> Void
    let insert: (String) -> Void
    let save: () -> Void
    @State private var selection = ""
    private var draft: String { draftStore.text }
    var body: some View {
        VStack(spacing: 0) {
            ComposerTextEditor(text: $draftStore.text, selection: $selection, light: c.light,
                run: run, runSelection: run, insert: insert, save: save)
                .frame(height: height).padding(.horizontal, WorkspaceToolbarLayout.toolbarInset).background(c.terminal)
            HStack {
                Text(session.footerIdentity).lineLimit(1)
                Spacer()
                Text("\(draft.isEmpty ? 0 : draft.components(separatedBy: .newlines).count) lines · UTF-8")
            }.font(.caption).foregroundStyle(c.muted).padding(.horizontal, WorkspaceToolbarLayout.contentInset).padding(.vertical, 4)
            HStack(spacing: WorkspaceToolbarLayout.labelGap) {
                Button("Save as Snippet", action: save).disabled(draft.isEmpty)
                Button("Clear") { session.composerDraft = ""; selection = "" }.disabled(draft.isEmpty)
                Button("Copy") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(selection.isEmpty ? draft : selection, forType: .string) }.disabled(draft.isEmpty)
                Spacer(minLength: 0)
                Button("Insert") { insert(selection.isEmpty ? draft : selection) }
                    .disabled(!session.composerReady || ComposerPolicy.payload(selection.isEmpty ? draft : selection, execute: false) == nil)
                    .help("Insert one line without pressing Return (⌘⌥Return in editor)")
                Menu("Run") {
                    Button("Run All") { run(draft) }.disabled(ComposerPolicy.payload(draft, execute: true) == nil)
                    Button("Run Selection") { run(selection) }.disabled(ComposerPolicy.payload(selection, execute: true) == nil)
                }.menuStyle(.borderlessButton).fixedSize().disabled(!session.composerReady || draft.isEmpty)
            }.controlSize(.small).padding(WorkspaceToolbarLayout.toolbarInset)
        }
    }
}

private final class ComposerNativeTextView: NSTextView {
    var onRun: ((String) -> Void)?
    var onRunSelection: ((String) -> Void)?
    var onInsert: ((String) -> Void)?
    var onSave: (() -> Void)?
    // Draw logical line numbers only for visible layout fragments; wrapped
    // continuations deliberately do not receive new numbers.
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let layout = layoutManager, let container = textContainer else {return}
        let source = string as NSString
        let origin = textContainerOrigin
        let visible = visibleRect.offsetBy(dx: -origin.x, dy: -origin.y)
        let glyphs = layout.glyphRange(forBoundingRect: visible, in: container)
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular), .foregroundColor: NSColor.secondaryLabelColor]
        var lineStart = 0, number = 1
        func drawNumber(_ y: CGFloat) {
            let label = String(number) as NSString
            let width = label.size(withAttributes: attrs).width
            label.draw(at: NSPoint(x: max(2, origin.x - width - 8), y: y + 1), withAttributes: attrs)
        }
        if source.length > 0 && glyphs.length > 0 {
            layout.enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, range, _ in
                let index = layout.characterIndexForGlyph(at: range.location)
                while lineStart < source.length {
                    let end = NSMaxRange(source.lineRange(for: NSRange(location: lineStart, length: 0)))
                    guard end > lineStart, end <= index else {break}
                    lineStart=end;number += 1
                }
                if index == lineStart {drawNumber(rect.minY + origin.y)}
            }
        }
        if source.length == 0 {drawNumber(origin.y)}
        else if string.hasSuffix("\n") || string.hasSuffix("\r") {
            let extra = layout.extraLineFragmentRect
            if !extra.isEmpty && extra.offsetBy(dx: origin.x, dy: origin.y).intersects(visibleRect) {
                while lineStart < source.length {
                    let end = NSMaxRange(source.lineRange(for: NSRange(location: lineStart, length: 0)))
                    guard end > lineStart else {break};lineStart=end;number += 1
                }
                drawNumber(extra.minY + origin.y)
            }
        }
    }
    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if event.keyCode == 36 || event.keyCode == 76 {
            if flags == .command { if !event.isARepeat { onRun?(string) }; return }
            if flags == [.command, .shift] { if !event.isARepeat { if let range = Range(selectedRange(), in: string), !range.isEmpty { onRunSelection?(String(string[range])) } }; return }
            if flags == [.command, .option] { if !event.isARepeat { onInsert?(Range(selectedRange(), in: string).map { $0.isEmpty ? string : String(string[$0]) } ?? "") }; return }
        }
        super.keyDown(with: event)
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command,
           event.charactersIgnoringModifiers?.lowercased() == "s",
           window?.firstResponder === self,
           !ShortcutAction.allCases.contains(where: { ShortcutPreferences(stored: UserDefaults.standard.string(forKey: ShortcutPreferences.storageKey) ?? "{}").binding(for: $0) == ShortcutBinding(key: "s") }) {
            if !event.isARepeat { onSave?() }; return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

private struct ComposerTextEditor: NSViewRepresentable {
    @Binding var text: String
    @Binding var selection: String
    let light: Bool
    let run: (String) -> Void
    let runSelection: (String) -> Void
    let insert: (String) -> Void
    let save: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true; scroll.drawsBackground = false
        let editor = ComposerNativeTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 150))
        editor.isRichText = false; editor.importsGraphics = false; editor.allowsUndo = true
        editor.isAutomaticQuoteSubstitutionEnabled = false; editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false; editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false; editor.isAutomaticLinkDetectionEnabled = false
        editor.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        editor.textContainerInset = NSSize(width: 38, height: 6)
        editor.drawsBackground = false; editor.isVerticallyResizable = true; editor.isHorizontallyResizable = false
        editor.autoresizingMask = [.width]; editor.textContainer?.widthTracksTextView = true
        editor.textContainer?.containerSize = NSSize(width: 400, height: CGFloat.greatestFiniteMagnitude)
        editor.setAccessibilityLabel("Composer Commands")
        editor.string = text; editor.delegate = context.coordinator; scroll.documentView = editor
        context.coordinator.refresh(editor, light: light)
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let editor = scroll.documentView as? ComposerNativeTextView else { return }
        editor.onRun = run; editor.onRunSelection = runSelection; editor.onInsert = insert; editor.onSave = save
        if editor.string != text {
            editor.string = text; editor.setSelectedRange(NSRange(location: 0, length: 0)); editor.undoManager?.removeAllActions()
            context.coordinator.refresh(editor, light: light)
        } else if context.coordinator.previousLight != light { context.coordinator.refresh(editor, light: light) }
    }
    static func dismantleNSView(_ scroll: NSScrollView, coordinator: Coordinator) {
        guard let editor = scroll.documentView as? ComposerNativeTextView else {return}
        editor.delegate = nil; editor.undoManager?.removeAllActions(); editor.string = ""
        editor.onRun=nil;editor.onRunSelection=nil;editor.onInsert=nil;editor.onSave=nil
    }
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ComposerTextEditor
        var previousLight: Bool?
        private static let tokens = try? NSRegularExpression(pattern: #"(?m)^[ \t]*#[^\r\n]*|\b(?:if|then|else|fi|for|in|do|done|while|case|esac|function|export|sudo)\b|\$\{[^}\r\n]*\}|\$[A-Za-z_][A-Za-z_0-9]*"#)
        init(_ parent: ComposerTextEditor) { self.parent = parent }
        func textView(_ textView: NSTextView, shouldChangeTextIn affectedCharRange: NSRange, replacementString: String?) -> Bool {
            guard LocalVault.shared.unlocked else {return false}
            guard let replacementString else {return true}
            guard let range = Range(affectedCharRange, in: textView.string) else {return false}
            return textView.string.replacingCharacters(in: range, with: replacementString).utf8.count <= ComposerPolicy.maximumBytes
        }
        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView, LocalVault.shared.unlocked else {return}
            parent.text = editor.string; refresh(editor, light: parent.light); updateSelection(editor)
        }
        func textViewDidChangeSelection(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView else {return}
            updateSelection(editor)
        }
        private func updateSelection(_ editor: NSTextView) {
            let source = editor.string
            let value = Range(editor.selectedRange(), in: source).map { String(source[$0]) } ?? ""
            // AppKit can send selection notifications during SwiftUI updates.
            DispatchQueue.main.async { [weak self, weak editor] in
                guard let self, let editor, editor.window != nil, LocalVault.shared.unlocked,
                      editor.string == source else {return}
                let current = Range(editor.selectedRange(), in: source).map { String(source[$0]) } ?? ""
                if current == value, self.parent.selection != value {self.parent.selection=value}
            }
        }
        func refresh(_ editor: NSTextView, light: Bool) {
            if previousLight != light {
                editor.textColor = light ? .textColor : NSColor(white: 0.86, alpha: 1)
                editor.insertionPointColor = editor.textColor ?? .textColor
                previousLight=light
            }
            editor.needsDisplay=true
            guard let layout=editor.layoutManager else {return}
            let source=editor.string, all=NSRange(location: 0, length: (source as NSString).length)
            guard all.length > 0 else {return}
            layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: all)
            // Bound work; large drafts remain plain text rather than blocking typing.
            guard all.length <= 32768 else {return}
            Self.tokens?.enumerateMatches(in: source, range: all) { match, _, _ in
                guard let match else {return}
                let token = (source as NSString).substring(with: match.range).trimmingCharacters(in: .whitespaces)
                let color: NSColor = token.hasPrefix("#") ? .secondaryLabelColor : (light ? .systemBlue : NSColor(red:0.51,green:0.71,blue:0.93,alpha:1))
                layout.addTemporaryAttribute(.foregroundColor, value: color, forCharacterRange: match.range)
            }
        }
    }
}
