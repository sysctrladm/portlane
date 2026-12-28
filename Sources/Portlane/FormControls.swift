import SwiftUI
import AppKit
import PortlaneCore

// Shared geometry for custom forms. System file choosers retain native sizing.
enum FormMetrics {
    static let height: CGFloat = 34
    static let labelWidth: CGFloat = 142
    static let gap: CGFloat = 14
    static let radius: CGFloat = 6
    static let checkboxSize: CGFloat = InterfaceGlyph.actionCanvas
    static let checkboxSpacing: CGFloat = 7
}

/// Shared AppKit/SwiftUI dialog geometry and destructive action palette.
enum PortlaneDialogMetrics {
    static let width: CGFloat = 440
    static let horizontalPadding: CGFloat = 20
    static let headerPadding: CGFloat = 14
    static let bodyPadding: CGFloat = 20
    static let footerPadding: CGFloat = 14
    static let titleSize: CGFloat = 20
    static let bodySize: CGFloat = 13
    static let minimumActionWidth: CGFloat = 112
    static let actionGap: CGFloat = 10
    static let destructiveHex = "E06C75"
}

/// Shared geometry for the full-window vault gate and native Touch ID card.
enum VaultAccessCardMetrics {
    static let width: CGFloat = 350
    static let padding: CGFloat = 26
    static let radius: CGFloat = 12
    static let spacing: CGFloat = 20
    static let headerSpacing: CGFloat = 10
    static let iconSize: CGFloat = 28
    static let labelSize: CGFloat = 12
    static let labelGap: CGFloat = 5
}

