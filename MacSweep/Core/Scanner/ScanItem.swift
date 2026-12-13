import Foundation

/// Raw item discovered during scanning, before safety validation.
/// This is the Scanner's output type, distinct from the validated CleanupItem.
public nonisolated struct ScanItem: Sendable {
    public let url: URL
    public let name: String?
    public let size: Int64
    public let category: CleanupCategory
    public let risk: CleanupRisk?
    public let isDirectory: Bool
    public let modificationDate: Date

    public init(
        url: URL,
        name: String? = nil,
        size: Int64,
        category: CleanupCategory,
        risk: CleanupRisk? = nil,
        isDirectory: Bool,
        modificationDate: Date
    ) {
        self.url = url
        self.name = name
        self.size = size
        self.category = category
        self.risk = risk
        self.isDirectory = isDirectory
        self.modificationDate = modificationDate
    }

    /// Converts this raw scan item to a validated CleanupItem.
    public func toCleanupItem(risk: CleanupRisk? = nil) -> CleanupItem {
        CleanupItem(
            url: url,
            name: name,
            size: size,
            category: category,
            risk: risk ?? self.risk,
            isDirectory: isDirectory,
            modificationDate: modificationDate
        )
    }
}
