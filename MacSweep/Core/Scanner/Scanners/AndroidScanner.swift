import Foundation
import OSLog

/// Scans Android Studio and Android SDK support files.
///
/// Android Studio caches and logs are safe to regenerate, while SDK components,
/// emulator images, and IDE settings are marked with a higher risk so the
/// Developer Cleaner leaves them unselected until the user explicitly opts in.
/// SDK components are listed individually so users can remove only what they
/// no longer need instead of the entire SDK.
public nonisolated struct AndroidScanner: Sendable {
    private var fileManager: FileManager { .default }

    private struct Target {
        let url: URL
        let name: String
        let risk: CleanupRisk
    }

    private var sdkRoots: [URL] {
        let home = fileManager.homeDirectoryForCurrentUser
        return [
            home.appendingPathComponent("Library/Android/sdk"),
            home.appendingPathComponent("Android/Sdk")
        ]
    }

    /// Android Studio keeps its per-version caches, logs, and settings in
    /// `AndroidStudio<version>` directories under Google's Library folders.
    private var versionedTargets: [Target] {
        let home = fileManager.homeDirectoryForCurrentUser
        let definitions: [(parent: URL, label: String, risk: CleanupRisk)] = [
            (
                home.appendingPathComponent("Library/Caches/Google"),
                "Android Studio Caches",
                .safe
            ),
            (
                home.appendingPathComponent("Library/Logs/Google"),
                "Android Studio Logs",
                .safe
            ),
            (
                home.appendingPathComponent("Library/Application Support/Google"),
                "Android Studio Settings & Plugins",
                .caution
            )
        ]

        return definitions.flatMap { definition in
            guard let entries = try? fileManager.contentsOfDirectory(
                at: definition.parent,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else {
                return [Target]()
            }

            return entries.compactMap { entry -> Target? in
                guard entry.lastPathComponent.hasPrefix("AndroidStudio") else { return nil }
                let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard values?.isDirectory == true, values?.isSymbolicLink != true else { return nil }

                // Keep the IDE version in the name so several installed
                // versions are distinguishable in the result list.
                let version = String(entry.lastPathComponent.dropFirst("AndroidStudio".count))
                let name = version.isEmpty ? definition.label : "\(definition.label) (\(version))"
                return Target(url: entry, name: name, risk: definition.risk)
            }
        }
    }

    /// Lists each installed SDK component separately so users can remove only
    /// the parts they no longer need. The SDK root itself is not offered, which
    /// keeps the parent directory structure intact for reinstalls.
    private var sdkComponentTargets: [Target] {
        var targets: [Target] = []
        var seenPaths = Set<String>()

        for root in sdkRoots {
            guard let entries = try? fileManager.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }

            for entry in entries.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                let component = entry.lastPathComponent
                // License hashes are tiny and needed by the SDK manager; removing
                // them only forces the user to accept licenses again.
                guard component != "licenses" else { continue }

                let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard values?.isDirectory == true, values?.isSymbolicLink != true else { continue }
                guard seenPaths.insert(entry.standardizedFileURL.path).inserted else { continue }

                targets.append(Target(
                    url: entry,
                    name: "Android SDK · \(component)",
                    risk: .caution
                ))
            }
        }

        return targets
    }

    private var miscellaneousTargets: [Target] {
        let home = fileManager.homeDirectoryForCurrentUser
        return [
            Target(
                url: home.appendingPathComponent(".android/avd"),
                name: "Android Emulator Images (AVDs)",
                risk: .high
            ),
            Target(
                url: home.appendingPathComponent(".android/build-cache"),
                name: "Android Build Cache",
                risk: .safe
            ),
            Target(
                url: home.appendingPathComponent(".android/cache"),
                name: "Android SDK Cache",
                risk: .safe
            )
        ]
    }

    @concurrent
    public func scan(onProgress: (@Sendable (String) -> Void)? = nil, control: ScanControl? = nil) async -> [ScanItem] {
        var items: [ScanItem] = []
        var seenPaths = Set<String>()

        for target in sdkComponentTargets + miscellaneousTargets + versionedTargets {
            guard await control?.waitUntilRunnable() ?? !Task.isCancelled else { return items }
            guard fileManager.fileExists(atPath: target.url.path) else { continue }

            let path = target.url.standardizedFileURL.path
            guard seenPaths.insert(path).inserted else { continue }

            onProgress?(target.url.path)
            Logger.scanner.debug("Scanning Android path: \(target.name)")

            let size = await FileEnumerator.directorySize(target.url, onProgress: onProgress, control: control)
            guard size > 0 else { continue }

            let modDate = (try? target.url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                ?? Date.distantPast

            items.append(ScanItem(
                url: target.url,
                name: target.name,
                size: size,
                category: .developerAndroid,
                risk: target.risk,
                isDirectory: true,
                modificationDate: modDate
            ))
        }

        Logger.scanner.info("Android scan complete: \(items.count) items")
        return items
    }
}
