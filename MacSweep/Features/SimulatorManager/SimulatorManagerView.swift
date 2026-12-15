import SwiftUI

public struct SimulatorManagerView: View {
    @StateObject private var viewModel = SimulatorManagerViewModel()
    @State private var devicePendingDelete: SimulatorDevice?
    @State private var devicePendingErase: SimulatorDevice?
    @State private var showDeleteUnavailableConfirm = false

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            switch viewModel.viewState {
            case .loading:
                LoadingView(title: "Loading Xcode Simulators...", subtitle: "Reading runtimes and devices from CoreSimulator")
            case .unavailable(let message):
                EmptyStateView(
                    title: "Xcode Simulators Unavailable",
                    subtitle: message,
                    iconName: "xmark.circle",
                    buttonTitle: "Refresh",
                    buttonAction: { Task { await viewModel.load() } }
                )
            case .error(let message):
                ErrorView(message: message) {
                    Task { await viewModel.load() }
                }
            case .ready:
                readyContent
            }
        }
        .task {
            await viewModel.load()
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Xcode Simulators")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.msLabel)
                    Text("Manage iOS, watchOS, tvOS, and visionOS simulator devices and runtimes")
                        .font(.system(size: 12))
                        .foregroundColor(.msSecondaryLabel)
                }

                Spacer()

                SecondaryButton(title: "Open Simulator", iconName: "play.rectangle") {
                    Task { await viewModel.openSimulatorApp() }
                }
                .disabled(viewModel.isBulkActionRunning)

                SecondaryButton(title: "Refresh", iconName: "arrow.clockwise") {
                    Task { await viewModel.refresh() }
                }
                .disabled(viewModel.isBulkActionRunning)
            }

            HStack(spacing: 10) {
                FilterField(text: $viewModel.searchText, placeholder: "Filter by device, runtime, state, or UDID")
                    .frame(maxWidth: 360)

                Toggle("Show unavailable", isOn: $viewModel.showUnavailableRuntimes)
                    .toggleStyle(.switch)
                    .controlSize(.small)

                Spacer()

                if viewModel.bootedCount > 0 {
                    Button("Shut Down All") {
                        Task { await viewModel.shutdownAll() }
                    }
                    .buttonStyle(.bordered)
                    .pointerCursor()
                    .disabled(viewModel.isBulkActionRunning)
                }

                if viewModel.unavailableCount > 0 {
                    Button("Delete Unavailable") {
                        showDeleteUnavailableConfirm = true
                    }
                    .buttonStyle(.bordered)
                    .pointerCursor()
                    .disabled(viewModel.isBulkActionRunning)
                }
            }

            if let status = viewModel.statusMessage {
                HStack(spacing: 8) {
                    Image(systemName: viewModel.statusIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundColor(viewModel.statusIsError ? .orange : .green)
                    Text(status)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(viewModel.statusIsError ? .orange : .msSecondaryLabel)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background((viewModel.statusIsError ? Color.orange : Color.green).opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(16)
        .background(Color.msSecondaryBackground)
    }

    private var readyContent: some View {
        Group {
            if viewModel.groups.isEmpty {
                EmptyStateView(
                    title: "No Simulators Found",
                    subtitle: "No simulator devices or runtimes were reported by xcrun simctl. You can create devices in Xcode's Devices and Simulators window.",
                    iconName: "iphone.slash",
                    buttonTitle: "Refresh",
                    buttonAction: { Task { await viewModel.refresh() } }
                )
            } else if viewModel.filteredGroups.isEmpty {
                EmptyStateView(
                    title: "No Matching Simulators",
                    subtitle: "No devices match “\(viewModel.searchText)”. Try a different name, runtime, or state.",
                    iconName: "line.3.horizontal.decrease.circle",
                    buttonTitle: "Clear Search",
                    buttonAction: { viewModel.searchText = "" }
                )
            } else {
                VStack(spacing: 0) {
                    summaryBar
                    Divider()
                    List {
                        ForEach(viewModel.filteredGroups) { group in
                            Section {
                                ForEach(group.devices) { device in
                                    SimulatorDeviceRow(
                                        device: device,
                                        runtimeTitle: group.title,
                                        size: viewModel.dataSizes[device.id] ?? 0,
                                        isBusy: viewModel.actionInProgressUDID == device.id || viewModel.isBulkActionRunning,
                                        onBoot: { Task { await viewModel.boot(device) } },
                                        onShutdown: { Task { await viewModel.shutdown(device) } },
                                        onErase: { devicePendingErase = device },
                                        onDelete: { devicePendingDelete = device },
                                        onReveal: { viewModel.revealData(for: device) },
                                        onCopyUDID: { viewModel.copyUDID(device) }
                                    )
                                }
                            } header: {
                                runtimeHeader(group)
                            }
                        }
                    }
                    .listStyle(.inset)
                }
            }
        }
        .sheet(item: $devicePendingDelete) { device in
            ConfirmationDialog(
                title: "Delete Simulator?",
                message: "Delete \"\(device.name)\" (\(device.runtimeDisplayName))? This removes the simulator device and its data. You can recreate it later from Xcode.",
                confirmTitle: "Delete Simulator",
                isDestructive: true,
                onConfirm: {
                    devicePendingDelete = nil
                    Task { await viewModel.delete(device) }
                },
                onCancel: { devicePendingDelete = nil }
            )
        }
        .sheet(item: $devicePendingErase) { device in
            ConfirmationDialog(
                title: "Erase Simulator Content?",
                message: "Erase all content and settings for \"\(device.name)\"? Installed apps and data inside this simulator will be removed, but the device itself will remain.",
                confirmTitle: "Erase Content & Settings",
                isDestructive: true,
                onConfirm: {
                    devicePendingErase = nil
                    Task { await viewModel.erase(device) }
                },
                onCancel: { devicePendingErase = nil }
            )
        }
        .sheet(isPresented: $showDeleteUnavailableConfirm) {
            ConfirmationDialog(
                title: "Delete Unavailable Simulators?",
                message: "Remove simulators that are no longer supported by installed runtimes? This cleans up stale CoreSimulator devices and can free disk space.",
                confirmTitle: "Delete Unavailable",
                isDestructive: true,
                onConfirm: {
                    showDeleteUnavailableConfirm = false
                    Task { await viewModel.deleteUnavailable() }
                },
                onCancel: { showDeleteUnavailableConfirm = false }
            )
        }
    }

    private var summaryBar: some View {
        HStack(spacing: 16) {
            statChip(title: "Runtimes", value: "\(viewModel.filteredGroups.count)", icon: "shippingbox", color: .blue)
            statChip(title: "Devices", value: "\(viewModel.filteredGroups.reduce(0) { $0 + $1.devices.count })", icon: "iphone", color: .msAccent)
            statChip(title: "Booted", value: "\(viewModel.bootedCount)", icon: "play.circle.fill", color: .green)
            statChip(title: "Unavailable", value: "\(viewModel.unavailableCount)", icon: "exclamationmark.triangle", color: .orange)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func statChip(title: String, value: String, icon: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .foregroundColor(color)
            Text(value)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.msLabel)
                .monospacedDigit()
            Text(title)
                .font(.system(size: 11))
                .foregroundColor(.msSecondaryLabel)
        }
    }

    private func runtimeHeader(_ group: SimulatorRuntimeGroup) -> some View {
        HStack(spacing: 8) {
            Image(systemName: runtimeIcon(for: group.runtime?.platform ?? group.title))
                .foregroundColor(.msAccent)
            Text(group.title)
                .font(.system(size: 12, weight: .bold))
            if let runtime = group.runtime {
                if !runtime.isAvailable {
                    Text("Unavailable")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.orange)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.12), in: Capsule())
                }
                if !runtime.buildVersion.isEmpty {
                    Text("Build \(runtime.buildVersion)")
                        .font(.system(size: 10))
                        .foregroundColor(.msSecondaryLabel)
                }
            } else {
                Text("Runtime details unavailable")
                    .font(.system(size: 10))
                    .foregroundColor(.msSecondaryLabel)
            }
            Spacer()
            Text("\(group.devices.count) device\(group.devices.count == 1 ? "" : "s")")
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.msSecondaryLabel)
        }
    }

    private func runtimeIcon(for platform: String) -> String {
        let p = platform.lowercased()
        if p.contains("watch") { return "applewatch" }
        if p.contains("tv") { return "appletv" }
        if p.contains("vision") || p.contains("xros") { return "visionpro" }
        return "iphone"
    }
}

