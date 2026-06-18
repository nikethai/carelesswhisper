import SwiftUI

// MARK: - Compact Tab Bar

/// Compact bottom tab bar for the 800x600 shell.
struct CompactTabBar: View {
    @Binding var selectedTab: AppTab
    var showsLabels: Bool = true
    var onSelect: ((AppTab) -> Void)? = nil

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                tabButton(for: tab, showsLabels: showsLabels)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(height: DesignTokens.compactControlBarHeight)
        .background(DesignTokens.surface)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(DesignTokens.divider)
                .frame(height: 1)
        }
    }

    private func tabButton(for tab: AppTab, showsLabels: Bool) -> some View {
        let isActive = selectedTab == tab
        let isDisabled = !tab.isEnabled

        return Button {
            guard tab.isEnabled else { return }

            withAnimation(.easeInOut(duration: 0.18)) {
                if let onSelect {
                    onSelect(tab)
                } else {
                    selectedTab = tab
                }
            }
        } label: {
            VStack(spacing: 3) {
                Capsule()
                    .fill(isActive ? DesignTokens.primaryBrand : Color.clear)
                    .frame(width: 22, height: 3)

                Image(systemName: isActive ? tab.selectedIcon : tab.icon)
                    .font(.system(size: 15, weight: .semibold))

                if showsLabels {
                    Text(tab.label)
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(isActive ? DesignTokens.primaryBrand : DesignTokens.secondaryText)
            .opacity(isDisabled ? 0.45 : 1.0)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .help(tab.availabilityNote ?? tab.label)
    }
}
