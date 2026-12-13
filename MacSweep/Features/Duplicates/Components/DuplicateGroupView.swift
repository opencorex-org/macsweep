import SwiftUI

public struct DuplicateGroupView: View {
    public let group: DuplicateGroup
    public let onToggleFile: (UUID) -> Void
    public let onToggleGroup: (Bool) -> Void

    private var selectedCount: Int {
        group.files.filter(\.isSelected).count
    }

    public init(
        group: DuplicateGroup,
        onToggleFile: @escaping (UUID) -> Void,
        onToggleGroup: @escaping (Bool) -> Void
    ) {
        self.group = group
        self.onToggleFile = onToggleFile
        self.onToggleGroup = onToggleGroup
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                SelectionCheckbox(
                    state: SelectionCheckbox.state(selected: selectedCount, total: group.files.count),
                    label: group.files.first?.name ?? "Duplicate Group"
                ) {
                    onToggleGroup(selectedCount < group.files.count)
                }

                Text(group.files.first?.name ?? "Duplicate Group")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.msLabel)

                Spacer()

                Text("\(selectedCount) of \(group.files.count) selected")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.msSecondaryLabel)
                    .monospacedDigit()

                Text("Wasted \(group.formattedWastedSpace)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.msCaution)
                    .monospacedDigit()
            }
            .padding(.bottom, 4)

            ForEach(group.files) { file in
                DuplicateFileRow(file: file, fileSize: group.fileSize) {
                    onToggleFile(file.id)
                }
            }
        }
        .padding(12)
        .background(Color.msSecondaryBackground)
        .cornerRadius(10)
    }
}
