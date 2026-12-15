import Foundation
import OSLog

public struct SimulatorRuntime: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let version: String
    public let platform: String
    public let isAvailable: Bool
    public let buildVersion: String

    public var displayName: String {
        "\(platform) \(version)"
    }
}

public struct SimulatorDevice: Identifiable, Hashable, Sendable {
    public enum State: String, Sendable {
        case booted = "Booted"
        case shutdown = "Shutdown"
        case shuttingDown = "Shutting Down"
        case booting = "Booting"
        case unknown

        public init(raw: String) {
            self = State(rawValue: raw) ?? .unknown
        }
    }

    public let id: String // UDID
    public let name: String
    public let state: State
    public let isAvailable: Bool
    public let runtimeIdentifier: String
    public let runtimeDisplayName: String
    public let deviceTypeIdentifier: String?
    public let dataPath: String?

    public var isBooted: Bool { state == .booted }
}

public struct SimulatorRuntimeGroup: Identifiable, Sendable {
    public let id: String
    public let runtime: SimulatorRuntime?
    public let runtimeIdentifier: String
    public let devices: [SimulatorDevice]

    public var title: String {
        runtime?.displayName ?? runtimeIdentifier
            .replacingOccurrences(of: "com.apple.CoreSimulator.SimRuntime.", with: "")
            .replacingOccurrences(of: "-", with: " ")
    }
}

public enum SimulatorActionError: LocalizedError {
    case commandFailed(String)
    case simctlUnavailable

    public var errorDescription: String? {
        switch self {
        case .commandFailed(let message):
            return message
        case .simctlUnavailable:
            return "xcrun simctl is not available. Install Xcode Command Line Tools or Xcode to manage simulators."
        }
    }
}

public final class XcodeSimulatorService: Sendable {
    public init() {}

    public func isAvailable() async -> Bool {
        do {
            _ = try await runSimctl(["help"])
            return true
        } catch {
            return false
        }
    }

    public func loadRuntimeGroups() async throws -> [SimulatorRuntimeGroup] {
        async let devicesData = runSimctl(["list", "devices", "--json"])
        async let runtimesData = runSimctl(["list", "runtimes", "--json"])

        let (devicesOutput, runtimesOutput) = try await (devicesData, runtimesData)

        let runtimes = parseRuntimes(from: runtimesOutput)
        let runtimeMap = Dictionary(uniqueKeysWithValues: runtimes.map { ($0.id, $0) })
        let groups = parseDevices(from: devicesOutput, runtimeMap: runtimeMap)

        return groups.sorted { lhs, rhs in
            // Available runtimes first, then name
            let la = lhs.runtime?.isAvailable ?? false
            let ra = rhs.runtime?.isAvailable ?? false
            if la != ra { return la }
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedDescending
        }
    }

    public func boot(udid: String) async throws {
        _ = try await runSimctl(["boot", udid])
    }

    public func shutdown(udid: String) async throws {
        _ = try await runSimctl(["shutdown", udid])
    }

    public func shutdownAll() async throws {
        _ = try await runSimctl(["shutdown", "all"])
    }

    public func erase(udid: String) async throws {
        _ = try await runSimctl(["erase", udid])
    }

    public func delete(udid: String) async throws {
        _ = try await runSimctl(["delete", udid])
    }

