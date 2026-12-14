import SwiftUI

public struct DuplicatesView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @StateObject private var viewModel = DuplicatesViewModel()
    @State private var showConfirmDialog = false

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            // Header Bar
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Duplicates Finder")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.msLabel)

                    Text("Find and remove identical file copies across folders")
                        .font(.system(size: 12))
                        .foregroundColor(.msSecondaryLabel)
                }

                Spacer()

                if !viewModel.groups.isEmpty {
                    SecondaryButton(title: "Scan Again", iconName: "arrow.clockwise") {
                        Task { await viewModel.scanForDuplicates(exclusions: environment.exclusionService) }
                    }
                    .disabled(viewModel.isScanning)
                    .pointerCursor()

                    Menu("Auto Select") {
                        Button("Keep Newest (Select Older)") {
                            viewModel.selectAllExceptNewest()
                        }
                        Button("Keep Oldest (Select Newer)") {
                            viewModel.selectAllExceptOldest()
                        }
                        Divider()
                        Button("Deselect All") {
                            viewModel.deselectAll()
                        }
                        .disabled(viewModel.selectedFilesCount == 0)
                    }
                    .menuStyle(.borderlessButton)
                    .pointerCursor()

                    PrimaryButton(
                        title: "Remove (\(ByteFormatter.format(viewModel.selectedBytesCount)))",
                        iconName: "trash.fill",
                        isLoading: viewModel.isCleaning
                    ) {
                        showConfirmDialog = true
                    }
                    .disabled(viewModel.selectedFilesCount == 0)
                    .pointerCursor()
                } else {
                    PrimaryButton(
                        title: viewModel.hasScanned ? "Scan Again" : "Scan Duplicates",
                        iconName: "magnifyingglass",
                        isLoading: viewModel.isScanning
                    ) {
                        Task { await viewModel.scanForDuplicates(exclusions: environment.exclusionService) }
                    }
                }
            }
            .padding(16)
            .background(Color.msSecondaryBackground)

            if !viewModel.groups.isEmpty {
                HStack(spacing: 10) {
                    FilterField(text: $viewModel.filterText, placeholder: "Filter duplicates by file name or path")
                        .frame(maxWidth: 320)

                    if !viewModel.filterText.isEmpty {
                        Text("\(viewModel.filteredGroups.count) of \(viewModel.groups.count) groups shown")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.msSecondaryLabel)
                            .monospacedDigit()
                    }

                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }

            Divider()

            if viewModel.isScanning {
                LoadingView(title: "Scanning for Duplicate Files...", subtitle: "Calculating content hashes")
            } else if viewModel.groups.isEmpty {
                if viewModel.hasScanned {
                    EmptyStateView(
                        title: "No Duplicate Files Found",
                        subtitle: "This scan found no duplicate files. Try scanning again after adding files, or choose different folders.",
                        iconName: "checkmark.shield.fill",
                        buttonTitle: "Scan Again",
                        buttonAction: {
                            Task { await viewModel.scanForDuplicates(exclusions: environment.exclusionService) }
                        }
                    )
                } else {
                    EmptyStateView(
                        title: "Find Duplicate Files",
                        subtitle: "Scan your user folders to locate duplicate documents, photos, or downloads.",
                        iconName: "doc.on.doc.fill",
                        buttonTitle: "Start Duplicates Scan",
                        buttonAction: {
                            Task { await viewModel.scanForDuplicates(exclusions: environment.exclusionService) }
                        }
                    )
                }
            } else if viewModel.filteredGroups.isEmpty {
                EmptyStateView(
                    title: "No Matching Duplicates",
                    subtitle: "No duplicate groups match “\(viewModel.filterText)”. Try a different file name or path.",
                    iconName: "line.3.horizontal.decrease.circle",
                    buttonTitle: "Clear Search",
                    buttonAction: { viewModel.filterText = "" }
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(viewModel.filteredGroups) { group in
                            DuplicateGroupView(group: group) { fileID in
                                viewModel.toggleFileSelection(groupID: group.id, fileID: fileID)
                            } onToggleGroup: { isSelected in
                                viewModel.setSelection(forGroupID: group.id, isSelected: isSelected)
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
        .sheet(isPresented: $showConfirmDialog) {
            ConfirmationDialog(
                title: "Move Duplicate Files to Trash?",
                message: "Move \(viewModel.selectedFilesCount) duplicate files (\(ByteFormatter.format(viewModel.selectedBytesCount))) to the macOS Trash?",
                confirmTitle: "Move to Trash",
                isDestructive: true,
                onConfirm: {
                    showConfirmDialog = false
                    Task { await viewModel.deleteSelectedDuplicates(history: environment.cleanupHistoryService, notifications: environment.notificationService) }
                },
                onCancel: {
                    showConfirmDialog = false
                }
            )
        }
    }
}
