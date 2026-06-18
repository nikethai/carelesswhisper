import SwiftUI

struct MiniControlBar: View {
    @ObservedObject var viewModel: AppViewModel
    @ObservedObject var settings: SettingsStore
    let onShowSummary: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: { viewModel.toggleRecording() }) {
                HStack(spacing: 8) {
                    Image(systemName: viewModel.isRecording ? "stop.fill" : "record.circle.fill")
                        .font(.system(size: 14, weight: .bold))

                    Text(viewModel.isRecording ? "Stop Recording" : "Start Recording")
                        .font(.system(size: 13, weight: .semibold))
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .keyboardShortcut("r", modifiers: .command)
            .disabled(viewModel.isFinalizing)

            Spacer()

            Button(action: { viewModel.toggleHud() }) {
                Image(systemName: viewModel.isHudVisible ? "captions.bubble.fill" : "captions.bubble")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(viewModel.isHudVisible ? DesignTokens.primaryBrand : DesignTokens.primaryText)
                    .frame(width: 34, height: 34)
                    .background(viewModel.isHudVisible ? DesignTokens.primaryBrand.opacity(0.12) : DesignTokens.mutedSurface)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusSmall, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusSmall, style: .continuous)
                            .stroke(DesignTokens.border, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .help(viewModel.isHudVisible ? "Hide live captions" : "Show live captions")

            Button(action: { viewModel.finalizeMeeting() }) {
                HStack(spacing: 6) {
                    if viewModel.isFinalizing {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "checkmark.circle")
                    }

                    Text(viewModel.isFinalizing ? "Finishing" : "Finish")
                        .font(.system(size: 12, weight: .semibold))
                }
            }
            .buttonStyle(SmallSecondaryButtonStyle())
            .keyboardShortcut("f", modifiers: [.command, .shift])
            .disabled(viewModel.isRecording || viewModel.segments.isEmpty || viewModel.isFinalizing)

            Menu {
                Button(action: onShowSummary) {
                    Label("Show Summary", systemImage: "doc.text")
                }
                .disabled(viewModel.summaryPreview.isEmpty && !viewModel.isFinalizing)

                Button(action: { viewModel.clearTranscript() }) {
                    Label("Clear Session", systemImage: "trash")
                }
                .disabled(viewModel.isRecording || viewModel.isFinalizing)

                Divider()

                Section("Signal") {
                    Text("Input RMS \(RecorderViewSupport.signalValueText(for: viewModel))")
                    Text("Status \(RecorderViewSupport.shortStatus(for: viewModel))")
                    Text("Summarizer \(RecorderViewSupport.activeSummarizerLabel(for: settings))")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DesignTokens.primaryText)
                    .frame(width: 34, height: 34)
                    .background(DesignTokens.mutedSurface)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusSmall, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusSmall, style: .continuous)
                            .stroke(DesignTokens.border, lineWidth: 1)
                    )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .buttonStyle(.plain)
        }
        .padding(.horizontal, DesignTokens.miniPadding)
        .frame(maxWidth: .infinity)
        .frame(height: DesignTokens.miniControlBarHeight)
        .background(DesignTokens.surface)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(DesignTokens.divider)
                .frame(height: 1)
        }
    }
}
