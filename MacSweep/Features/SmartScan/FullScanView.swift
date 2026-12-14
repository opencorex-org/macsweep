import SwiftUI

public struct FullScanView: View {
    @EnvironmentObject private var coordinator: NavigationCoordinator
    @StateObject private var viewModel: FullScanViewModel
    @State private var showConfirmation = false

    public init(environment: AppEnvironment) {
        _viewModel = StateObject(wrappedValue: FullScanViewModel(environment: environment))
    }

    public var body: some View {
        Group {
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
                    title: "Cleaning Full Scan Items",
                    subtitle: "Permanently removing selected system and application caches…"
                )
            } else if let result = viewModel.lastCleanResult {
                ScanSummaryView(result: result, onScanAgain: startScan)
            } else if viewModel.scanResult == nil {
                EmptyStateView(
                    title: "Full Scan",
                    subtitle: "Review system, developer, and custom-rule findings, including caution items, in one comprehensive scan.",
                    iconName: "magnifyingglass.circle.fill",
                    buttonTitle: "Start Full Scan",
                    buttonAction: startScan
                )
            } else if viewModel.items.isEmpty {
                EmptyStateView(
                    title: "Full Scan Complete",
                    subtitle: "No supported cleanup items were found.",
                    iconName: "checkmark.shield.fill",
                    buttonTitle: "Scan Again",
                    buttonAction: startScan
                )
            } else {
                results
            }
        }
        .task {
            if coordinator.consumeFullScanRequest() {
                await viewModel.startScan()
            }
        }
        .sheet(isPresented: $showConfirmation) {
            ConfirmationDialog(
                title: "Approve Full Scan Cleanup?",
                message: "Permanently delete \(viewModel.selectedCount) selected items (\(ByteFormatter.format(viewModel.selectedBytes)))? This cannot be undone. Caution items are not selected by default.",
                confirmTitle: "Permanently Delete",
                isDestructive: true,
                onConfirm: {
                    showConfirmation = false
                    Task { await viewModel.cleanSelected() }
                },
                onCancel: { showConfirmation = false }
            )
        }
    }

    private var results: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Full Scan Results")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundColor(.msLabel)
                        Text("Comprehensive system, developer, and custom-rule results")
                            .font(.system(size: 12))
                            .foregroundColor(.msSecondaryLabel)
                    }
                    Spacer()
                    Button(action: startScan) {
                        Label("Scan Again", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .pointerCursor()
                    PrimaryButton(
                        title: "Clean \(ByteFormatter.format(viewModel.selectedBytes))",
                        iconName: "trash",
                        isLoading: viewModel.isCleaning
                    ) {
                        showConfirmation = true
                    }
                    .disabled(viewModel.selectedCount == 0 || viewModel.isCleaning)
                }

                HStack(spacing: 12) {
                    scanMetric(
                        "Recommended",
                        value: "\(viewModel.recommendedCount)",
                        detail: ByteFormatter.format(viewModel.recommendedBytes),
                        icon: "checkmark.shield.fill",
                        tint: .green
                    )
                    scanMetric(
                        "Review Required",
                        value: "\(viewModel.reviewCount)",
                        detail: "Not selected automatically",
                        icon: "exclamationmark.triangle.fill",
                        tint: .orange
                    )
                    scanMetric(
                        "Total Found",
                        value: ByteFormatter.format(viewModel.totalBytes),
                        detail: "\(viewModel.items.count) unique items",
                        icon: "internaldrive.fill",
                        tint: .blue
                    )
                }

                HStack(spacing: 14) {
                    Button("Recommended Only") { viewModel.selectSafeOnly() }.pointerCursor()
                    Button("Select All") { viewModel.selectAll() }.pointerCursor()
                        .disabled(viewModel.selectedCount == viewModel.items.count)
                        .pointerCursor()
                    Button("Deselect All") { viewModel.deselectAll() }.pointerCursor()
                        .disabled(viewModel.selectedCount == 0)
                        .pointerCursor()
                    Spacer()
                    Text("\(viewModel.selectedCount) selected • \(ByteFormatter.format(viewModel.selectedBytes)) of \(ByteFormatter.format(viewModel.totalBytes))")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.msSecondaryLabel)
                        .monospacedDigit()
                }
                .buttonStyle(.borderless)
                .pointerCursor()
                .font(.system(size: 11, weight: .medium))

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
                    ForEach(categories, id: \.self) { category in
                        let categoryItems = items(in: category)
                        Section {
                            ForEach(categoryItems) { item in
                                ScanResultRow(item: item) { viewModel.toggle(item) }
                            }
                        } header: {
                            categoryHeader(category)
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
    }

    private var categories: [CleanupCategory] {
        CleanupCategory.allCases.filter { category in
            viewModel.filteredItems.contains { $0.category == category }
        }
    }

    private func items(in category: CleanupCategory) -> [CleanupItem] {
        viewModel.filteredItems.filter { $0.category == category }
    }

    private func categoryHeader(_ category: CleanupCategory) -> some View {
        let items = viewModel.items.filter { $0.category == category }
        let selectedCount = items.filter(\.isSelected).count
        return HStack(spacing: 8) {
            SelectionCheckbox(
                state: SelectionCheckbox.state(selected: selectedCount, total: items.count),
                label: category.displayName
            ) {
                viewModel.setSelection(for: category, isSelected: selectedCount < items.count)
            }
            Image(systemName: category.iconName).foregroundColor(category.tintColor)
            Text(LocalizedStringKey(category.displayName)).font(.system(size: 13, weight: .bold))
            Spacer()
            Text(ByteFormatter.format(items.reduce(0) { $0 + $1.size }))
                .font(.system(size: 11))
                .foregroundColor(.msSecondaryLabel)
                .monospacedDigit()
        }
    }

    private func scanMetric(
        _ title: String,
        value: String,
        detail: String,
        icon: String,
        tint: Color
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.msLabel)
                Text(LocalizedStringKey(title))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.msLabel)
                Text(detail)
                    .font(.system(size: 9))
                    .foregroundColor(.msSecondaryLabel)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.msBackground, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(Color.msSeparator.opacity(0.45), lineWidth: 0.5)
        }
    }

    private func startScan() {
        Task { await viewModel.startScan() }
    }
}
