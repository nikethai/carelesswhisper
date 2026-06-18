import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

// MARK: - Design Tokens

/// macOS-native design tokens using semantic system colors with platform fallbacks.
/// Semantic colors automatically adapt to light/dark mode and user accent color preferences.
enum DesignTokens {
    // MARK: - Colors - Primary

    /// System accent color (respects user preference)
    #if os(macOS)
    static let primaryBrand = Color(nsColor: .controlAccentColor)
    #else
    static let primaryBrand = Color.blue
    #endif

    /// Window background
    #if os(macOS)
    static let backgroundLight = Color(nsColor: .windowBackgroundColor)
    #else
    static let backgroundLight = Color(hex: "f8fafc")
    #endif

    // MARK: - Colors - Surface

    /// Control background for card surfaces
    #if os(macOS)
    static let surface = Color(nsColor: .controlBackgroundColor)
    #else
    static let surface = Color(hex: "ffffff")
    #endif

    /// Card surface
    #if os(macOS)
    static let cardSurface = Color(nsColor: .controlBackgroundColor)
    #else
    static let cardSurface = Color(hex: "ffffff")
    #endif

    /// Text field / editable area background
    #if os(macOS)
    static let mutedSurface = Color(nsColor: .textBackgroundColor)
    #else
    static let mutedSurface = Color(hex: "f8fafc")
    #endif

    /// Subtle accent-tinted surface (low-opacity accent)
    #if os(macOS)
    static let accentSurface = Color(nsColor: .controlAccentColor).opacity(0.06)
    #else
    static let accentSurface = Color.blue.opacity(0.06)
    #endif

    /// Hero surface for the recording area
    #if os(macOS)
    static let heroSurface = Color(nsColor: .textBackgroundColor)
    #else
    static let heroSurface = Color(hex: "f4f8ff")
    #endif

    /// Recording surface tint (subtle red)
    #if os(macOS)
    static let recordingSurface = Color(nsColor: .systemRed).opacity(0.06)
    #else
    static let recordingSurface = Color.red.opacity(0.06)
    #endif

    /// Success surface tint
    #if os(macOS)
    static let successSurface = Color(nsColor: .systemGreen).opacity(0.08)
    #else
    static let successSurface = Color.green.opacity(0.08)
    #endif

    /// Warning surface tint
    #if os(macOS)
    static let warningSurface = Color(nsColor: .systemOrange).opacity(0.08)
    #else
    static let warningSurface = Color.orange.opacity(0.08)
    #endif

    // MARK: - Colors - Text

    /// Primary label
    #if os(macOS)
    static let primaryText = Color(nsColor: .labelColor)
    #else
    static let primaryText = Color(hex: "1e293b")
    #endif

    /// Secondary label
    #if os(macOS)
    static let secondaryText = Color(nsColor: .secondaryLabelColor)
    #else
    static let secondaryText = Color(hex: "64748b")
    #endif

    /// Tertiary label / placeholder
    #if os(macOS)
    static let tertiaryText = Color(nsColor: .tertiaryLabelColor)
    #else
    static let tertiaryText = Color(hex: "94a3b8")
    #endif

    // MARK: - Colors - Semantic

    /// Success green
    #if os(macOS)
    static let success = Color(nsColor: .systemGreen)
    #else
    static let success = Color.green
    #endif

    /// Warning amber
    #if os(macOS)
    static let warning = Color(nsColor: .systemOrange)
    #else
    static let warning = Color.orange
    #endif

    /// Error red
    #if os(macOS)
    static let error = Color(nsColor: .systemRed)
    #else
    static let error = Color.red
    #endif

    // MARK: - Colors - Borders

    /// System separator
    #if os(macOS)
    static let border = Color(nsColor: .separatorColor)
    #else
    static let border = Color(hex: "e2e8f0")
    #endif

    /// Divider color
    #if os(macOS)
    static let divider = Color(nsColor: .separatorColor)
    #else
    static let divider = Color(hex: "e2e8f0")
    #endif

    /// Accent border (low-opacity accent)
    #if os(macOS)
    static let accentBorder = Color(nsColor: .controlAccentColor).opacity(0.25)
    #else
    static let accentBorder = Color.blue.opacity(0.25)
    #endif

    // MARK: - Layout

    /// Compact breakpoint for adaptive layout (900pt)
    static let compactBreakpoint: CGFloat = 900

