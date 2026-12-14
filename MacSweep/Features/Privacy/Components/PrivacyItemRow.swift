import SwiftUI

public struct PrivacyItemRow: View {
    public let item: PrivacyItem
    public let onToggle: () -> Void

    public var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 12) {
                Image(systemName: item.isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(item.isSelected ? .msAccent : .msSecondaryLabel)
                    .frame(width: 16)

                Image(systemName: item.iconName)
                    .foregroundColor(.purple)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(item.browserName) \(item.title)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.msLabel)

                    Text(item.path.path)
                        .font(.system(size: 10))
                        .foregroundColor(.msSecondaryLabel)
                        .lineLimit(1)
                }

                Spacer()

                Text(ByteFormatter.format(item.size))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.msLabel)
                    .monospacedDigit()
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .fileActionsContextMenu(for: item.path)
        .listRowBackground(item.isSelected ? Color.msAccent.opacity(0.06) : Color.clear)
        .accessibilityLabel(Text("\(item.browserName) \(item.title)"))
        .accessibilityValue(Text(item.isSelected ? "Selected" : "Not selected"))
    }
}