struct FormRow<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title; self.content = content
    }
    var body: some View {
        HStack(spacing: FormMetrics.gap) {
            Text(title).font(.system(size: 13))
                .frame(width: FormMetrics.labelWidth, alignment: .leading)
            content().frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct FormSurface: ViewModifier {
    @AppStorage(InterfaceThemePreference.key) private var light = InterfaceThemePreference.defaultLight
    @Environment(\.isEnabled) private var enabled
    var leading: CGFloat = 10
    var trailing: CGFloat = 10
    var focusColor: Color? = nil
    init(leading: CGFloat = 10, trailing: CGFloat = 10, focusColor: Color? = nil) {
        self.leading = leading; self.trailing = trailing; self.focusColor = focusColor
    }
    func body(content: Content) -> some View {
        let palette = InterfacePalette(light: light)
        return content.padding(.leading, leading).padding(.trailing, trailing)
            .frame(maxWidth: .infinity, minHeight: FormMetrics.height, maxHeight: FormMetrics.height, alignment: .leading)
            .background(palette.gray(palette.fieldFill), in: RoundedRectangle(cornerRadius: FormMetrics.radius))
            .overlay(RoundedRectangle(cornerRadius: FormMetrics.radius).strokeBorder(focusColor ?? palette.gray(palette.neutralInk).opacity(InterfacePalette.fieldBorderOpacity), lineWidth: 1))
            .opacity(enabled ? 1 : 0.55)
    }
}

// Keep the native SwiftUI field and its focus/submit semantics. Validate every
// binding write, including paste, dictation and alternate Return commands.
extension Binding where Value == String {
    func singleLine(_ policy: SingleLineInput.Policy = .reject) -> Binding<String> {
        Binding(get: { wrappedValue }, set: { proposed in
            if let accepted = SingleLineInput.replacement(proposed, policy: policy) {
                wrappedValue = accepted
            } else { NSSound.beep() }
        })
    }
}

extension View {
    /// A shared field surface for composite controls with trailing accessories.
    func portlaneAccessoryField(focusColor: Color? = nil) -> some View {
        modifier(FormSurface(leading: VaultFieldAccessoryLayout.fieldLeadingInset, trailing: VaultFieldAccessoryLayout.fieldTrailingInset, focusColor: focusColor))
    }
    func portlaneField() -> some View {
        self.lineLimit(1).textFieldStyle(.plain).font(.system(size: 13))
            .fixedSize(horizontal: false, vertical: true)
            .modifier(FormSurface())
    }
}

// A real SwiftUI field/button with a native AppKit menu anchored below it.
// SwiftUI Menu can discard custom label geometry on macOS. Keep the field
// rendering independent of the menu so inherited button styles cannot alter it.
final class FormMenuAnchor: NSObject, ObservableObject {
    weak var view: NSView?
    private var actions: [() -> Void] = []

    struct Entry {
        let title: String
        let selected: Bool
        let action: () -> Void
        var glyph: InterfaceGlyph? = nil
    }

    @MainActor func show(_ entries: [Entry], extra: Entry?) {
        guard let view, view.window != nil else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.minimumWidth = view.bounds.width
        actions = []
        for entry in entries { add(entry, to: menu) }
        if let extra {
            if !entries.isEmpty { menu.addItem(.separator()) }
            add(extra, to: menu)
        }
        // NSMenu positions the top-left of its content at this point.
        // AppKit can reposition it near a screen boundary to keep it visible.
        let y = view.isFlipped ? view.bounds.maxY + 2 : view.bounds.minY - 2
        _ = menu.popUp(positioning: nil, at: NSPoint(x: view.bounds.minX, y: y), in: view)
        actions.removeAll()
    }

    @MainActor private func add(_ entry: Entry, to menu: NSMenu) {
        let item = NSMenuItem(title: entry.title, action: #selector(choose(_:)), keyEquivalent: "")
        item.target = self
        item.tag = actions.count
        item.state = entry.selected ? .on : .off
        item.isEnabled = true
        if let glyph = entry.glyph {
            item.image = Self.menuIcon(glyph)
        }
        actions.append(entry.action)
        menu.addItem(item)
    }

    /// Ordinary template bitmap representations, with explicit point size.
    /// Unlike a symbol image, these have no system-symbol alignment bearings.
    @MainActor static func menuIcon(_ glyph: InterfaceGlyph) -> NSImage {
        let size = CGSize(width: glyph.canvas, height: glyph.canvas)
        let image = NSImage(size: size)
        for scale in [1, 2] {
            if let bitmap = InterfaceGlyphDrawing.bitmap(glyph, scale: scale) {
                let rep = NSBitmapImageRep(cgImage: bitmap)
                rep.size = size
                image.addRepresentation(rep)
            }
        }
        image.isTemplate = true
        return image
    }

    @MainActor @objc private func choose(_ sender: NSMenuItem) {
        guard actions.indices.contains(sender.tag) else { return }
        let action = actions[sender.tag]
        action()
    }
}

struct FormMenuAnchorView: NSViewRepresentable {
    let anchor: FormMenuAnchor
    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        anchor.view = view
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {
        anchor.view = nsView
    }
}

struct FormChoice<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(Value, String)]
    var swatch: ((Value) -> Color?)?
    var extraTitle: String?
    var extraAction: (() -> Void)?
    @StateObject private var anchor = FormMenuAnchor()

    init(title: String, selection: Binding<Value>, options: [(Value, String)],
         swatch: ((Value) -> Color?)? = nil, extraTitle: String? = nil,
         extraAction: (() -> Void)? = nil) {
        self.title = title; self._selection = selection; self.options = options
        self.swatch = swatch; self.extraTitle = extraTitle; self.extraAction = extraAction
    }
    private var selectedTitle: String {
        options.first(where: { $0.0 == selection })?.1 ?? "Unavailable"
    }
    @MainActor private func openMenu() {
        let binding = $selection
        let current = selection
        let entries = options.map { value, label in
            FormMenuAnchor.Entry(title: label, selected: value == current, action: { binding.wrappedValue = value })
        }
        let extra: FormMenuAnchor.Entry?
        if let extraTitle, let extraAction {
            extra = .init(title: extraTitle, selected: false, action: extraAction)
        } else { extra = nil }
        anchor.show(entries, extra: extra)
    }
    private var fieldLabel: some View {
        HStack(spacing: 8) {
            if let color = swatch?(selection) {
                Circle().fill(color).frame(width: 12, height: 12)
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.14), lineWidth: 1))
            }
            Text(selectedTitle).lineLimit(1)
            Spacer(minLength: 8)
            PortlaneIcon(glyph: .chevronDown, color: .secondary)
        }
        .font(.system(size: 13))
        .modifier(FormSurface())
        .contentShape(Rectangle())
    }
    var body: some View {
        Button(action: openMenu) { fieldLabel }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, minHeight: FormMetrics.height, maxHeight: FormMetrics.height)
            .background(FormMenuAnchorView(anchor: anchor).allowsHitTesting(false).accessibilityHidden(true))
            .accessibilityLabel(title).accessibilityValue(selectedTitle)
            .accessibilityHint("Opens the list of choices.")
    }
}

struct FormThemeSwitch: View {
    @Binding var light: Bool
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: 2) {
            ForEach([true, false], id: \.self) { value in
                Button { light = value } label: {
                    Text(value ? "Light" : "Dark").font(.system(size: 13, weight: light == value ? .medium : .regular))
                        .frame(maxWidth: .infinity).frame(height: 28)
                        .background(light == value ? (scheme == .dark ? Color.white.opacity(0.15) : Color.white) : Color.clear, in: RoundedRectangle(cornerRadius: 4)).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(light == value ? .isSelected : [])
            }
        }.padding(3).frame(height: FormMetrics.height)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: FormMetrics.radius))
            .overlay(RoundedRectangle(cornerRadius: FormMetrics.radius).strokeBorder(Color.primary.opacity(0.18), lineWidth: 1))
    }
}