    public func deleteUnavailable() async throws -> String {
        let output = try await runSimctl(["delete", "unavailable"])
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func openSimulatorApp() async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", "Simulator"]
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            throw SimulatorActionError.commandFailed("Could not open Simulator.app.")
        }
    }

    public func deviceDataSize(_ device: SimulatorDevice) -> Int64 {
        guard let dataPath = device.dataPath else { return 0 }
        let url = URL(fileURLWithPath: dataPath)
        // synchronous but cheap enough for a handful of devices; caller can offload
        return directorySize(url)
    }

    // MARK: - Parsing

    private func parseRuntimes(from json: String) -> [SimulatorRuntime] {
        guard let data = json.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let runtimes = obj["runtimes"] as? [[String: Any]] else {
            return []
        }

        return runtimes.compactMap { item in
            guard let identifier = item["identifier"] as? String else { return nil }
            let name = item["name"] as? String ?? identifier
            let version = item["version"] as? String ?? ""
            let platform = item["platform"] as? String ?? platformFrom(identifier: identifier, name: name)
            let isAvailable = (item["isAvailable"] as? Bool) ?? ((item["availability"] as? String) == "(available)")
            let buildVersion = item["buildversion"] as? String ?? ""
            return SimulatorRuntime(
                id: identifier,
                name: name,
                version: version,
                platform: platform,
                isAvailable: isAvailable,
                buildVersion: buildVersion
            )
        }
    }

    private func parseDevices(from json: String, runtimeMap: [String: SimulatorRuntime]) -> [SimulatorRuntimeGroup] {
        guard let data = json.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let devices = obj["devices"] as? [String: [[String: Any]]] else {
            return []
        }

        var groups: [SimulatorRuntimeGroup] = []
        for (runtimeIdentifier, deviceList) in devices {
            let runtime = runtimeMap[runtimeIdentifier]
            let mapped: [SimulatorDevice] = deviceList.compactMap { item in
                guard let udid = item["udid"] as? String,
                      let name = item["name"] as? String else { return nil }
                let stateRaw = item["state"] as? String ?? "Unknown"
                let isAvailable: Bool
                if let available = item["isAvailable"] as? Bool {
                    isAvailable = available
                } else if let availability = item["availability"] as? String {
                    isAvailable = availability.contains("(available)")
                } else {
                    // If the runtime itself is unavailable, treat device as unavailable unless stated.
                    isAvailable = runtime?.isAvailable ?? true
                }
                let dataPath = item["dataPath"] as? String
                let deviceTypeIdentifier = item["deviceTypeIdentifier"] as? String
                return SimulatorDevice(
                    id: udid,
                    name: name,
                    state: SimulatorDevice.State(raw: stateRaw),
                    isAvailable: isAvailable,
                    runtimeIdentifier: runtimeIdentifier,
                    runtimeDisplayName: runtime?.displayName ?? runtimeIdentifier,
                    deviceTypeIdentifier: deviceTypeIdentifier,
                    dataPath: dataPath
                )
            }
            .sorted { lhs, rhs in
                if lhs.isBooted != rhs.isBooted { return lhs.isBooted }
                if lhs.isAvailable != rhs.isAvailable { return lhs.isAvailable }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }

            guard !mapped.isEmpty else { continue }
            groups.append(SimulatorRuntimeGroup(
                id: runtimeIdentifier,
                runtime: runtime,
                runtimeIdentifier: runtimeIdentifier,
                devices: mapped
            ))
        }
        return groups
    }

    private func platformFrom(identifier: String, name: String) -> String {
        let source = "\(identifier) \(name)".lowercased()
        if source.contains("ios") { return "iOS" }
        if source.contains("watchos") { return "watchOS" }
        if source.contains("tvos") { return "tvOS" }
        if source.contains("visionos") || source.contains("xros") { return "visionOS" }
        return "Other"
    }

    // MARK: - Process

    private func runSimctl(_ arguments: [String]) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
                process.arguments = ["simctl"] + arguments

                let stdout = Pipe()
                let stderr = Pipe()
                process.standardOutput = stdout
                process.standardError = stderr

                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: SimulatorActionError.simctlUnavailable)
                    return
                }

                process.waitUntilExit()
                let outData = stdout.fileHandleForReading.readDataToEndOfFile()
                let errData = stderr.fileHandleForReading.readDataToEndOfFile()
                let out = String(data: outData, encoding: .utf8) ?? ""
                let err = String(data: errData, encoding: .utf8) ?? ""

                if process.terminationStatus != 0 {
                    let message = err.trimmingCharacters(in: .whitespacesAndNewlines)
                    continuation.resume(throwing: SimulatorActionError.commandFailed(message.isEmpty ? "simctl command failed." : message))
                } else {
                    continuation.resume(returning: out)
                }
            }
        }
    }

    private func directorySize(_ url: URL) -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .fileSizeKey, .isDirectoryKey], options: [], errorHandler: { _, _ in true }) else {
            return 0
        }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            autoreleasepool {
                guard let values = try? fileURL.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey, .isDirectoryKey]),
                      values.isDirectory != true else { return }
                total += Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
            }
        }
        return total
    }
}
