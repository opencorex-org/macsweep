import SwiftUI

/// A tri-state checkbox used by result section headers to select or deselect
/// every item in a category.
public struct SelectionCheckbox: View {
    public enum State {
        case none
        case partial
        case all
    }

    public let state: State
    public let label: String
    public let action: () -> Void

    public init(state: State, label: String, action: @escaping () -> Void) {
        self.state = state
        self.label = label
        self.action = action
    }

    public static func state(selected: Int, total: Int) -> State {
        guard selected > 0 else { return .none }
        return selected == total ? .all : .partial
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: imageName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(state == .none ? .msSecondaryLabel : .msAccent)
                .frame(width: 18, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(accessibilityValue))
    }

    private var imageName: String {
        switch state {
        case .none: return "square"
        case .partial: return "minus.square.fill"
        case .all: return "checkmark.square.fill"
        }
    }

    private var accessibilityValue: String {
        switch state {
        case .none: return "None selected"
        case .partial: return "Partially selected"
        case .all: return "All selected"
        }
    }
}