private struct SimulatorDeviceRow: View {
    let device: SimulatorDevice
    let runtimeTitle: String
    let size: Int64
    let isBusy: Bool
    let onBoot: () -> Void
    let onShutdown: () -> Void
    let onErase: () -> Void
    let onDelete: () -> Void
    let onReveal: () -> Void
    let onCopyUDID: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(device.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.msLabel)
                    Text(device.state.rawValue)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(statusColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(statusColor.opacity(0.12), in: Capsule())
                    if !device.isAvailable {
                        Text("Unavailable")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.orange)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.12), in: Capsule())
                    }
                }
                HStack(spacing: 8) {
                    Text(device.id)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.msSecondaryLabel)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if size > 0 {
                        Text("•")
                            .foregroundColor(.msSecondaryLabel)
                        Text(ByteFormatter.format(size))
                            .font(.system(size: 10))
                            .foregroundColor(.msSecondaryLabel)
                    }
                }
            }

            Spacer()

            if isBusy {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 20, height: 20)
            }

            HStack(spacing: 8) {
                if device.isBooted {
                    Button("Shut Down", action: onShutdown)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .pointerCursor()
                } else {
                    Button("Boot", action: onBoot)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .pointerCursor()
                        .disabled(!device.isAvailable)
                }

                Menu {
                    Button("Boot") { onBoot() }.disabled(device.isBooted || !device.isAvailable)
                    Button("Shut Down") { onShutdown() }.disabled(!device.isBooted)
                    Divider()
                    Button("Erase Content & Settings…", role: .destructive) { onErase() }
                    Button("Delete Simulator…", role: .destructive) { onDelete() }
                    Divider()
                    Button("Show Data in Finder") { onReveal() }.disabled(device.dataPath == nil)
                    Button("Copy UDID") { onCopyUDID() }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 14, weight: .medium))
                }
                .menuStyle(.borderlessButton)
                .frame(width: 24)
                .pointerCursor()
                .disabled(isBusy)
            }
            .disabled(isBusy)
        }
        .padding(.vertical, 4)
        .opacity(device.isAvailable ? 1 : 0.75)
    }

    private var statusColor: Color {
        switch device.state {
        case .booted: return .green
        case .shutdown: return .secondary
        case .shuttingDown, .booting: return .orange
        case .unknown: return .gray
        }
    }
}
