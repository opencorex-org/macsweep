import SwiftUI
import Combine
import AppKit

@MainActor
public final class LargeFilesViewModel: ObservableObject {
    @Published public private(set) var isScanning: Bool = false
    @Published public private(set) var isCleaning: Bool = false
    @Published public private(set) var progress: LargeFileScanProgress?
    @Published public private(set) var scanResult: LargeFileScanResult?
    @Published public var files: [LargeFile] = []
    @Published public var filterText: String = ""
    @Published public var thresholdInMB: Int64 {
        didSet {
            UserDefaults.standard.set(Int(thresholdInMB), forKey: "largeFileThresholdMB")
        }
    }
    @Published public private(set) var lastActionMessage: String?
    @Published public private(set) var managementFailures: [String] = []

    private let service: LargeFileService

    /// Files matching the current search text, or every file when the search is empty.
    public var filteredFiles: [LargeFile] {
        let query = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return files }
        return files.filter {
            $0.name.localizedCaseInsensitiveContains(query)
                || $0.directoryPath.localizedCaseInsensitiveContains(query)
                || $0.fileType.localizedCaseInsensitiveContains(query)
        }
    }

    public var selectedBytes: Int64 {
        files.filter(\.isSelected).reduce(0) { $0 + $1.size }
    }

    public var selectedCount: Int {
        files.filter(\.isSelected).count
    }

    public var totalBytes: Int64 {
        files.reduce(0) { $0 + $1.size }
    }

    public init(service: LargeFileService = LargeFileService()) {
        self.service = service
        let storedThreshold = UserDefaults.standard.object(forKey: "largeFileThresholdMB") as? NSNumber
        self.thresholdInMB = storedThreshold?.int64Value ?? 100
    }

    public func scanLargeFiles(exclusions: ExclusionService? = nil) async {
        guard !isScanning else { return }
        isScanning = true
        files = []
        scanResult = nil
        filterText = ""
        lastActionMessage = nil
        managementFailures = []

        let rootsCount = FileAccessManager.shared.scannableRoots.count
        progress = LargeFileScanProgress(
            currentPath: "Preparing scan…",
            scannedFilesCount: 0,
            foundFilesCount: 0,
            foundBytes: 0,
            completedRootsCount: 0,
            totalRootsCount: rootsCount
        )

        // The picker is labelled in decimal MB, so use decimal bytes as well.
        let thresholdBytes = thresholdInMB * 1_000_000
        let result = await service.findLargeFiles(threshold: thresholdBytes) { [weak self] progress in
            Task { @MainActor in
                self?.progress = progress
            }
        }
        self.scanResult = result
        self.files = result.files.filter { exclusions?.contains($0.url) != true }
        self.isScanning = false
    }

    public func selectAll() {
        guard selectedCount != files.count else { return }
        var updated = files
        for index in updated.indices {
            updated[index].isSelected = true
        }
        files = updated
    }

    public func deselectAll() {
        guard selectedCount != 0 else { return }
        var updated = files
        for index in updated.indices {
            updated[index].isSelected = false
        }
        files = updated
    }

    public func toggleFileSelection(_ file: LargeFile) {
        guard let index = files.firstIndex(where: { $0.id == file.id }) else { return }
        var updated = files
        updated[index].isSelected.toggle()
        files = updated
    }

    public func removeSelectedFiles(history: CleanupHistoryService? = nil, notifications: NotificationService? = nil) async {
        guard !isCleaning, selectedCount > 0 else { return }
        isCleaning = true

        let started = Date()
        var idsToRemove: [UUID] = []
        var reclaimed: Int64 = 0
        var failures: [String] = []
        for file in files where file.isSelected {
            do {
                _ = try TrashService.moveToTrash(file.url)
                idsToRemove.append(file.id)
                reclaimed += file.size
            } catch {
                failures.append("\(file.name): \(error.localizedDescription)")
            }
        }
        files.removeAll { idsToRemove.contains($0.id) }
        managementFailures = failures
        lastActionMessage = idsToRemove.isEmpty
            ? "No files were moved to Trash."
            : "Moved \(idsToRemove.count) file\(idsToRemove.count == 1 ? "" : "s") to Trash."
        let result = CleanResult(totalItemsProcessed: idsToRemove.count + failures.count, successCount: idsToRemove.count, failureCount: failures.count, totalBytesReclaimed: reclaimed, duration: Date().timeIntervalSince(started))
        history?.record(source: "Large Files", result: result)
        notifications?.send(title: "Large file cleanup finished", body: "Moved \(idsToRemove.count) files to Trash and reclaimed \(ByteFormatter.format(reclaimed)).")
        isCleaning = false
    }

    public func revealInFinder(_ file: LargeFile) {
        NSWorkspace.shared.activateFileViewerSelecting([file.url])
    }

    public func openFile(_ file: LargeFile) {
        NSWorkspace.shared.open(file.url)
    }
}
