import SwiftUI
import AppKit

private struct PointerCursorModifier: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false
    @State private var pushed = false

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onHover { isInside in
                hovering = isInside
                syncCursor()
            }
            .onChange(of: isEnabled) { _, _ in
                syncCursor()
            }
            .onDisappear {
                if pushed {
                    NSCursor.pop()
                    pushed = false
                }
                hovering = false
            }
    }

    private func syncCursor() {
        let shouldPush = hovering && isEnabled
        if shouldPush, !pushed {
            NSCursor.pointingHand.push()
            pushed = true
        } else if !shouldPush, pushed {
            NSCursor.pop()
            pushed = false
        }
    }
}

extension View {
    /// Shows the pointing-hand cursor while hovering an enabled interactive control.
    func pointerCursor() -> some View {
        modifier(PointerCursorModifier())
    }
}
