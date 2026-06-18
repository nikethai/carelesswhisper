import SwiftUI
import Core

// MARK: - HUD Overlay View

/// Floating live-caption overlay displayed in a dedicated panel window.
/// Pure presentation — all business logic lives in `AppViewModel`.
@MainActor
struct HudOverlayView: View {
    @ObservedObject var viewModel: AppViewModel
    let onDismiss: () -> Void

    @State private var opacity: Double = 0.92
    @State private var isHoveringClose = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            captionContent
            closeControl
        }
        .frame(minWidth: 280, idealWidth: 360, maxWidth: 520, minHeight: 90, maxHeight: 180)
        .opacity(opacity)
        .background(backgroundMaterial)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusMedium))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusMedium)
                .stroke(DesignTokens.border, lineWidth: 0.5)
        )
    }

    // MARK: - Caption Content

    private var captionContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            statusHeader
            transcriptBody
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .padding(.trailing, 24) // clear the close button
    }

    // MARK: - Status Header

    private var statusHeader: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(viewModel.isRecording ? DesignTokens.error : DesignTokens.tertiaryText)
                .frame(width: 7, height: 7)

            Text(viewModel.isRecording ? "Live" : "Paused")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(DesignTokens.secondaryText)

            if !viewModel.lastRouteDescription.isEmpty {
                Text("·")
                    .foregroundStyle(DesignTokens.tertiaryText)
                Text(viewModel.lastRouteDescription)
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(DesignTokens.tertiaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            opacitySlider
        }
    }

    // MARK: - Opacity Slider

    private var opacitySlider: some View {
        HStack(spacing: 2) {
            Image(systemName: "circle.lefthalf.filled")
                .font(.system(size: 8))
                .foregroundStyle(DesignTokens.tertiaryText)

            Slider(value: $opacity, in: 0.3...1.0)
                .frame(width: 48)
                .controlSize(.mini)
        }
    }

    // MARK: - Transcript Body

    @ViewBuilder
    private var transcriptBody: some View {
        if viewModel.segments.allSatisfy({ $0.isSilence }) {
            placeholderText
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(viewModel.segments.filter { !$0.isSilence }, id: \.id) { segment in
                            hudTranscriptRow(segment)
                        }
                    }
                    .id("hud-transcript-bottom")
                }
                .onChange(of: viewModel.segments.count) { _, _ in
                    withAnimation(.easeOut(duration: 0.15)) {
                        proxy.scrollTo("hud-transcript-bottom", anchor: .bottom)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func hudTranscriptRow(_ segment: TranscriptSegment) -> some View {
        let colorIndex = viewModel.speakerColorIndex(for: segment.speakerId)
        let speakerLabel = viewModel.resolvedName(for: segment.speakerId)
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(speakerLabel)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(DesignTokens.speakerColor(at: colorIndex))
                .fixedSize()
            Text(segment.text)
                .font(.system(size: 13, weight: .regular, design: .monospaced))
                .foregroundStyle(DesignTokens.primaryText)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var placeholderText: some View {
        Text("Captions will appear here while recording…")
            .font(.system(size: 13, weight: .regular))
            .foregroundStyle(DesignTokens.tertiaryText)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    // MARK: - Close Control

    private var closeControl: some View {
        Button {
            onDismiss()
        } label: {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 14))
                .foregroundStyle(
                    isHoveringClose
                        ? DesignTokens.secondaryText
                        : DesignTokens.tertiaryText
                )
                .opacity(isHoveringClose ? 1.0 : 0.6)
        }
        .buttonStyle(.plain)
        .padding(6)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHoveringClose = hovering
            }
        }
    }

    // MARK: - Background

    private var backgroundMaterial: some View {
        #if os(macOS)
        VisualEffectBlur(material: .hudWindow, blendingMode: .withinWindow)
            .overlay(DesignTokens.backgroundLight.opacity(0.15))
        #else
        DesignTokens.backgroundLight
        #endif
    }
}

// MARK: - Visual Effect Blur (NSViewRepresentable)

#if os(macOS)
private struct VisualEffectBlur: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}
#endif
