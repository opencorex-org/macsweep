import SwiftUI

public struct SmartScanView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var coordinator: NavigationCoordinator
    @StateObject private var viewModel: SmartScanViewModel
    @State private var showConfirmDialog = false

    public init(environment: AppEnvironment) {
        _viewModel = StateObject(wrappedValue: SmartScanViewModel(environment: environment))
    }

    public var body: some View {
        VStack(spacing: 0) {
            if viewModel.isScanning {
                ScanProgressView(
                    progress: viewModel.currentProgress,
                    isPaused: viewModel.isPaused,
                    onPauseResume: viewModel.togglePause,
                    onStop: viewModel.stopScan
                )
            } else if viewModel.isCleaning {
                CleaningProgressView(
                    progress: viewModel.cleanProgress,
                    title: "Cleaning Smart Scan Items",
                    subtitle: "Safely removing system caches, logs, and user trash…"
                )
            } else if let cleanResult = viewModel.lastCleanResult {
                ScanSummaryView(result: cleanResult) {
                    Task { await viewModel.startScan() }
                }
            } else if viewModel.scanResult == nil {
                EmptyStateView(
                    title: "Smart Scan",
                    subtitle: "Scan your Mac to identify safe-to-remove cache files, system logs, user trash, and outdated developer artifacts.",
                    iconName: "sparkles",
                    buttonTitle: "Start Smart Scan",
                    buttonAction: {
                        Task { await viewModel.startScan() }
                    }
                )
            } else if viewModel.items.isEmpty {
                EmptyStateView(
                    title: "Scan Complete: Your Mac Is Clean",
                    subtitle: "No cleanup items were found. Nothing will be removed without your review and approval.",
                    iconName: "checkmark.shield.fill",
                    buttonTitle: "Scan Again",
                    buttonAction: {
                        Task { await viewModel.startScan() }
                    }
                )
            } else {
                // Results List
                VStack(spacing: 0) {
                    // Header Bar
                    VStack(spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 8) {
                                    Text("Review Scan Results")
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundColor(.msLabel)

                                    Text("\(ByteFormatter.format(viewModel.totalBytes)) Reclaimable")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(.green)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.green.opacity(0.12))
                                        .cornerRadius(6)
                                }

                                Text("Choose what MacSweep may clean. No files are removed until you approve.")
                                    .font(.system(size: 12))
                                    .foregroundColor(.msSecondaryLabel)
                            }

                            Spacer()

                            PrimaryButton(
                                title: "Clean \(ByteFormatter.format(viewModel.selectedBytes))",
                                iconName: "sparkles",
                                isLoading: viewModel.isCleaning
                            ) {
                                showConfirmDialog = true
                            }
                            .disabled(viewModel.selectedCount == 0)
                            .pointerCursor()
                        }

                        // Quick Filter Controls
                        HStack(spacing: 12) {
                            Button("Safe Items Only") {
                                viewModel.selectSafeOnly()
                            }
                            .buttonStyle(.borderless)
                            .pointerCursor()
                            .font(.system(size: 11, weight: .medium))

                            Button("Select All") {
                                viewModel.selectAll()
                            }
                            .buttonStyle(.borderless)
                            .pointerCursor()
                            .font(.system(size: 11, weight: .medium))
                            .disabled(viewModel.selectedCount == viewModel.items.count)

                            Button("Deselect All") {
                                viewModel.deselectAll()
                            }
                            .buttonStyle(.borderless)
                            .pointerCursor()
                            .font(.system(size: 11, weight: .medium))
                            .disabled(viewModel.selectedCount == 0)

                            Spacer()

                            Text("\(viewModel.selectedCount) of \(viewModel.items.count) selected • \(ByteFormatter.format(viewModel.selectedBytes))")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.msSecondaryLabel)
                                .monospacedDigit()
                        }

                        HStack(spacing: 10) {
                            FilterField(text: $viewModel.filterText, placeholder: "Filter by name, path, or category")
                                .frame(maxWidth: 320)

                            if !viewModel.filterText.isEmpty {
                                Text("\(viewModel.filteredItems.count) of \(viewModel.items.count) shown")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.msSecondaryLabel)
                                    .monospacedDigit()
                            }

                            Spacer()
                        }
                    }
                    .padding(16)
                    .background(Color.msSecondaryBackground)

                    Divider()

                    // Content List
                    if viewModel.filteredItems.isEmpty {
                        EmptyStateView(
                            title: "No Matching Items",
                            subtitle: "No results match “\(viewModel.filterText)”. Try a different name, path, or category.",
                            iconName: "line.3.horizontal.decrease.circle",
                            buttonTitle: "Clear Search",
                            buttonAction: { viewModel.filterText = "" }
                        )
                    } else {
                        List {
                            let grouped = Dictionary(grouping: viewModel.filteredItems, by: \.category)
                            ForEach(CleanupCategory.allCases.filter { grouped[$0]?.isEmpty == false }, id: \.self) { category in
                                let categoryItems = grouped[category] ?? []
                                Section(header: ScanCategoryHeader(category: category, viewModel: viewModel)) {
                                    ForEach(categoryItems) { item in
                                        ScanResultRow(item: item) {
                                            viewModel.toggleItemSelection(item)
                                        }
                                    }
                                }
                            }
                        }
                        .listStyle(.inset)
                    }
                }
            }
        }
        .sheet(isPresented: $showConfirmDialog) {
            ConfirmationDialog(
                title: "Approve Optimization & Cleanup?",
                message: "Permanently delete \(viewModel.selectedCount) selected items (\(ByteFormatter.format(viewModel.selectedBytes))) to free disk space? This cannot be undone. System files and SIP integrity remain protected.",
                confirmTitle: "Permanently Delete \(ByteFormatter.format(viewModel.selectedBytes))",
                isDestructive: true,
                onConfirm: {
                    showConfirmDialog = false
                    Task { await viewModel.performCleanup() }
                },
                onCancel: {
                    showConfirmDialog = false
                }
            )
        }
        .task {
            if coordinator.consumeSmartScanRequest() {
                await viewModel.startScan()
            }
        }
    }
}

private struct ScanCategoryHeader: View {
    let category: CleanupCategory
    @ObservedObject var viewModel: SmartScanViewModel

    private var items: [CleanupItem] {
        viewModel.items.filter { $0.category == category }
    }

    private var selectedCount: Int {
        items.filter(\.isSelected).count
    }

    var body: some View {
        HStack(spacing: 8) {
            SelectionCheckbox(
                state: SelectionCheckbox.state(selected: selectedCount, total: items.count),
                label: category.displayName
            ) {
                viewModel.toggleCategorySelection(category, isSelected: selectedCount < items.count)
            }

            Image(systemName: category.iconName)
                .foregroundColor(category.tintColor)

            Text(LocalizedStringKey(category.displayName))
                .font(.system(size: 13, weight: .bold))

            Spacer()

            Text(ByteFormatter.format(items.reduce(0) { $0 + $1.size }))
                .font(.system(size: 12))
                .foregroundColor(.msSecondaryLabel)
                .monospacedDigit()
        }
    }
}