/// The SFTP display selector uses the existing theme-switch geometry and styling.
struct FormTransferDisplaySwitch: View {
    @Binding var selection: SFTPTransferDisplay
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: 2) {
            ForEach([SFTPTransferDisplay.floatingCard, .bottomBar], id: \.self) { value in
                Button { selection = value } label: {
                    Text(value.title).font(.system(size: 13, weight: selection == value ? .medium : .regular))
                        .frame(maxWidth: .infinity).frame(height: 28)
                        .background(selection == value ? (scheme == .dark ? Color.white.opacity(0.15) : Color.white) : Color.clear, in: RoundedRectangle(cornerRadius: 4)).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(selection == value ? .isSelected : [])
            }
        }.padding(3).frame(height: FormMetrics.height)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: FormMetrics.radius))
            .overlay(RoundedRectangle(cornerRadius: FormMetrics.radius).strokeBorder(Color.primary.opacity(0.18), lineWidth: 1))
    }
}

/// Match the General sidebar-width control. A continuous native slider avoids
/// the tick marks that SwiftUI adds when a step is supplied. Snap the binding
/// to whole points without changing the native track or thumb.
struct FormPointSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>

    private var displayedValue: Double {
        let safe = value.isFinite ? value.rounded() : range.lowerBound
        return min(range.upperBound, max(range.lowerBound, safe))
    }
    private var sliderValue: Binding<Double> {
        Binding(get: { displayedValue }, set: { newValue in
            value = min(range.upperBound, max(range.lowerBound, newValue.rounded()))
        })
    }
    var body: some View {
        HStack {
            Slider(value: sliderValue, in: range).accessibilityLabel(title)
            Text("\(Int(displayedValue)) pt").monospacedDigit()
                .frame(width: 54, alignment: .trailing)
        }.frame(height: FormMetrics.height)
    }
}


/// A single full-width field surface shared by folder and file selectors.
/// The accessory is inside the border and does not shrink the outer field.
struct FormAccessoryField<Accessory: View>: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    @ViewBuilder var accessory: () -> Accessory

    init(title: String, placeholder: String, text: Binding<String>, @ViewBuilder accessory: @escaping () -> Accessory) {
        self.title = title
        self.placeholder = placeholder
        self._text = text
        self.accessory = accessory
    }

    var body: some View {
        HStack(spacing: 8) {
            TextField(placeholder, text: $text.singleLine()).lineLimit(1)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(title)
            accessory()
                .fixedSize(horizontal: true, vertical: false)
        }
        .modifier(FormSurface())
    }
}

/// A borderless action inside a FormAccessoryField.
struct FormBrowseButton: View {
    let title: String
    var symbol: InterfaceGlyph = .folder
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            PortlaneIcon(glyph: symbol, color: .secondary)
                .portlaneIconControlFrame()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }
}

/// Keeps the Toggle binding and native accessibility semantics while replacing
/// the glossy system checkbox with a flat, accent-aware square.
struct PortlaneCheckboxStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        PortlaneCheckbox(configuration: configuration)
    }
}

private struct PortlaneCheckbox: View {
    let configuration: ToggleStyleConfiguration
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    @AppStorage("accentColor") private var accent = "54DFBB"
    @State private var hovering = false
    @FocusState private var focused: Bool

    private var accentFill: Color {
        // Darken light-mode accents for contrast against white surfaces.
        let valid = AppAppearance.accents.contains { $0.1 == accent }
        let hex = valid ? accent : "54DFBB"
        if scheme == .light {
            switch hex {
            case "54DFBB": return uiColor("18765E")
            case "34C759": return uiColor("187B37")
            case "64A8F5": return uiColor("2466AB")
            case "B4A0E5": return uiColor("7053A8")
            case "E5B567": return uiColor("89601C")
            case "C0C0C0": return uiColor("606060")
            default: return uiColor("18765E")
            }
        }
        return uiColor(hex)
    }

    private var uncheckedFill: Color {
        if scheme == .light { return hovering ? Color.primary.opacity(0.07) : Color.white }
        return Color.white.opacity(hovering ? 0.10 : 0.045)
    }

    private var mark: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(configuration.isOn ? accentFill : uncheckedFill)
            .overlay {
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(configuration.isOn ? accentFill : Color.primary.opacity(hovering ? 0.55 : 0.34), lineWidth: 1)
            }
            .overlay {
                if configuration.isOn {
                    PortlaneIconArtwork(glyph: .check, color: scheme == .light ? .white : .black.opacity(0.88), size: 12)
                }
            }
            .frame(width: FormMetrics.checkboxSize, height: FormMetrics.checkboxSize)
            .overlay {
                if focused {
                    RoundedRectangle(cornerRadius: 5)
                        .strokeBorder(accentFill, lineWidth: 1)
                        .padding(-3)
                }
            }
    }

    var body: some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: FormMetrics.checkboxSpacing) {
                mark
                configuration.label
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($focused)
        .onHover { hovering = $0 && enabled }
        .opacity(enabled ? 1 : 0.45)
        .accessibilityRepresentation {
            Toggle(isOn: Binding(get: { configuration.isOn }, set: { configuration.isOn = $0 })) { configuration.label }
                .toggleStyle(.checkbox)
        }
    }
}
