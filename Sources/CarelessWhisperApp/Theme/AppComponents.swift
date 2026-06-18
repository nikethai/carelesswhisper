import SwiftUI

// MARK: - Shared App Components

enum BadgeTone {
    case accent
    case neutral
    case success
    case warning
    case error

    var foreground: Color {
        switch self {
        case .accent:
            return DesignTokens.primaryBrand
        case .neutral:
            return DesignTokens.secondaryText
        case .success:
            return DesignTokens.success
        case .warning:
            return DesignTokens.warning
        case .error:
            return DesignTokens.error
        }
    }

    var background: Color {
        switch self {
        case .accent:
            return DesignTokens.accentSurface
        case .neutral:
            return DesignTokens.mutedSurface
        case .success:
            return DesignTokens.successSurface
        case .warning:
            return DesignTokens.warningSurface
        case .error:
            return DesignTokens.recordingSurface
        }
    }

    var border: Color {
        switch self {
        case .accent:
            return DesignTokens.accentBorder
        case .neutral:
            return DesignTokens.border
        case .success:
            return DesignTokens.success.opacity(0.2)
        case .warning:
            return DesignTokens.warning.opacity(0.2)
        case .error:
            return DesignTokens.error.opacity(0.15)
        }
    }
}

struct SectionCard<Content: View>: View {
    private let alignment: HorizontalAlignment
    private let spacing: CGFloat
    private let background: Color
    private let content: Content

    init(
        background: Color = DesignTokens.cardSurface,
        alignment: HorizontalAlignment = .leading,
        spacing: CGFloat = 14,
        @ViewBuilder content: () -> Content
    ) {
        self.alignment = alignment
        self.spacing = spacing
        self.background = background
        self.content = content()
    }

    var body: some View {
        VStack(alignment: alignment, spacing: spacing) {
            content
        }
        .padding(DesignTokens.cardPadding)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusLarge))
    }
}

struct StatusBadge: View {
    let text: String
    var tone: BadgeTone = .neutral
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .semibold))
            }

            Text(text)
                .font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(tone.foreground)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(tone.background)
        .clipShape(Capsule())
    }
}

struct MetricBadge: View {
    let label: String
    let value: String
    var tone: BadgeTone = .neutral

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(DesignTokens.tertiaryText)

            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(tone.foreground)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(tone.background)
        .clipShape(Capsule())
    }
}

struct FieldLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .bold))
            .tracking(0.6)
            .foregroundStyle(DesignTokens.secondaryText)
    }
}

// MARK: - Layout Helpers

/// Shared section header used across Record, Settings, and Connect tabs.
struct SectionHeader: View {
    let title: String
    let subtitle: String
    let systemImage: String
    var titleSize: CGFloat = 15
    var subtitleSize: CGFloat = 12

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .foregroundStyle(DesignTokens.primaryBrand)

                Text(title)
                    .font(.system(size: titleSize, weight: .semibold))
                    .foregroundStyle(DesignTokens.primaryText)
            }

            Text(subtitle)
                .font(.system(size: subtitleSize, weight: .medium))
                .foregroundStyle(DesignTokens.secondaryText)
        }
    }
}

/// Shared form field group (label + content) used across views.
struct FormFieldGroup<Content: View>: View {
    let label: String
    var spacing: CGFloat = 6
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            FieldLabel(text: label)
            content
        }
    }
}
