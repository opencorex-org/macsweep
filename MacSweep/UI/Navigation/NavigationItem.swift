import SwiftUI

public enum NavigationGroup: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case cleanup = "Cleanup"
    case tools = "Tools"
    case preferences = "Preferences"

    public var id: String { rawValue }
}

public enum NavigationItem: String, CaseIterable, Identifiable, Hashable, Sendable {
    case dashboard
    case optimise
    case activityLog
    case insights
    case fullScan
    case smartScan
    case storageAnalyzer
    case duplicates
    case largeFiles
    case developerCleaner
    case startupItems
    case uninstaller
    case privacy
    case appMover
    case storageManager
    case xcodeSimulators
    case settings

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dashboard: return "Dashboard"
        case .optimise: return "Recommendations"
        case .activityLog: return "Activity Log"
        case .insights: return "Insights"
        case .fullScan: return "Full Scan"
        case .smartScan: return "Smart Scan"
        case .storageAnalyzer: return "Storage Analyzer"
        case .duplicates: return "Duplicates Finder"
        case .largeFiles: return "Large Files"
        case .developerCleaner: return "Developer Cleaner"
        case .startupItems: return "Startup Items"
        case .uninstaller: return "App Uninstaller"
        case .privacy: return "Privacy Cleaner"
        case .appMover: return "App Mover"
        case .storageManager: return "Storage Manager"
        case .xcodeSimulators: return "Xcode Simulators"
        case .settings: return "Settings"
        }
    }

    public var iconName: String {
        switch self {
        case .dashboard: return "gauge.medium"
        case .optimise: return "lightbulb.fill"
        case .activityLog: return "clock.arrow.circlepath"
        case .insights: return "waveform.path.ecg.rectangle.fill"
        case .fullScan: return "magnifyingglass.circle.fill"
        case .smartScan: return "sparkles"
        case .storageAnalyzer: return "chart.pie.fill"
        case .duplicates: return "doc.on.doc.fill"
        case .largeFiles: return "doc.badge.arrow.up.fill"
        case .developerCleaner: return "hammer.fill"
        case .startupItems: return "bolt.fill"
        case .uninstaller: return "trash.square.fill"
        case .privacy: return "hand.raised.fill"
        case .appMover: return "externaldrive.badge.plus"
        case .storageManager: return "externaldrive.fill"
        case .xcodeSimulators: return "iphone.gen3"
        case .settings: return "gearshape.fill"
        }
    }

    public var group: NavigationGroup {
        switch self {
        case .dashboard, .optimise, .activityLog, .insights: return .overview
        case .fullScan, .smartScan, .developerCleaner, .privacy: return .cleanup
        case .storageAnalyzer, .duplicates, .largeFiles, .startupItems, .uninstaller, .appMover, .storageManager, .xcodeSimulators: return .tools
        case .settings: return .preferences
        }
    }
}
