import Combine
import SwiftUI

struct MiniToolbar: View {
    @ObservedObject var viewModel: AppViewModel
    let onOpenSettings: () -> Void
    let onOpenConnect: () -> Void
    let onOpenFullView: () -> Void

    @State private var now = Date()
    @State private var animatePulse = false
    @State private var timerCancellable: AnyCancellable?

    var body: some View {
        ZStack {
            Text("CarelessWhisper")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(DesignTokens.primaryText)
                .lineLimit(1)

            HStack(spacing: 8) {
                HamburgerMenu(
                    appViewMode: .mini,
                    onOpenSettings: onOpenSettings,
                    onOpenConnect: onOpenConnect,
                    onToggleViewMode: onOpenFullView
                )

                Spacer(minLength: 8)

                HStack(spacing: 6) {
                    Circle()
                        .fill(viewModel.isRecording ? DesignTokens.error : DesignTokens.success)
                        .frame(width: 8, height: 8)
                        .scaleEffect(viewModel.isRecording && animatePulse ? 1.25 : 1.0)
                        .opacity(viewModel.isRecording && animatePulse ? 0.6 : 1.0)

                    Text(statusText)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(
                            viewModel.isRecording ? DesignTokens.error : DesignTokens.secondaryText)
                }
                .animation(
                    viewModel.isRecording
                        ? .easeInOut(duration: 0.8).repeatForever(autoreverses: true) : .default,
                    value: animatePulse
                )
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, DesignTokens.miniPadding)
        .frame(maxWidth: .infinity)
        .frame(height: DesignTokens.miniToolbarHeight)
        .background(toolbarBackground)
        .overlay(alignment: .bottom) {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(DesignTokens.divider)
                    .frame(height: 1)

                if viewModel.isRecording {
                    GeometryReader { geometry in
                        HStack(spacing: 0) {
                            Capsule()
                                .fill(signalColor)
                                .frame(width: max(geometry.size.width * signalLevel, 6), height: 2)
                            Spacer(minLength: 0)
                        }
                    }
                    .frame(height: 2)
                }
            }
        }
        .onAppear {
            animatePulse = viewModel.isRecording
            updateTimer(isRecording: viewModel.isRecording)
        }
        .onChange(of: viewModel.isRecording) { _, isRecording in
            animatePulse = isRecording
            updateTimer(isRecording: isRecording)
        }
    }

    private var toolbarBackground: some View {
        DesignTokens.surface
            .overlay(
                viewModel.isRecording
                    ? DesignTokens.recordingSurface.opacity(0.75)
                    : Color.clear
            )
    }

    private var signalLevel: Double {
        RecorderViewSupport.signalLevel(for: viewModel)
    }

    private var signalColor: Color {
        if signalLevel >= 0.85 {
            return DesignTokens.error
        }
        if signalLevel >= 0.55 {
            return DesignTokens.warning
        }
        return DesignTokens.success
    }

    private func updateTimer(isRecording: Bool) {
        if isRecording {
            timerCancellable = Timer.publish(every: 1, on: .main, in: .common)
                .autoconnect()
                .sink { value in now = value }
        } else {
            timerCancellable?.cancel()
            timerCancellable = nil
        }
    }

    private var statusText: String {
        guard viewModel.isRecording else {
            return "Ready"
        }

        let elapsed = max(0, Int(now.timeIntervalSince(viewModel.recordingStartedAt ?? now)))
        let minutes = elapsed / 60
        let seconds = elapsed % 60
        return String(format: "REC %d:%02d", minutes, seconds)
    }
}
