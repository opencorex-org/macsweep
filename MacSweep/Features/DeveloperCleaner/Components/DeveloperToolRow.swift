import SwiftUI

public struct DeveloperToolRow: View {
    public let item: CleanupItem
    public let onToggle: () -> Void

    public var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 12) {
                Image(systemName: item.isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(item.isSelected ? .msAccent : .msSecondaryLabel)
                    .frame(width: 16)

                ZStack {
                    Circle()
                        .fill(item.category.tintColor.opacity(0.15))
                        .frame(width: 32, height: 32)

                    Image(systemName: item.category.iconName)
                        .font(.system(size: 14))
                        .foregroundColor(item.category.tintColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.msLabel)

                    Text(item.url.path)
                        .font(.system(size: 10))
                        .foregroundColor(.msSecondaryLabel)
                        .lineLimit(1)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(item.formattedSize)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.msLabel)
                        .monospacedDigit()

                    Text(LocalizedStringKey(item.risk.displayName))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(item.risk.color)
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .fileActionsContextMenu(for: item.url)
        .listRowBackground(item.isSelected ? Color.msAccent.opacity(0.06) : Color.clear)
        .accessibilityLabel(Text(item.name))
        .accessibilityValue(Text(item.isSelected ? "Selected" : "Not selected"))
    }
}
