import SwiftUI
import Combine

@MainActor
public final class DuplicatesViewModel: ObservableObject {
    @Published public private(set) var isScanning: Bool = false
    @Published public private(set) var isCleaning: Bool = false
    @Published public var groups: [DuplicateGroup] = []
    @Published public var filterText: String = ""
    @Published public private(set) var hasScanned: Bool = false
    @Published public var selectedDirectories: [URL] = [FileManager.default.homeDirectoryForCurrentUser]

    private let service = DuplicateDetectionService()

    /// Groups containing at least one file that matches the current search text.
    /// Whole groups are kept so file counts and wasted-space totals stay accurate.
    public var filteredGroups: [DuplicateGroup] {
        let query = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return groups }
        return groups.filter { group in
            group.files.contains {
                $0.name.localizedCaseInsensitiveContains(query)
                    || $0.url.path.localizedCaseInsensitiveContains(query)
            }
        }
    }

    public var totalWastedSpace: Int64 {
        groups.reduce(0) { $0 + $1.wastedSpace }
    }

    public var selectedBytesCount: Int64 {
        groups.reduce(0) { groupSum, group in
            let selectedCountInGroup = Int64(group.files.filter(\.isSelected).count)
            return groupSum + (selectedCountInGroup * group.fileSize)
        }
    }

    public var selectedFilesCount: Int {
        groups.reduce(0) { $0 + $1.files.filter(\.isSelected).count }
    }

    public init() {}

    public func scanForDuplicates(exclusions: ExclusionService? = nil) async {
        guard !isScanning else { return }
        isScanning = true
        filterText = ""
        let results = await service.findDuplicates(in: selectedDirectories)
        self.groups = results.compactMap { group in
            var group = group
            group.files.removeAll { exclusions?.contains($0.url) == true }
            return group.files.count > 1 ? group : nil
        }
        self.isScanning = false
        self.hasScanned = true
    }

    public func selectAllExceptNewest() {
        updateSelection { files in
            guard let newestID = files.max(by: { $0.modificationDate < $1.modificationDate })?.id else {
                return files
            }
            return files.map { file in
                var file = file
                file.isSelected = file.id != newestID
                return file
            }
        }
    }

    public func selectAllExceptOldest() {
        updateSelection { files in
            guard let oldestID = files.min(by: { $0.modificationDate < $1.modificationDate })?.id else {
                return files
            }
            return files.map { file in
                var file = file
                file.isSelected = file.id != oldestID
                return file
            }
        }
    }

    public func deselectAll() {
        updateSelection { files in
            files.map { file in
                var file = file
                file.isSelected = false
                return file
            }
        }
    }

    public func setSelection(forGroupID groupID: UUID, isSelected: Bool) {
        guard let groupIndex = groups.firstIndex(where: { $0.id == groupID }) else { return }
        var updated = groups
        for index in updated[groupIndex].files.indices {
            updated[groupIndex].files[index].isSelected = isSelected
        }
        groups = updated
    }

    public func toggleFileSelection(groupID: UUID, fileID: UUID) {
        guard let groupIndex = groups.firstIndex(where: { $0.id == groupID }),
              let fileIndex = groups[groupIndex].files.firstIndex(where: { $0.id == fileID }) else {
            return
        }
        var updated = groups
        updated[groupIndex].files[fileIndex].isSelected.toggle()
        groups = updated
    }

    /// Applies a selection change across every group with a single publish,
    /// so auto-select does not trigger a view update per file.
    private func updateSelection(_ transform: ([DuplicateFile]) -> [DuplicateFile]) {
        var updated = groups
        var changed = false

        for index in updated.indices {
            let files = transform(updated[index].files)
            // DuplicateFile equality compares identity only, so compare the
            // selection flags explicitly to detect real changes.
            let selectionChanged = files.count != updated[index].files.count
                || zip(files, updated[index].files).contains { lhs, rhs in
                    lhs.isSelected != rhs.isSelected
                }
            if selectionChanged {
                updated[index].files = files
                changed = true
            }
        }

        if changed {
            groups = updated
        }
    }

    public func deleteSelectedDuplicates(history: CleanupHistoryService? = nil, notifications: NotificationService? = nil) async {
        guard !isCleaning else { return }
        isCleaning = true

        let started = Date()
        var successCount = 0
        var failureCount = 0
        var reclaimed: Int64 = 0
        for groupIndex in groups.indices {
            var filesToRemove: [UUID] = []
            for file in groups[groupIndex].files where file.isSelected {
                do {
                    _ = try TrashService.moveToTrash(file.url)
                    filesToRemove.append(file.id)
                    successCount += 1
                    reclaimed += groups[groupIndex].fileSize
                } catch {
                    failureCount += 1
                }
            }
            groups[groupIndex].files.removeAll { filesToRemove.contains($0.id) }
        }
        groups.removeAll { $0.files.count <= 1 }
        let result = CleanResult(totalItemsProcessed: successCount + failureCount, successCount: successCount, failureCount: failureCount, totalBytesReclaimed: reclaimed, duration: Date().timeIntervalSince(started))
        history?.record(source: "Duplicates Finder", result: result)
        notifications?.send(title: "Duplicate cleanup finished", body: "Moved \(successCount) files to Trash and reclaimed \(ByteFormatter.format(reclaimed)).")
        isCleaning = false
    }
}
