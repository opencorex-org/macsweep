import Foundation
import SwiftUI

/// Keeps macOS from dimming or sleeping the display while a long-running
/// scan, cleanup, or loading screen is visible in the active window.
///
/// Filesystem scans can run for minutes without user input. Without an activity
/// assertion macOS dims the display and App Nap can throttle the app, which
/// makes the progress UI feel dim and unstable. The assertion is released as
/// soon as the view disappears or the app leaves the foreground.
private struct KeepsDisplayAwakeModifier: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @State private var activity: NSObjectProtocol?

    func body(content: Content) -> some View {
        content
            .onAppear(perform: syncActivity)
            .onDisappear(perform: endActivity)
            .onChange(of: scenePhase) { _, _ in syncActivity() }
    }

    private func syncActivity() {
        if scenePhase == .active {
            beginActivity()
        } else {
            endActivity()
        }
    }

    private func beginActivity() {
        guard activity == nil else { return }
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleDisplaySleepDisabled, .idleSystemSleepDisabled],
            reason: "MacSweep is scanning or cleaning"
        )
    }

    private func endActivity() {
        guard let activity else { return }
        ProcessInfo.processInfo.endActivity(activity)
        self.activity = nil
    }
}

extension View {
    /// Prevents display dimming and App Nap while this view is active on screen.
    func keepsDisplayAwake() -> some View {
        modifier(KeepsDisplayAwakeModifier())
    }
}
