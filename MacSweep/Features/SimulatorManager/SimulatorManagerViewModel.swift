import Foundation
import AppKit
import Combine

@MainActor
public final class SimulatorManagerViewModel: ObservableObject {
    public enum ViewState {
        case loading
        case ready
        case unavailable(String)
        case error(String)
    }

    @Published public private(set) var viewState: ViewState = .loading
    @Published public private(set) var groups: [SimulatorRuntimeGroup] = []
    @Published public var searchText: String = ""
    @Published public var showUnavailableRuntimes: Bool = false
    @Published public private(set) var actionInProgressUDID: String?
    @Published public private(set) var isBulkActionRunning: Bool = false
    @Published public private(set) var statusMessage: String?
    @Published public private(set) var statusIsError: Bool = false
    @Published public private(set) var dataSizes: [String: Int64] = [:] // UDID -> bytes

    private let service = XcodeSimulatorService()

    public init() {}

    public var filteredGroups: [SimulatorRuntimeGroup] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return groups.compactMap { group in
            if !showUnavailableRuntimes, (group.runtime?.isAvailable == false) {
                // keep group only if it has any available device
                let availableDevices = group.devices.filter { $0.isAvailable }
                if availableDevices.isEmpty { return nil }
            }

            let devices = group.devices.filter { device in
                if !showUnavailableRuntimes, !device.isAvailable, group.runtime?.isAvailable != false {
                    return false
                }
                guard !query.isEmpty else { return true }
                let haystack = "\(device.name) \(group.title) \(device.state.rawValue) \(device.id)"
                return haystack.localizedCaseInsensitiveContains(query)
            }

            let visibleDevices = showUnavailableRuntimes ? devices : devices.filter { $0.isAvailable || group.runtime?.isAvailable == true }
            guard !visibleDevices.isEmpty else { return nil }
            if query.isEmpty && showUnavailableRuntimes { return group }
            return SimulatorRuntimeGroup(id: group.id, runtime: group.runtime, runtimeIdentifier: group.runtimeIdentifier, devices: devices)
        }
    }

    public var totalDeviceCount: Int {
        groups.reduce(0) { $0 + $1.devices.count }
    }

    public var bootedCount: Int {
        groups.reduce(0) { $0 + $1.devices.filter(\.isBooted).count }
    }

    public var unavailableCount: Int {
        let unavailableDevices = groups.flatMap(\.devices).filter { !$0.isAvailable }
        return unavailableDevices.count
    }

    public func load() async {
        viewState = .loading
        statusMessage = nil
        statusIsError = false
        let available = await service.isAvailable()
        guard available else {
            viewState = .unavailable("Xcode simulators are not available on this Mac. Install Xcode or Xcode Command Line Tools to use this feature.")
            groups = []
            return
        }
        await refresh()
    }

    public func refresh() async {
        do {
            let loaded = try await service.loadRuntimeGroups()
            self.groups = loaded
            self.viewState = .ready
            await computeSizes(for: loaded)
        } catch {
            self.groups = []
            self.viewState = .error(error.localizedDescription)
        }
    }

    private func computeSizes(for groups: [SimulatorRuntimeGroup]) async {
        let devices = groups.flatMap(\.devices)
        // compute off-main
        let sizes: [String: Int64] = await Task.detached(priority: .utility) { [service] in
            var result: [String: Int64] = [:]
            for device in devices {
                result[device.id] = service.deviceDataSize(device)
            }
            return result
        }.value
        self.dataSizes = sizes
    }

    public func boot(_ device: SimulatorDevice) async {
        await runAction(for: device.id, successMessage: "Booted \(device.name).") { [service] in
            try await service.boot(udid: device.id)
            try await service.openSimulatorApp()
        }
    }

    public func shutdown(_ device: SimulatorDevice) async {
        await runAction(for: device.id, successMessage: "Shut down \(device.name).") { [service] in
            try await service.shutdown(udid: device.id)
        }
    }

    public func erase(_ device: SimulatorDevice) async {
        await runAction(for: device.id, successMessage: "Erased \(device.name).") { [service] in
            try await service.erase(udid: device.id)
        }
    }

    public func delete(_ device: SimulatorDevice) async {
        await runAction(for: device.id, successMessage: "Deleted \(device.name).") { [service] in
            try await service.delete(udid: device.id)
        }
    }

    public func shutdownAll() async {
        guard !isBulkActionRunning else { return }
        isBulkActionRunning = true
        defer { isBulkActionRunning = false }
        do {
            try await service.shutdownAll()
            statusMessage = "All simulators shut down."
            statusIsError = false
            await refresh()
        } catch {
            statusMessage = error.localizedDescription
            statusIsError = true
        }
    }

    public func deleteUnavailable() async {
        guard !isBulkActionRunning else { return }
        isBulkActionRunning = true
        defer { isBulkActionRunning = false }
        do {
            let output = try await service.deleteUnavailable()
            statusMessage = output.isEmpty ? "Removed unavailable simulators." : output
            statusIsError = false
            await refresh()
        } catch {
            statusMessage = error.localizedDescription
            statusIsError = true
        }
    }

    public func openSimulatorApp() async {
        do {
            try await service.openSimulatorApp()
        } catch {
            statusMessage = error.localizedDescription
            statusIsError = true
        }
    }

    public func revealData(for device: SimulatorDevice) {
        guard let dataPath = device.dataPath else { return }
        let url = URL(fileURLWithPath: dataPath)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    public func copyUDID(_ device: SimulatorDevice) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(device.id, forType: .string)
        statusMessage = "Copied UDID for \(device.name)."
        statusIsError = false
    }

    private func runAction(for udid: String, successMessage: String, operation: @escaping () async throws -> Void) async {
        guard actionInProgressUDID == nil, !isBulkActionRunning else { return }
        actionInProgressUDID = udid
        statusMessage = nil
        defer { actionInProgressUDID = nil }
        do {
            try await operation()
            statusMessage = successMessage
            statusIsError = false
            await refresh()
        } catch {
            statusMessage = error.localizedDescription
            statusIsError = true
        }
    }
}
