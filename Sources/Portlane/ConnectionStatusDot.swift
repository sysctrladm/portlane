import SwiftUI
import PortlaneCore

/// Original compact, static footer indicator; no animation or extra layout slot.
struct ConnectionStatusDot: View {
    let phase: SessionPhase
    let c: Chrome
    private var color: Color {
        switch phase {
        case .connected: return uiColor(c.light ? "18765E" : "54DFBB")
        case .opening, .pending: return c.amber
        case .failed: return c.red
        case .running, .disconnected: return c.muted
        }
    }
    var body: some View {
        Circle().fill(color)
            .frame(width: InterfaceGlyph.connectionStatusDiameter,
                   height: InterfaceGlyph.connectionStatusDiameter)
            .accessibilityLabel(phase.title)
    }
}
