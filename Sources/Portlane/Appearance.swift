import SwiftUI
import AppKit
import CoreText
import SwiftTerm
import PortlaneCore

func nativeColor(_ hex:String)->NSColor {let n=UInt32(hex,radix:16) ?? 0;return NSColor(srgbRed:CGFloat((n>>16)&255)/255,green:CGFloat((n>>8)&255)/255,blue:CGFloat(n&255)/255,alpha:1)}
func uiColor(_ hex:String)->SwiftUI.Color {SwiftUI.Color(nsColor:nativeColor(hex))}
struct PortlaneButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @AppStorage(InterfaceThemePreference.key) private var light = InterfaceThemePreference.defaultLight
    var height: CGFloat = 28
    var minWidth: CGFloat? = nil
    var accent: SwiftUI.Color? = nil
    var cornerRadius: CGFloat = 5
    init(height: CGFloat = 28, minWidth: CGFloat? = nil, accent: SwiftUI.Color? = nil, cornerRadius: CGFloat = 5) {
        self.height = height; self.minWidth = minWidth; self.accent = accent; self.cornerRadius = cornerRadius
    }
    func makeBody(configuration: Configuration) -> some View {
        let palette = InterfacePalette(light: light)
        let ink = palette.gray(palette.neutralInk)
        return configuration.label.font(.system(size: 12, weight: .medium)).lineLimit(1)
            .padding(.horizontal, 10).frame(minWidth: minWidth).frame(height: height)
            .modifier(PortlaneActionForeground(accent: accent, disabledDark: !enabled && !light))
            .background(!enabled && !light ? (accent.map { $0.opacity(InterfacePalette.disabledDarkAccentOpacity) } ?? palette.gray(InterfacePalette.disabledDarkButtonFill)) : (accent?.opacity(configuration.isPressed ? 0.78 : 1) ?? ink.opacity(configuration.isPressed ? 0.18 : InterfacePalette.buttonFillOpacity)), in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(ink.opacity(InterfacePalette.buttonBorderOpacity), lineWidth: 1))
            .opacity(enabled || !light ? 1 : 0.42)
    }
}
private struct PortlanePrimaryAction: ViewModifier {
    @AppStorage("accentColor") private var accent = "54DFBB"
    let minWidth: CGFloat?
    let destructive: Bool
    let height: CGFloat
    let cornerRadius: CGFloat
    func body(content: Content) -> some View {
        let hex = AppAppearance.accents.contains { $0.1 == accent } ? accent : "54DFBB"
        content.buttonStyle(PortlaneButtonStyle(height: height, minWidth: minWidth,
            accent: uiColor(destructive ? PortlaneDialogMetrics.destructiveHex : hex), cornerRadius: cornerRadius))
    }
}
extension View {
    func portlanePrimaryAction(minWidth: CGFloat? = nil, destructive: Bool = false, height: CGFloat = FormMetrics.height, cornerRadius: CGFloat = 5) -> some View {
        modifier(PortlanePrimaryAction(minWidth: minWidth, destructive: destructive, height: height, cornerRadius: cornerRadius))
    }
}
private struct PortlaneActionForeground: ViewModifier {
    let accent: SwiftUI.Color?
    let disabledDark: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if disabledDark { content.foregroundStyle(InterfacePalette(light:false).gray(InterfacePalette.disabledDarkButtonText)) }
        else if accent != nil { content.foregroundStyle(SwiftUI.Color.black.opacity(0.88)) }
        else { content }
    }
}
/// Bridge the shared sRGB palette without consulting the system window material.
extension InterfacePalette {
    func nativeGray(_ value: Double) -> NSColor {
        let component = CGFloat(value)
        return NSColor(srgbRed: component, green: component, blue: component, alpha: 1)
    }
    func gray(_ value: Double) -> SwiftUI.Color { SwiftUI.Color(nsColor: nativeGray(value)) }
}
private struct PortlaneWindowSurface: ViewModifier {
    @AppStorage(InterfaceThemePreference.key) private var light = InterfaceThemePreference.defaultLight
    var sheet = false
    @ViewBuilder func body(content: Content) -> some View {
        let palette = InterfacePalette(light: light)
        let themed = content
            .foregroundStyle(palette.gray(palette.text), palette.gray(palette.muted))
            .background(palette.gray(palette.panel))
            .preferredColorScheme(light ? .light : .dark)
        if sheet { themed.presentationBackground(palette.gray(palette.panel)) }
        else { themed }
    }
}
extension View {
    func portlaneWindowSurface() -> some View { modifier(PortlaneWindowSurface()) }
    func portlaneSheetSurface() -> some View { modifier(PortlaneWindowSurface(sheet: true)) }
}
struct PortlaneSurfaceDivider: View {
    var vertical = false
    @AppStorage(InterfaceThemePreference.key) private var light = InterfaceThemePreference.defaultLight
    var body: some View {
        let palette = InterfacePalette(light: light)
        Rectangle().fill(palette.gray(palette.border))
            .frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
            .accessibilityHidden(true)
    }
}
enum AppAppearance {
    // Keep the cell visible beneath the block cursor in every terminal palette.
    static let terminalCaretOpacity: CGFloat = 0.28
    static let accents=[("Portlane Mint","54DFBB"),("Emerald","34C759"),("Ocean Blue","64A8F5"),("Lavender","B4A0E5"),("Amber","E5B567"),("Silver","C0C0C0")]
    static func registerFonts() {guard let root=Bundle.main.resourceURL?.appendingPathComponent("Fonts"),let files=try? FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:nil) else{return};for file in files where file.pathExtension.lowercased()=="ttf" {_ = CTFontManagerRegisterFontsForURL(file as CFURL,.process,nil)}}
    static var fonts:[String]{let installed=NSFontManager.shared.availableFonts.filter{NSFont(name:$0,size:14)?.isFixedPitch == true};return Array(Set(["Menlo","Monaco","System Monospaced"]+installed)).sorted()}
    static func palette(host:PortlaneCore.Host?=nil)->TerminalPalette {
        let d=UserDefaults.standard;let name=host?.terminalTheme ?? d.string(forKey:"terminalTheme") ?? "Follow Interface"
        if name=="Custom" {let bg=d.string(forKey:"customTerminalBackground") ?? "111111";let fg=d.string(forKey:"customTerminalForeground") ?? "D4D4D4";let raw=d.string(forKey:"customTerminalANSI") ?? TerminalPalette.all[0].ansi.joined(separator:" ");let entries=raw.split(whereSeparator:\.isWhitespace).map(String.init);if TerminalPalette.valid(bg),TerminalPalette.valid(fg),entries.count==16,entries.allSatisfy(TerminalPalette.valid){return TerminalPalette("Custom",bg,fg,entries.joined(separator:" "))}}
        return TerminalPalette.all.first{$0.name==name} ?? TerminalPalette.all[InterfaceThemePreference.isLight(defaults:d) ? 1:0]
    }
    static func font(host:PortlaneCore.Host?=nil)->NSFont {let d=UserDefaults.standard;let size=CGFloat(host?.terminalFontSize ?? (d.object(forKey:"fontSize") as? Double) ?? 14);let name=host?.terminalFont ?? d.string(forKey:"terminalFont") ?? "Menlo";return NSFont(name:name,size:size) ?? .monospacedSystemFont(ofSize:size,weight:.regular)}
    static func apply(to terminal:LocalProcessTerminalView,host:PortlaneCore.Host?){let palette=palette(host:host);terminal.font=font(host:host);terminal.nativeBackgroundColor=nativeColor(palette.background);terminal.nativeForegroundColor=nativeColor(palette.foreground);terminal.caretColor=terminal.nativeForegroundColor.withAlphaComponent(terminalCaretOpacity);terminal.caretTextColor=terminal.nativeForegroundColor;terminal.layer?.backgroundColor=terminal.nativeBackgroundColor.cgColor
        // SwiftTerm accepts xterm OSC 4 palette changes through its display input.
        for (i,color) in palette.ansi.enumerated(){terminal.feed(text:"\u{1B}]4;\(i);#\(color)\u{07}")};terminal.needsDisplay=true
    }
}
struct TerminalPreferences: View {
    @AppStorage("fontSize") private var size = 14.0
    @AppStorage("terminalFont") private var font = "Menlo"
    @AppStorage("terminalTheme") private var theme = "Follow Interface"
    @AppStorage("customTerminalBackground") private var bg = "111111"
    @AppStorage("customTerminalForeground") private var fg = "D4D4D4"
    @AppStorage("customTerminalANSI") private var ansi = TerminalPalette.all[0].ansi.joined(separator:" ")
    @AppStorage("terminalPaddingX") private var paddingX = TerminalViewport.defaultHorizontal
    @AppStorage("terminalPaddingY") private var paddingY = TerminalViewport.defaultVertical
    @AppStorage(ScrollbackPreference.storageKey) private var storedScrollback = ScrollbackPreference.defaultLines
    private var scrollback: Binding<Int> {
        Binding(get: { ScrollbackPreference.normalized(storedScrollback) },
                set: { storedScrollback = ScrollbackPreference.normalized($0) })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            FormRow("Font") { FormChoice(title: "Font", selection: $font, options: AppAppearance.fonts.map { ($0, $0) }) }
            FormRow("Font Size") { FormPointSlider(title: "Font Size", value: $size, range: 10...24) }
            FormRow("Terminal Theme") { FormChoice(title: "Terminal Theme", selection: $theme, options: [("Follow Interface", "Follow Interface")] + TerminalPalette.all.map { ($0.name, $0.name) } + [("Custom", "Custom")]) }
            FormRow("Horizontal Padding") { FormPointSlider(title: "Horizontal Padding", value: $paddingX, range: 0...24) }
            FormRow("Vertical Padding") { FormPointSlider(title: "Vertical Padding", value: $paddingY, range: 0...24) }
            FormRow("Scrollback Lines") {
                FormChoice(title: "Scrollback Lines", selection: scrollback,
                    options: ScrollbackPreference.choices.map { ($0, "\($0.formatted()) Lines") })
            }
            Text("Applies To New Terminal Sessions. Existing History Is Preserved.")
                .font(.caption).foregroundStyle(.secondary)
                .padding(.leading, FormMetrics.labelWidth + FormMetrics.gap)
            if theme == "Custom" {
                FormRow("Background") { TextField("RRGGBB", text: $bg.singleLine()).lineLimit(1).portlaneField().accessibilityLabel("Background") }
                FormRow("Foreground") { TextField("RRGGBB", text: $fg.singleLine()).lineLimit(1).portlaneField().accessibilityLabel("Foreground") }
                FormRow("ANSI Colors") { TextField("16 hex colors", text: $ansi.singleLine()).lineLimit(1).portlaneField().accessibilityLabel("ANSI Colors") }
                Text("Enter six-digit hex values without #. Invalid values use the default palette.").font(.caption).foregroundStyle(.secondary)
            }
            preview
            Button("Reset Terminal Appearance") { font = "Menlo"; size = 14; theme = "Follow Interface"; paddingX = TerminalViewport.defaultHorizontal; paddingY = TerminalViewport.defaultVertical }
            Text("Choose an installed or bundled fixed-pitch font. JetBrains Mono and Fira Code are bundled when the build can verify their upstream archives.").font(.caption).foregroundStyle(.secondary)
        }
        .onAppear {
            let normalized = ScrollbackPreference.normalized(storedScrollback)
            if storedScrollback != normalized { storedScrollback = normalized }
        }
    }
    private var preview: some View {
        let p = AppAppearance.palette()
        return VStack(alignment: .leading, spacing: 8) {
            Text("admin@core-01:~$ ls -lah").foregroundStyle(uiColor(p.ansi[2]))
            Text("drwxr-xr-x   configs/").foregroundStyle(uiColor(p.ansi[4]))
            Text("-rw-r--r--   backup.tar.gz").foregroundStyle(uiColor(p.foreground))
            HStack(spacing: 0) {
                Text("admin@core-01:~$ l")
                Text("s").background(uiColor(p.foreground).opacity(Double(AppAppearance.terminalCaretOpacity)))
            }.foregroundStyle(uiColor(p.foreground))
                .accessibilityLabel("Example terminal cursor over the letter s")
            HStack(spacing: 3) { ForEach(Array(p.ansi.enumerated()), id: \.offset) { entry in RoundedRectangle(cornerRadius: 2).fill(uiColor(entry.element)).frame(height: 13) } }
        }.font(Font.custom(AppAppearance.font().fontName, size: size)).padding(.horizontal, paddingX).padding(.vertical, paddingY).frame(maxWidth: .infinity, alignment: .leading).background(uiColor(p.background), in: RoundedRectangle(cornerRadius: 6))
    }
}
struct QuickConnectView: View {
    @ObservedObject var state:AppState
    @Environment(\.dismiss) private var dismiss
    @State private var input=""
    @State private var save=false
    @State private var message:String?
    @State private var kind="SSH"
    @State private var serial=SerialDevices.defaults()
    @FocusState private var focus:Bool
    private var valid:Bool { kind=="SSH" ? !input.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty : (try? serial.validate()) != nil }
    var body:some View {
        VStack(alignment:.leading,spacing:PortlanePopupDesign.spacing){
            PortlanePopupHeader("Quick Connect")
            FormChoice(title:"Connection Type",selection:$kind,options:[("SSH","SSH"),("Serial","Serial")])
            if kind=="SSH" {
                TextField("ssh admin@server.example.com -p 22",text:$input.singleLine()).lineLimit(1).portlaneField().font(.system(size:13,design:.monospaced)).focused($focus).onSubmit(connect)
                Text("Only SSH destination and port are accepted. Authentication is handled by OpenSSH.").font(.caption).foregroundStyle(.secondary)
            } else {
                ScrollView { SerialParameters(profile:$serial).padding(.trailing,5) }.frame(height:310)
            }
            Toggle("Save to Workspace",isOn:$save).toggleStyle(PortlaneCheckboxStyle())
            if let message {Text(message).font(.caption).foregroundStyle(.red)}
            PortlaneSurfaceDivider()
            PortlaneDialogActions(confirmTitle:"Connect",enabled:valid,cancel:{dismiss()},confirm:connect)
        }.padding(PortlanePopupDesign.padding).frame(width:480).buttonStyle(PortlaneButtonStyle(height:34)).onAppear{focus=true}
    }
    private func connect(){do{
        let host:PortlaneCore.Host
        if kind=="Serial" {try serial.validate();var h=PortlaneCore.Host(name:URL(fileURLWithPath:serial.device).lastPathComponent);h.serial=serial;host=h}
        else {host=try QuickConnect.parse(input)}
        if save{try state.save(host)};state.open(host);dismiss()
    }catch{message=error.localizedDescription}}
}
