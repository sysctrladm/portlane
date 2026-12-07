import SwiftUI
import AppKit
import CoreText
import SwiftTerm
import PortlaneCore

func nativeColor(_ hex:String)->NSColor {let n=UInt32(hex,radix:16) ?? 0;return NSColor(srgbRed:CGFloat((n>>16)&255)/255,green:CGFloat((n>>8)&255)/255,blue:CGFloat(n&255)/255,alpha:1)}
func uiColor(_ hex:String)->SwiftUI.Color {SwiftUI.Color(nsColor:nativeColor(hex))}
struct PortlaneButtonStyle:ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration:Configuration)->some View {
        configuration.label.font(.system(size:12,weight:.medium)).lineLimit(1).padding(.horizontal,10).frame(height:28)
            .background(SwiftUI.Color.primary.opacity(configuration.isPressed ? 0.18:0.065),in:RoundedRectangle(cornerRadius:5))
            .overlay(RoundedRectangle(cornerRadius:5).strokeBorder(SwiftUI.Color.primary.opacity(0.13),lineWidth:1)).opacity(enabled ? 1:0.42)
    }
}
enum AppAppearance {
    static let accents=[("Portlane Mint","54DFBB"),("Emerald","34C759"),("Ocean Blue","64A8F5"),("Lavender","B4A0E5"),("Amber","E5B567"),("Silver","C0C0C0")]
    static let icons=[("Command Key","AppIcon"),("Graphite Pro","GraphitePro"),("Workspace","WorkspaceIcon"),("Silver & Mint","SilverMint"),("Original","OriginalIcon")]
    static func applyIcon(_ name:String){guard let file=icons.first(where:{$0.0==name})?.1,let url=Bundle.main.url(forResource:file,withExtension:"png"),let image=NSImage(contentsOf:url) else{NSApplication.shared.applicationIconImage=nil;return};NSApplication.shared.applicationIconImage=image}
    static func registerFonts() {guard let root=Bundle.main.resourceURL?.appendingPathComponent("Fonts"),let files=try? FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:nil) else{return};for file in files where file.pathExtension.lowercased()=="ttf" {_ = CTFontManagerRegisterFontsForURL(file as CFURL,.process,nil)}}
    static var fonts:[String]{let installed=NSFontManager.shared.availableFonts.filter{NSFont(name:$0,size:14)?.isFixedPitch == true};return Array(Set(["Menlo","Monaco","System Monospaced"]+installed)).sorted()}
    static func palette(host:PortlaneCore.Host?=nil)->TerminalPalette {
        let d=UserDefaults.standard;let name=host?.terminalTheme ?? d.string(forKey:"terminalTheme") ?? "Follow Interface"
        if name=="Custom" {let bg=d.string(forKey:"customTerminalBackground") ?? "111111";let fg=d.string(forKey:"customTerminalForeground") ?? "D4D4D4";let raw=d.string(forKey:"customTerminalANSI") ?? TerminalPalette.all[0].ansi.joined(separator:" ");let entries=raw.split(whereSeparator:\.isWhitespace).map(String.init);if TerminalPalette.valid(bg),TerminalPalette.valid(fg),entries.count==16,entries.allSatisfy(TerminalPalette.valid){return TerminalPalette("Custom",bg,fg,entries.joined(separator:" "))}}
        return TerminalPalette.all.first{$0.name==name} ?? TerminalPalette.all[d.bool(forKey:"lightTheme") ? 1:0]
    }
    static func font(host:PortlaneCore.Host?=nil)->NSFont {let d=UserDefaults.standard;let size=CGFloat(host?.terminalFontSize ?? (d.object(forKey:"fontSize") as? Double) ?? 14);let name=host?.terminalFont ?? d.string(forKey:"terminalFont") ?? "Menlo";return NSFont(name:name,size:size) ?? .monospacedSystemFont(ofSize:size,weight:.regular)}
    static func apply(to terminal:LocalProcessTerminalView,host:PortlaneCore.Host?){let palette=palette(host:host);terminal.font=font(host:host);terminal.nativeBackgroundColor=nativeColor(palette.background);terminal.nativeForegroundColor=nativeColor(palette.foreground);terminal.caretColor=nativeColor(palette.foreground);terminal.layer?.backgroundColor=terminal.nativeBackgroundColor.cgColor
        // SwiftTerm accepts xterm OSC 4 palette changes through its display input.
        for (i,color) in palette.ansi.enumerated(){terminal.feed(text:"\u{1B}]4;\(i);#\(color)\u{07}")};terminal.needsDisplay=true
    }
}
struct TerminalPreferences:View {
    @AppStorage("fontSize") private var size=14.0
    @AppStorage("terminalFont") private var font="Menlo"
    @AppStorage("terminalTheme") private var theme="Follow Interface"
    @AppStorage("customTerminalBackground") private var bg="111111"
    @AppStorage("customTerminalForeground") private var fg="D4D4D4"
    @AppStorage("customTerminalANSI") private var ansi=TerminalPalette.all[0].ansi.joined(separator:" ")
    var body:some View {
        VStack(alignment:.leading,spacing:14){Picker("Font",selection:$font){ForEach(AppAppearance.fonts,id:\.self){Text($0).tag($0)}};HStack{Text("Size");Slider(value:$size,in:10...24,step:1);Text("\(Int(size)) pt").monospacedDigit()};Picker("Terminal theme",selection:$theme){Text("Follow Interface").tag("Follow Interface");ForEach(TerminalPalette.all){Text($0.name).tag($0.name)};Text("Custom").tag("Custom")};if theme=="Custom"{TextField("Background (RRGGBB)",text:$bg);TextField("Foreground (RRGGBB)",text:$fg);TextField("16 ANSI hex colors, space separated",text:$ansi);Text("Enter six-digit hex values without #. Invalid values use the default palette.").font(.caption).foregroundStyle(.secondary)};let p=AppAppearance.palette();VStack(alignment:.leading,spacing:8){Text("admin@core-01:~$ ls -lah").foregroundStyle(uiColor(p.ansi[2]));Text("drwxr-xr-x   configs/").foregroundStyle(uiColor(p.ansi[4]));Text("-rw-r--r--   backup.tar.gz").foregroundStyle(uiColor(p.foreground));Text("admin@core-01:~$ ▋").foregroundStyle(uiColor(p.foreground));HStack(spacing:3){ForEach(Array(p.ansi.enumerated()),id:\.offset){entry in RoundedRectangle(cornerRadius:2).fill(uiColor(entry.element)).frame(height:13)}}}.font(Font.custom(AppAppearance.font().fontName,size:size)).padding(14).frame(maxWidth:.infinity,alignment:.leading).background(uiColor(p.background),in:RoundedRectangle(cornerRadius:6));Button("Reset Terminal Appearance"){font="Menlo";size=14;theme="Follow Interface"};Text("Choose an installed or bundled fixed-pitch font. JetBrains Mono and Fira Code are bundled when the build can verify their upstream archives.").font(.caption).foregroundStyle(.secondary)}
    }
}
struct QuickConnectView:View {
    @ObservedObject var state:AppState;@Environment(\.dismiss) private var dismiss;@State private var input="";@State private var save=false;@State private var message:String?;@FocusState private var focus:Bool
    var body:some View{VStack(alignment:.leading,spacing:14){Label("Quick Connect",systemImage:"terminal").font(.title2.weight(.semibold));TextField("ssh admin@server.example.com -p 22",text:$input).font(.system(.body,design:.monospaced)).textFieldStyle(.roundedBorder).focused($focus).onSubmit(connect);Toggle("Save to workspace",isOn:$save);if let message{Text(message).font(.caption).foregroundStyle(.red)};Text("Only SSH destination and port are accepted. Authentication is handled by OpenSSH.").font(.caption).foregroundStyle(.secondary);HStack{Spacer();Button("Cancel"){dismiss()}.keyboardShortcut(.cancelAction);Button("Connect",action:connect).keyboardShortcut(.defaultAction).disabled(input.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)}}.padding(22).frame(width:480).buttonStyle(PortlaneButtonStyle()).onAppear{focus=true}}
    private func connect(){do{let host=try QuickConnect.parse(input);if save{try state.save(host)};state.open(host);dismiss()}catch{message=error.localizedDescription}}
}
