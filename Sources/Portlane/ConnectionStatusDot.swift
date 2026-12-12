import SwiftUI
import PortlaneCore

/// Only the indicator animates, inside a fixed-size slot. No session or network polling.
struct ConnectionStatusDot: View {
    let status: ConnectionIndicator
    let c: Chrome
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    private var color: Color {
        switch status {
        case .connected: return uiColor(c.light ? "18765E" : "54DFBB")
        case .connecting: return c.amber
        case .reconnecting: return uiColor(c.light ? "245DA8" : "64A8F5")
        case .failed: return c.red
        case .running, .disconnected: return c.muted
        }
    }
    var body: some View {
        ZStack {
            if let period = status.pulsePeriod, !reduceMotion, scenePhase == .active {
                TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { context in
                    let progress = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
                    Circle().strokeBorder(color, lineWidth: 1)
                        .frame(width: ConnectionIndicator.diameter, height: ConnectionIndicator.diameter)
                        .scaleEffect(1 + 1.8 * progress)
                        .opacity(max(0, 0.65 * (1 - progress / 0.8)))
                }
            }
            Circle().fill(color).frame(width: ConnectionIndicator.diameter, height: ConnectionIndicator.diameter)
        }
        .frame(width: ConnectionIndicator.slot, height: ConnectionIndicator.slot)
        .allowsHitTesting(false)
        .accessibilityLabel(Text(status.title))
    }
}
