import SwiftUI

// MARK: - Layout Mode

/// Adaptive layout mode for responsive design
enum LayoutMode {
    /// Mini recorder mode used for the Voice Memos-style default shell.
    case mini
    /// Compact mode - single column layout (width < 900pt)
    case compact
    /// Regular mode - full-width layout (width >= 900pt)
    case regular
}

/// Top-level shell mode for switching between the mini recorder and the full workspace.
enum AppViewMode: String {
    case mini
    case full
}

// MARK: - Environment Key

struct LayoutModeKey: EnvironmentKey {
    static let defaultValue: LayoutMode = .mini
}

extension EnvironmentValues {
    var layoutMode: LayoutMode {
        get { self[LayoutModeKey.self] }
        set { self[LayoutModeKey.self] = newValue }
    }
}

// MARK: - View Extension

extension View {
    /// Apply layout mode to view
    func layoutMode(_ mode: LayoutMode) -> some View {
        environment(\.layoutMode, mode)
    }
}