    /// Standard padding
    static let standardPadding: CGFloat = 16

    /// Compact shell padding
    static let compactPadding: CGFloat = 12

    /// Compact shell vertical gap between stacked sections
    static let compactSectionSpacing: CGFloat = 8

    /// Card padding
    static let cardPadding: CGFloat = 16

    /// Section spacing
    static let sectionSpacing: CGFloat = 18

    /// Element spacing
    static let elementSpacing: CGFloat = 10

    /// Tab bar height
    static let tabBarHeight: CGFloat = 80

    /// Compact app toolbar height
    static let compactToolbarHeight: CGFloat = 50

    /// Compact bottom control or tab bar height
    static let compactControlBarHeight: CGFloat = 56

    /// Mini recorder toolbar height
    static let miniToolbarHeight: CGFloat = 36

    /// Mini recorder bottom control bar height
    static let miniControlBarHeight: CGFloat = 44

    /// Mini recorder shell padding
    static let miniPadding: CGFloat = 10

    /// Default width for the mini recorder window
    static let miniDefaultWidth: CGFloat = 600

    /// Default height for the mini recorder window
    static let miniDefaultHeight: CGFloat = 700

    /// Default width for the full workspace window
    static let fullDefaultWidth: CGFloat = 1180

    /// Default height for the full workspace window
    static let fullDefaultHeight: CGFloat = 880

    /// Minimum width for the full workspace window
    static let fullMinimumWidth: CGFloat = 960

    /// Minimum height for the full workspace window
    static let fullMinimumHeight: CGFloat = 760

    /// Compact summary header height
    static let compactSummaryHeaderHeight: CGFloat = 40

    /// Minimum comfortable transcript height in compact mode
    static let compactTranscriptMinHeight: CGFloat = 220

    /// Maximum expanded summary height in compact mode
    static let compactSummaryMaxHeight: CGFloat = 200

    /// Hide tab labels below this width to keep the compact shell stable
    static let compactTabLabelBreakpoint: CGFloat = 720

    /// Header height
    static let headerHeight: CGFloat = 64

    /// Toolbar height
    static let toolbarHeight: CGFloat = 68

    /// Maximum comfortable content width
    static let contentMaxWidth: CGFloat = 1280

    // MARK: - Corner Radii

    /// Small corner radius (8pt)
    static let cornerRadiusSmall: CGFloat = 8

    /// Medium corner radius (12pt)
    static let cornerRadiusMedium: CGFloat = 12

    /// Large corner radius (16pt)
    static let cornerRadiusLarge: CGFloat = 16

    /// Full corner radius (for pills/buttons)
    static let cornerRadiusFull: CGFloat = 9999

    // MARK: - Speaker Colors

    /// Fixed palette for color-coding speakers in transcript views.
    /// Six colors chosen for distinctiveness on both light and dark backgrounds.
    #if os(macOS)
    static let speakerColors: [Color] = [
        Color(nsColor: .systemBlue),
        Color(nsColor: .systemOrange),
        Color(nsColor: .systemGreen),
        Color(nsColor: .systemPurple),
        Color(nsColor: .systemPink),
        Color(nsColor: .systemTeal),
    ]
    #else
    static let speakerColors: [Color] = [
        .blue, .orange, .green, .purple, .pink, .teal,
    ]
    #endif

    /// Returns a speaker color for the given index (wraps at 6).
    static func speakerColor(at index: Int) -> Color {
        speakerColors[index % speakerColors.count]
    }

    // MARK: - Shadows

    /// Card shadow color (no-op: native cards use system depth, not custom shadows)
    static let shadowColor = Color.clear

    /// Card shadow (no-op)
    static let cardShadow = (color: shadowColor, radius: CGFloat(0), x: CGFloat(0), y: CGFloat(0))
}

// MARK: - Color Extension

extension Color {
    /// Initialize Color from hex string
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }

        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - View Modifiers

extension View {
    /// Apply card styling with rounded corners and subtle outline.
    /// No custom shadow — macOS provides depth via system materials and window chrome.
    func cardStyle() -> some View {
        self
            .background(DesignTokens.cardSurface)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusLarge))
    }

    /// Apply input field styling
    func inputFieldStyle() -> some View {
        self
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(DesignTokens.mutedSurface)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusMedium))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusMedium)
                    .stroke(DesignTokens.border, lineWidth: 0.5)
            )
    }
}
