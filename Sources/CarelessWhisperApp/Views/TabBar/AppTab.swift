import SwiftUI

// MARK: - App Tab

/// Tab enumeration for the app's bottom navigation
enum AppTab: String, CaseIterable, Identifiable {
    case record
    case history
    case connect
    case settings

    var id: String { rawValue }

    /// Tab label text
    var label: String {
        switch self {
        case .record: return "Record"
        case .history: return "History"
        case .connect: return "Connect"
        case .settings: return "Settings"
        }
    }

    /// SF Symbol name for inactive state
    var icon: String {
        switch self {
        case .record: return "mic"
        case .history: return "clock.arrow.circlepath"
        case .connect: return "point.3.connected.trianglepath.dotted"
        case .settings: return "gearshape"
        }
    }

    /// SF Symbol name for active state
    var selectedIcon: String {
        switch self {
        case .record: return "mic.fill"
        case .history: return "clock.arrow.circlepath"
        case .connect: return "point.3.connected.trianglepath.dotted"
        case .settings: return "gearshape.fill"
        }
    }

    /// Whether this tab is enabled
    var isEnabled: Bool {
        switch self {
        case .record, .history, .connect, .settings:
            return true
        }
    }

    /// Short availability note for disabled destinations
    var availabilityNote: String? {
        switch self {
        case .record, .history, .connect, .settings:
            return nil
        }
    }
}
