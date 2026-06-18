import SwiftUI

struct HamburgerMenu: View {
    let appViewMode: AppViewMode
    let onOpenSettings: () -> Void
    let onOpenConnect: () -> Void
    let onToggleViewMode: () -> Void

    var body: some View {
        Menu {
            Button(action: onOpenSettings) {
                Label("Settings", systemImage: "gearshape")
            }

            Button(action: onOpenConnect) {
                Label("Connect", systemImage: "link")
            }

            Divider()

            Button(action: onToggleViewMode) {
                Label(toggleLabel, systemImage: toggleSystemImage)
            }
            .keyboardShortcut("v", modifiers: [.command, .shift])
        } label: {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(DesignTokens.primaryText)
                .frame(width: 28, height: 28)
                .background(DesignTokens.mutedSurface)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(DesignTokens.border, lineWidth: 1)
                )
        }
        .menuStyle(.borderlessButton)
        .buttonStyle(.plain)
    }

    private var toggleLabel: String {
        appViewMode == .mini ? "Full View" : "Mini View"
    }

    private var toggleSystemImage: String {
        appViewMode == .mini ? "rectangle.expand.vertical" : "rectangle.compress.vertical"
    }
}
