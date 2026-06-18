import SwiftUI

@MainActor
struct MiniRecorderView: View {
    @ObservedObject var viewModel: AppViewModel
    @ObservedObject var settings: SettingsStore
    let onOpenSettings: () -> Void
    let onOpenConnect: () -> Void
    let onOpenFullView: () -> Void

    @State private var viewportHeight: CGFloat = 0
    @State private var contentBottomY: CGFloat = 0
    @State private var isSummaryPresented = false
    @State private var isFollowingTranscript = true
    @State private var isProgrammaticScrollInFlight = false

    private let transcriptBottomID = "mini-transcript-bottom"
    private let followThreshold: CGFloat = 140

    var body: some View {
        VStack(spacing: 0) {
            MiniToolbar(
                viewModel: viewModel,
                onOpenSettings: onOpenSettings,
                onOpenConnect: onOpenConnect,
                onOpenFullView: onOpenFullView
            )

            transcriptPane

            MiniControlBar(
                viewModel: viewModel,
                settings: settings,
                onShowSummary: { isSummaryPresented = true }
            )
        }
        .background(DesignTokens.backgroundLight)
        .sheet(isPresented: $isSummaryPresented) {
            NavigationStack {
                MiniSummarySheet(viewModel: viewModel)
            }
            .frame(minWidth: 460, minHeight: 320)
        }
        .onChange(of: viewModel.summaryPreview) { oldValue, newValue in
            if oldValue != newValue && !newValue.isEmpty {
                isSummaryPresented = true
            }
        }
    }

    private var transcriptPane: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .bottomTrailing) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        TranscriptContentView(
                            viewModel: viewModel,
                            minHeight: 260,
                            padding: EdgeInsets(
                                top: 8, leading: DesignTokens.miniPadding, bottom: 8,
                                trailing: DesignTokens.miniPadding),
                            emptyTitle: "Start recording to begin",
                            emptyMessage:
                                "The live transcript will appear here and stay pinned to the latest content.",
                            emptySystemImage: "waveform.and.mic"
                        )

                        GeometryReader { geometry in
                            Color.clear
                                .preference(
                                    key: MiniTranscriptContentBottomKey.self,
                                    value: geometry.frame(in: .named("mini-transcript-scroll")).maxY
                                )
                        }
                        .frame(height: 1)
                        .id(transcriptBottomID)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .coordinateSpace(name: "mini-transcript-scroll")
                .background(
                    GeometryReader { geometry in
                        Color.clear
                            .preference(
                                key: MiniTranscriptViewportHeightKey.self,
                                value: geometry.size.height)
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DesignTokens.backgroundLight)
                .onPreferenceChange(MiniTranscriptViewportHeightKey.self) { value in
                    Task { @MainActor in
                        viewportHeight = value
                        updateFollowingState()
                    }
                }
                .onPreferenceChange(MiniTranscriptContentBottomKey.self) { value in
                    Task { @MainActor in
                        contentBottomY = value
                        updateFollowingState()
                    }
                }
                .onAppear {
                    snapToBottom(with: proxy, animated: false)
                }
                .onChange(of: viewModel.segments.count) { _, _ in
                    guard isFollowingTranscript else { return }
                    snapToBottom(with: proxy)
                }
                .onChange(of: viewModel.rawTranscriptText) { _, _ in
                    guard isFollowingTranscript else { return }
                    snapToBottom(with: proxy)
                }

                if shouldShowScrollToBottomButton {
                    Button {
                        snapToBottom(with: proxy)
                    } label: {
                        Label("Scroll to latest", systemImage: "arrow.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(DesignTokens.primaryText)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(DesignTokens.surface)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(DesignTokens.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 12)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }

    private var shouldShowScrollToBottomButton: Bool {
        !isFollowingTranscript && !viewModel.rawTranscriptText.isEmpty
    }

    private func updateFollowingState() {
        let distanceFromBottom = max(0, contentBottomY - viewportHeight)
        let isNearBottom = distanceFromBottom <= followThreshold

        if isNearBottom {
            isFollowingTranscript = true
        } else if !isProgrammaticScrollInFlight {
            isFollowingTranscript = false
        }
    }

    private func snapToBottom(with proxy: ScrollViewProxy, animated: Bool = true) {
        isFollowingTranscript = true
        isProgrammaticScrollInFlight = true
        let action = {
            proxy.scrollTo(transcriptBottomID, anchor: .bottom)
        }

        if animated {
            withAnimation(.easeOut(duration: 0.2), action)
        } else {
            action()
        }

        // Clear the guard after the animation completes (0.2s) plus a safety margin.
        // Using DispatchQueue.main.async alone would fire on the next run loop — too early,
        // causing preference updates mid-animation to disengage following.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            isProgrammaticScrollInFlight = false
        }
    }
}

@MainActor
private struct MiniSummarySheet: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Meeting Summary")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(DesignTokens.primaryText)

                    Text(
                        viewModel.isFinalizing
                            ? "Summary generation is still in progress."
                            : "Review the latest generated summary for this session."
                    )
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DesignTokens.secondaryText)
                }

                Spacer(minLength: 8)

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(DesignTokens.secondaryText)
                        .frame(width: 30, height: 30)
                        .background(DesignTokens.mutedSurface)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(DesignTokens.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .keyboardShortcut("w", modifiers: .command)

                Button("Done") {
                    dismiss()
                }
                .buttonStyle(SecondaryButtonStyle())
            }

            ScrollView {
                SummaryContentView(
                    viewModel: viewModel,
                    minHeight: 220,
                    padding: EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)
                )
            }
            .background(DesignTokens.mutedSurface)
            .clipShape(
                RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusMedium, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusMedium, style: .continuous)
                    .stroke(DesignTokens.border, lineWidth: 1)
            )

            if !viewModel.integrationStatus.isEmpty {
                StatusBadge(
                    text: viewModel.integrationStatus, tone: .accent,
                    systemImage: "point.3.connected.trianglepath.dotted")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(DesignTokens.backgroundLight)
    }
}

private struct MiniTranscriptViewportHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct MiniTranscriptContentBottomKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
