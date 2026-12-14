import SwiftUI

public struct OptimiseView: View {
    @StateObject private var viewModel: OptimiseViewModel
    @State private var showingConfirmation = false

    public init(environment: AppEnvironment) {
        _viewModel = StateObject(wrappedValue: OptimiseViewModel(environment: environment))
    }

    public var body: some View {
        Group {
            if viewModel.isScanning {
                ScanProgressView(
                    progress: viewModel.scanProgress,
                    onStop: viewModel.stopScan
                )
            } else if viewModel.isCleaning {
                CleaningProgressView(
                    progress: viewModel.cleanProgress,
                    title: "Applying Recommendations",
                    subtitle: "Removing safety-approved clutter while protecting system and personal files…"
                )
            } else if let result = viewModel.lastCleanResult {
                ScanSummaryView(result: result, verifiedBytesFreed: viewModel.verifiedBytesFreed) {
                    Task { await viewModel.analyse() }
                }
            } else if !viewModel.hasAnalysed {
                welcomeView
            } else if viewModel.items.isEmpty {
                EmptyStateView(
                    title: "No Recommendations Right Now",
                    subtitle: "No safety-approved cleanup opportunities were found.",
                    iconName: "checkmark.seal.fill",
                    buttonTitle: "Check Again",
                    buttonAction: { Task { await viewModel.analyse() } }
                )
            } else {
                recommendationsView
            }
        }
        .sheet(isPresented: $showingConfirmation) {
            ConfirmationDialog(
                title: "Clean Recommended Items?",
                message: "This will permanently remove \(viewModel.selectedCount) safety-approved items totalling \(ByteFormatter.format(viewModel.selectedBytes)). Protected, excluded, and ignored items remain untouched.",
                confirmTitle: "Clean \(ByteFormatter.format(viewModel.selectedBytes))",
                isDestructive: true,
                onConfirm: {
                    showingConfirmation = false
                    Task { await viewModel.cleanSelected() }
                },
                onCancel: { showingConfirmation = false }
            )
        }
    }

    private var welcomeView: some View {
        VStack(spacing: 24) {
            Spacer()
            ZStack {
                Circle()
                    .fill(Color.msAccent.opacity(0.12))
                    .frame(width: 96, height: 96)
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 42, weight: .light))
                    .foregroundColor(.msAccent)
            }

            VStack(spacing: 7) {
                Text("Storage Recommendations")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.msLabel)
                Text("Analyse every supported cleanup source and show only safety-approved actions. Use Full Scan when you want the complete review.")
                    .font(.system(size: 13))
                    .foregroundColor(.msSecondaryLabel)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 620)
            }

            HStack(spacing: 12) {
                featureCard("Safe Results Only", icon: "checkmark.shield.fill", tint: .green)
                featureCard("Preselected for You", icon: "checkmark.circle.fill", tint: .blue)
                featureCard("All Cleanup Sources", icon: "square.grid.2x2.fill", tint: .purple)
            }
            .frame(maxWidth: 620)

            PrimaryButton(title: "Find Recommendations", iconName: "lightbulb.fill") {
                Task { await viewModel.analyse() }
            }
            Spacer()
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var recommendationsView: some View {
        VStack(spacing: 0) {
            VStack(spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Safe Recommendations")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.msLabel)
                        Text("Only safety-approved cleanup items are shown here. Use Full Scan for the complete review.")
                            .font(.system(size: 11))
                            .foregroundColor(.msSecondaryLabel)
                    }
                    Spacer()
                    SecondaryButton(title: "Check Again", iconName: "arrow.clockwise") {
                        Task { await viewModel.analyse() }
                    }
                    PrimaryButton(
                        title: "Clean \(ByteFormatter.format(viewModel.selectedBytes))",
                        iconName: "checkmark.shield.fill"
                    ) {
                        showingConfirmation = true
                    }
                    .disabled(viewModel.selectedCount == 0)
                    .pointerCursor()
                }

                HStack(spacing: 12) {
                    metricCard("Safe to Clean", value: ByteFormatter.format(viewModel.reclaimableBytes), icon: "checkmark.shield.fill", tint: .green)
                    metricCard("Recommendations", value: "\(viewModel.items.count)", icon: "lightbulb.fill", tint: .orange)
                    metricCard("Categories", value: "\(viewModel.categoryCount)", icon: "square.grid.2x2.fill", tint: .purple)
                }

                HStack(spacing: 14) {
                    Button("Select All") { viewModel.selectAll() }.pointerCursor()
                        .disabled(viewModel.selectedCount == viewModel.items.count)
                        .pointerCursor()
                    Button("Deselect All") { viewModel.deselectAll() }.pointerCursor()
                        .disabled(viewModel.selectedCount == 0)
                        .pointerCursor()
                    Spacer()
                    Text("\(viewModel.selectedCount) selected • \(ByteFormatter.format(viewModel.selectedBytes))")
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
                    subtitle: "No recommendations match “\(viewModel.filterText)”. Try a different name, path, or category.",
                    iconName: "line.3.horizontal.decrease.circle",
                    buttonTitle: "Clear Search",
                    buttonAction: { viewModel.filterText = "" }
                )
            } else {
                List {
                    let grouped = Dictionary(grouping: viewModel.filteredItems, by: \.category)
                    ForEach(CleanupCategory.allCases.filter { grouped[$0]?.isEmpty == false }, id: \.self) { category in
                        let categoryItems = grouped[category] ?? []
                        Section {
                            ForEach(categoryItems) { item in
                                ScanResultRow(item: item) { viewModel.toggle(item) }
                            }
                        } header: {
                            OptimiseCategoryHeader(category: category, viewModel: viewModel)
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
    }

    private func featureCard(_ title: String, icon: String, tint: Color) -> some View {
        Label(title, systemImage: icon)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(.msLabel)
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(Color.msSecondaryBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(tint.opacity(0.25), lineWidth: 1)
            }
    }

    private func metricCard(_ title: String, value: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundColor(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(value).font(.system(size: 13, weight: .bold))
                Text(LocalizedStringKey(title)).font(.system(size: 10)).foregroundColor(.msSecondaryLabel)
            }
            Spacer()
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(Color.msBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct OptimiseCategoryHeader: View {
    let category: CleanupCategory
    @ObservedObject var viewModel: OptimiseViewModel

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
                viewModel.setSelection(for: category, isSelected: selectedCount < items.count)
            }
            Image(systemName: category.iconName).foregroundColor(category.tintColor)
            Text(LocalizedStringKey(category.displayName)).font(.system(size: 12, weight: .bold))
            Spacer()
            Text(ByteFormatter.format(items.reduce(0) { $0 + $1.size }))
                .font(.system(size: 11))
                .foregroundColor(.msSecondaryLabel)
                .monospacedDigit()
        }
    }
}
