import Core
import SwiftUI

@MainActor
enum RecorderViewSupport {
    enum ASRModelField: Equatable {
        case whisper(options: [String], current: String)
        case parakeet(options: [String], current: String)
        case qwen(options: [String], current: String)
        case multiEngine
    }

    static func shortCaptureMode(for settings: SettingsStore) -> String {
        switch settings.captureMode {
        case .microphone:
            return "Mic"
        case .systemAudio:
            return "System"
        case .microphoneAndSystem:
            return "Mic + Sys"
        }
    }

    static func shortEngineStatus(for settings: SettingsStore) -> String {
        if settings.enableExperimentalMultiEngine {
            if settings.enableQwenMultilingualRoute {
                return "Multi-engine"
            }
            return "Hybrid local"
        }
        return "Whisper"
    }

    static func shortASREngineLabel(for settings: SettingsStore) -> String {
        let parakeetOn =
            settings.enableExperimentalMultiEngine && settings.enableParakeetEnglishRoute
        let qwenOn = settings.enableExperimentalMultiEngine && settings.enableQwenMultilingualRoute
        if parakeetOn && qwenOn { return "Multi-engine" }
        if qwenOn { return "Qwen 3" }
        if parakeetOn { return "Parakeet" }
        return "Whisper"
    }

    static func asrModelField(
        for viewModel: AppViewModel,
        settings: SettingsStore
    ) -> ASRModelField {
        let parakeetOn =
            settings.enableExperimentalMultiEngine && settings.enableParakeetEnglishRoute
        let qwenOn = settings.enableExperimentalMultiEngine && settings.enableQwenMultilingualRoute

        if parakeetOn && qwenOn { return .multiEngine }
        if qwenOn {
            return .qwen(
                options: viewModel.qwenModelOptions(including: settings.qwenModel),
                current: settings.qwenModel
            )
        }
        if parakeetOn {
            return .parakeet(
                options: viewModel.parakeetModelOptions(including: settings.parakeetModel),
                current: settings.parakeetModel
            )
        }
        return .whisper(
            options: viewModel.whisperModelOptions(including: settings.asrModel),
            current: settings.asrModel
        )
    }

    static func shortStatus(for viewModel: AppViewModel) -> String {
        if viewModel.isFinalizing {
            return "Finalizing"
        }
        if viewModel.isRecording {
            return "Live"
        }
        return "Idle"
    }

    static func activeSummarizerLabel(for settings: SettingsStore) -> String {
        switch settings.providerKind {
        case .localHeuristic:
            return "Local"
        case .openAICompatible:
            return "OpenAI"
        case .anthropic:
            return "Anthropic"
        case .azureOpenAI:
            return "Azure"
        }
    }

    static func signalLevel(for viewModel: AppViewModel) -> Double {
        let peak = max(Double(viewModel.inputAudioPeak), Double(viewModel.inputAudioRMS) * 2.2)
        let baseline = viewModel.isRecording ? 0.08 : 0.03
        return min(max(peak * 18, baseline), 1.0)
    }

    static func signalValueText(for viewModel: AppViewModel) -> String {
        String(format: "%.2f", viewModel.inputAudioRMS)
    }
}

struct TranscriptContentView: View {
    @ObservedObject var viewModel: AppViewModel
    var minHeight: CGFloat
    var padding: EdgeInsets = EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)
    var emptyTitle: String = "No transcript yet"
    var emptyMessage: String = "Start a session to begin capturing text."
    var emptySystemImage: String = "text.bubble"

    var body: some View {
        if viewModel.segments.isEmpty {
            RecorderEmptyState(
                title: emptyTitle,
                message: emptyMessage,
                systemImage: emptySystemImage,
                minHeight: minHeight
            )
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(viewModel.segments.filter { !$0.isSilence }, id: \.id) { segment in
                            transcriptRow(segment)
                        }
                    }
                    .padding(padding)
                    .id("transcript-bottom")
                }
                .onChange(of: viewModel.segments.count) { _, _ in
                    withAnimation(.easeOut(duration: 0.15)) {
                        proxy.scrollTo("transcript-bottom", anchor: .bottom)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func transcriptRow(_ segment: TranscriptSegment) -> some View {
        let colorIndex = viewModel.speakerColorIndex(for: segment.speakerId)
        let speakerLabel = viewModel.resolvedName(for: segment.speakerId)
        let timestamp = String(format: "%.1f", Double(segment.startMs) / 1000)
        HStack(alignment: .top, spacing: 8) {
            Text(speakerLabel)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DesignTokens.speakerColor(at: colorIndex))
                .fixedSize()
            Text(segment.text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(DesignTokens.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            Text(timestamp)
                .font(.system(size: 10, weight: .regular, design: .monospaced))
                .foregroundStyle(DesignTokens.tertiaryText)
                .fixedSize()
        }
    }
}

struct SummaryContentView: View {
    @ObservedObject var viewModel: AppViewModel
    var minHeight: CGFloat
    var padding: EdgeInsets = EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)

    var body: some View {
        if viewModel.summaryPreview.isEmpty {
            RecorderEmptyState(
                title: viewModel.isFinalizing ? "Generating summary" : "Summary pending",
                message: viewModel.isFinalizing
                    ? "The meeting summary is being generated now."
                    : "Finish a meeting to generate a polished summary.",
                systemImage: viewModel.isFinalizing ? "hourglass" : "doc.text.magnifyingglass",
                minHeight: minHeight
            )
        } else {
            Text(viewModel.summaryPreview)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(DesignTokens.primaryText)
                .padding(padding)
        }
    }
}

struct RecorderEmptyState: View {
    let title: String
    let message: String
    let systemImage: String
    var minHeight: CGFloat = 150
    var maxMessageWidth: CGFloat = 240

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 20))
                .foregroundStyle(DesignTokens.tertiaryText)

            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(DesignTokens.secondaryText)

            Text(message)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(DesignTokens.tertiaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: maxMessageWidth)
        }
        .frame(maxWidth: .infinity, minHeight: minHeight)
        .padding(12)
    }
}

struct SignalLevelMeter: View {
    let level: Double
    let isRecording: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 4) {
            ForEach(0..<26, id: \.self) { index in
                Capsule()
                    .fill(barColor(for: index))
                    .frame(width: 5, height: barHeight(for: index))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }

    private func barHeight(for index: Int) -> CGFloat {
        let normalized = Double(index) / 25.0
        let wave = (sin(normalized * .pi * 3.2) + 1.2) / 2.2
        let amplitude = max(0.18, level)
        return CGFloat(10 + (wave * amplitude * 28))
    }

    private func barColor(for index: Int) -> Color {
        let threshold = Double(index) / 25.0

        if threshold <= level {
            return isRecording ? DesignTokens.error : DesignTokens.primaryBrand
        }

        return DesignTokens.border
    }
}
