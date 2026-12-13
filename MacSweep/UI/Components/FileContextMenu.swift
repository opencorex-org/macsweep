import AppKit
import SwiftUI

/// Adds standard file actions to a result row so users can verify an item
/// before approving its removal.
public extension View {
    func fileActionsContextMenu(for url: URL) -> some View {
        contextMenu {
            Button("Show in Finder", systemImage: "folder") {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }

            Button("Copy Path", systemImage: "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url.path, forType: .string)
            }
        }
    }
}
