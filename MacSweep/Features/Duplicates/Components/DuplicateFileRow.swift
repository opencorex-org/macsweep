import AppKit
import SwiftUI

public struct DuplicateFileRow: View {
    public let file: DuplicateFile
    public let fileSize: Int64
    public let onToggle: () -> Void

    public var body: some View {
        HStack(spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: file.isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(file.isSelected ? .msAccent : .msSecondaryLabel)
                    .frame(width: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .pointerCursor()
            .accessibilityLabel(Text(file.name))
            .accessibilityValue(Text(file.isSelected ? "Selected" : "Not selected"))

            Image(nsImage: NSWorkspace.shared.icon(forFile: file.url.path))
                .resizable()
                .scaledToFit()
                .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(file.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.msLabel)

                    if file.isOriginal {
                        Text("Original")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.blue)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.blue.opacity(0.12))
                            .cornerRadius(4)
                    }
                }

                Text(file.url.path)
                    .font(.system(size: 10))
                    .foregroundColor(.msSecondaryLabel)
                    .lineLimit(1)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(ByteFormatter.format(fileSize))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.msLabel)
                    .monospacedDigit()

                Text(AppDateFormatter.relative(file.modificationDate))
                    .font(.system(size: 10))
                    .foregroundColor(.msSecondaryLabel)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .contentShape(Rectangle())
        .pointerCursor()
        .onTapGesture(count: 2) { NSWorkspace.shared.open(file.url) }
        .listRowBackground(file.isSelected ? Color.msAccent.opacity(0.06) : Color.clear)
        .contextMenu {
            Button("Open Preview") { NSWorkspace.shared.open(file.url) }.pointerCursor()
            Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file.url]) }.pointerCursor()
            Button("Copy Path", systemImage: "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(file.url.path, forType: .string)
            }
        }
    }
}
