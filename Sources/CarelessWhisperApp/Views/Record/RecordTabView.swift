import SwiftUI

// MARK: - Record Tab View

/// Recording tab containing session setup, live controls, and transcript workspace.
struct RecordTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @ObservedObject var settings: SettingsStore
    @Environment(\.layoutMode) private var layoutMode

    var onOpenSettings: (() -> Void)? = nil

    @State private var isSummaryExpanded = false

    private let supportedLanguages = ["auto", "en", "vi", "zh", "zh-cn", "zh-tw"]

    var body: some View {
        Group {
            if layoutMode == .compact {
                compactBody
            } else {
                regularBody
            }
        }
        .background(DesignTokens.backgroundLight)
    }

    private var compactBody: some View {
        VStack(spacing: 0) {
            compactTranscriptCard
                .padding(.horizontal, DesignTokens.compactPadding)
                .padding(.top, DesignTokens.compactPadding)
                .padding(.bottom, DesignTokens.compactSectionSpacing)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            compactSummarySection
                .padding(.horizontal, DesignTokens.compactPadding)
                .padding(.bottom, DesignTokens.compactSectionSpacing)

            compactControlBar
        }
    }

    private var regularBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                heroPanels
                workspaceArea

                if !viewModel.uniqueSpeakerIds.isEmpty {
                    speakerPanelCard
                }
            }
            .frame(maxWidth: DesignTokens.contentMaxWidth, alignment: .leading)
            .padding(.horizontal, DesignTokens.standardPadding)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Compact Layout

    private var compactTranscriptCard: some View {
        SectionCard(spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Live Transcript")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(DesignTokens.primaryText)

                    Text(
                        viewModel.isRecording
                            ? "Streaming updates appear here while the recorder is running."
                            : "Transcript capture stays front and center in compact mode."
                    )
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DesignTokens.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                StatusBadge(
                    text: viewModel.isRecording ? "Recording" : "Ready",
                    tone: viewModel.isRecording ? .error : .success,
                    systemImage: viewModel.isRecording
                        ? "record.circle.fill" : "checkmark.circle.fill"
                )
            }

            compactSignalPanel

            ScrollView {
                TranscriptContentView(
                    viewModel: viewModel, minHeight: DesignTokens.compactTranscriptMinHeight)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(DesignTokens.mutedSurface)
            .clipShape(
                RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusMedium, style: .continuous))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var compactSignalPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                FieldLabel(text: "Signal Input")

                Spacer(minLength: 8)

                Text(signalValueText)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(DesignTokens.primaryBrand)
            }

            SignalLevelMeter(level: signalLevel, isRecording: viewModel.isRecording)

            HStack(spacing: 8) {
                StatusBadge(
                    text: "Chunks \(viewModel.transcribedChunkCount)",
                    tone: viewModel.transcribedChunkCount > 0 ? .success : .neutral,
                    systemImage: "waveform")
                StatusBadge(
                    text: "Queue \(viewModel.pendingChunkCount)",
                    tone: viewModel.pendingChunkCount > 0 ? .warning : .neutral, systemImage: "tray"
                )
                StatusBadge(
                    text: shortStatus, tone: viewModel.isRecording ? .error : .neutral,
                    systemImage: "bolt.horizontal")
                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .background(DesignTokens.accentSurface)
        .clipShape(
            RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusMedium, style: .continuous))
    }

    private var compactSummarySection: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isSummaryExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isSummaryExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 12, weight: .bold))

                        Text("Summary")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(DesignTokens.primaryText)
                }
                .buttonStyle(.plain)

                Spacer(minLength: 8)

                Button(action: { onOpenSettings?() }) {
                    Label("Settings", systemImage: "gearshape")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(DesignTokens.secondaryText)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .frame(height: DesignTokens.compactSummaryHeaderHeight)

            if isSummaryExpanded {
                Rectangle()
                    .fill(DesignTokens.divider)
                    .frame(height: 1)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        SummaryContentView(viewModel: viewModel, minHeight: 110)

                        if !viewModel.uniqueSpeakerIds.isEmpty {
                            Divider()

                            VStack(alignment: .leading, spacing: 10) {
                                FieldLabel(text: "Speaker Labels")

                                ForEach(viewModel.uniqueSpeakerIds, id: \.self) { speakerId in
                                    compactSpeakerEditorRow(for: speakerId)
                                }
                            }
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(
                    maxWidth: .infinity, maxHeight: DesignTokens.compactSummaryMaxHeight,
                    alignment: .topLeading)
            }
        }
        .background(DesignTokens.surface)
        .clipShape(
            RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusLarge, style: .continuous))
    }

    private var compactControlBar: some View {
        HStack(spacing: 8) {
            Button(action: { viewModel.toggleRecording() }) {
                HStack(spacing: 6) {
                    Image(systemName: viewModel.isRecording ? "stop.fill" : "record.circle.fill")
                        .font(.system(size: 14, weight: .bold))

                    Text(viewModel.isRecording ? "Stop" : "Start")
                        .font(.system(size: 13, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: 38)
            }
            .buttonStyle(PrimaryButtonStyle())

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
                .frame(minHeight: 38)
            }
            .buttonStyle(SmallSecondaryButtonStyle())
            .disabled(viewModel.isRecording || viewModel.segments.isEmpty || viewModel.isFinalizing)

            Button(action: { viewModel.clearTranscript() }) {
                Label("Clear", systemImage: "trash")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(minHeight: 38)
            }
            .buttonStyle(SmallSecondaryButtonStyle())
            .disabled(viewModel.isRecording || viewModel.isFinalizing)

            StatusBadge(text: activeSummarizerLabel, tone: .accent, systemImage: "sparkles")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: DesignTokens.compactControlBarHeight)
        .background(DesignTokens.surface)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(DesignTokens.divider)
                .frame(height: 1)
        }
    }

    private func compactSpeakerEditorRow(for speakerId: String) -> some View {
        HStack(spacing: 12) {
            StatusBadge(text: speakerId, tone: .neutral, systemImage: "person.crop.circle")

            TextField(
                "Display name",
                text: Binding(
                    get: { viewModel.speakerNames[speakerId] ?? "" },
                    set: { newValue in
                        viewModel.renameSpeaker(id: speakerId, name: newValue)
                    }
                )
            )
            .textFieldStyle(.plain)
            .inputFieldStyle()
        }
    }

    // MARK: - Regular Layout

    private var heroPanels: some View {
        VStack(alignment: .leading, spacing: 14) {
            sessionOverviewCard
            captureDeckCard
        }
    }

    private var sessionOverviewCard: some View {
        SectionCard(
            background: viewModel.isRecording
                ? DesignTokens.recordingSurface : DesignTokens.heroSurface, spacing: 14
        ) {
            FieldLabel(text: "Current Session")

            Text(sessionTitle)
                .font(.system(size: 27, weight: .bold))
                .foregroundStyle(DesignTokens.primaryText)
                .lineLimit(2)

            Text(heroDescription)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(DesignTokens.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                StatusBadge(
                    text: viewModel.isRecording ? "Recording live" : "Ready to capture",
                    tone: viewModel.isRecording ? .error : .success,
                    systemImage: viewModel.isRecording
                        ? "record.circle.fill" : "checkmark.circle.fill"
                )

                StatusBadge(text: shortEngineStatus, tone: .accent, systemImage: "cpu")
            }

            HStack(spacing: 8) {
                MetricBadge(label: "Capture", value: shortCaptureMode, tone: .accent)
                MetricBadge(
                    label: "Language", value: settings.languageHint.uppercased(), tone: .neutral)
                MetricBadge(
                    label: "Chunk", value: "\(settings.chunkDurationSeconds)s", tone: .neutral)
            }
        }
    }

    private var captureDeckCard: some View {
        SectionCard(spacing: 12) {
            SectionHeader(
                title: "Capture Deck",
                subtitle: "Signal, controls, and queue health.",
                systemImage: "waveform"
            )

            HStack(alignment: .top, spacing: 16) {
                signalPanel
                    .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 12) {
                    controlCluster
                    metricsGrid
                }
                .frame(width: 300)
            }
        }
    }

    private var signalPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                FieldLabel(text: "Signal Input")

                Spacer(minLength: 8)

                Text(signalValueText)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(DesignTokens.primaryBrand)
            }

            SignalLevelMeter(level: signalLevel, isRecording: viewModel.isRecording)

            Text(
                viewModel.baselineAssessment.isEmpty
                    ? viewModel.status : viewModel.baselineAssessment
            )
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(DesignTokens.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(12)
        .background(DesignTokens.mutedSurface)
        .clipShape(
            RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusLarge, style: .continuous))
    }

    private var controlCluster: some View {
        VStack(alignment: .leading, spacing: 10) {
            primaryActionButton
            finishMeetingRow
        }
    }

    private var metricsGrid: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                MetricBadge(
                    label: "Input", value: signalValueText,
                    tone: signalLevel > 0.2 ? .accent : .neutral)
                MetricBadge(
                    label: "Chunks", value: "\(viewModel.transcribedChunkCount)",
                    tone: viewModel.transcribedChunkCount > 0 ? .success : .neutral)
            }

            HStack(spacing: 8) {
                MetricBadge(
                    label: "Queue", value: "\(viewModel.pendingChunkCount)",
                    tone: viewModel.pendingChunkCount > 0 ? .warning : .neutral)
                MetricBadge(
                    label: "Status", value: shortStatus,
                    tone: viewModel.isRecording ? .error : .neutral)
            }
        }
    }

    private var primaryActionButton: some View {
        Button(action: { viewModel.toggleRecording() }) {
            HStack(spacing: 10) {
                Image(systemName: viewModel.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                    .font(.system(size: 18, weight: .bold))

                Text(viewModel.isRecording ? "Stop Recording" : "Start Recording")
                    .textCase(.uppercase)
                    .tracking(0.8)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 42)
        }
        .buttonStyle(PrimaryButtonStyle())
    }

    private var finishMeetingButton: some View {
        Button(action: { viewModel.finalizeMeeting() }) {
            HStack(spacing: 8) {
                if viewModel.isFinalizing {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: "checkmark.circle")
                }

                Text(viewModel.isFinalizing ? "Finishing..." : "Finish Meeting")
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 40)
        }
        .buttonStyle(SecondaryButtonStyle())
        .disabled(viewModel.isRecording || viewModel.segments.isEmpty || viewModel.isFinalizing)
    }

    private var finishMeetingRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                finishMeetingButton
                clearButton
            }
            summarizerBadge
        }
    }

    private var summarizerBadge: some View {
        StatusBadge(
            text: "Summarizer: \(activeSummarizerLabel)",
            tone: .accent,
            systemImage: "sparkles"
        )
    }

    private var clearButton: some View {
        Button("Clear Session") {
            viewModel.clearTranscript()
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 40)
        .buttonStyle(TertiaryButtonStyle())
        .disabled(viewModel.isRecording || viewModel.isFinalizing)
    }

    private var workspaceArea: some View {
        VStack(alignment: .leading, spacing: 14) {
            workspaceHeaderStrip

            HStack(alignment: .top, spacing: 18) {
                transcriptCard
                    .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 14) {
                    summaryCard
                    sessionSetupCard
                }
                .frame(width: 272)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var workspaceHeaderStrip: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(systemName: "rectangle.split.3x1")
                        .foregroundStyle(DesignTokens.primaryBrand)

                    Text("Workspace")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(DesignTokens.primaryText)
                }

                Text("Transcript stays wide; summary and setup live in a focused side rail.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DesignTokens.secondaryText)
            }

            Spacer(minLength: 8)

            StatusBadge(
                text: viewModel.integrationStatus.isEmpty
                    ? "Integrations idle" : viewModel.integrationStatus,
                tone: viewModel.integrationStatus.isEmpty ? .neutral : .accent,
                systemImage: "point.3.connected.trianglepath.dotted"
            )
        }
        .padding(.horizontal, 4)
    }

    private var transcriptCard: some View {
        SectionCard(spacing: 12) {
            paneHeader(
                title: "Live Transcript",
                subtitle: viewModel.isRecording
                    ? "Streaming updates appear here while the recorder is running."
                    : "This panel fills as speech is transcribed.", systemImage: "waveform.and.mic")

            ScrollView {
                TranscriptContentView(viewModel: viewModel, minHeight: 150)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 400)
            .background(DesignTokens.mutedSurface)
            .clipShape(
                RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusMedium, style: .continuous))
        }
    }

    private var summaryCard: some View {
        SectionCard(spacing: 12) {
            paneHeader(title: "Summary", subtitle: summarySubtitle, systemImage: "sparkles")

            ScrollView {
                SummaryContentView(viewModel: viewModel, minHeight: 120)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 190)
            .background(DesignTokens.mutedSurface)
            .clipShape(
                RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusMedium, style: .continuous))
        }
    }

    private var sessionSetupCard: some View {
        SectionCard(spacing: 12) {
            paneHeader(
                title: "Session Setup", subtitle: "Compact defaults for this meeting.",
                systemImage: "slider.horizontal.3")

            FormFieldGroup(label: "Title") {
                TextField("Enter session name…", text: $settings.meetingTitle)
                    .textFieldStyle(.plain)
                    .inputFieldStyle()
            }

            FormFieldGroup(label: "Capture") {
                Picker(
                    "Capture Mode",
                    selection: Binding(
                        get: { settings.captureMode },
                        set: { settings.captureMode = $0 }
                    )
                ) {
                    ForEach(CaptureMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(SetupFieldChrome())
            }

            HStack(alignment: .top, spacing: 10) {
                languageField
                chunkField
            }

            modelField

            StatusBadge(text: shortEngineStatus, tone: .accent, systemImage: "cpu")
        }
    }

    private var languageField: some View {
        FormFieldGroup(label: "Language") {
            Picker("Language", selection: $settings.languageHint) {
                ForEach(supportedLanguages, id: \.self) { value in
                    Text(value.uppercased()).tag(value)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(SetupFieldChrome())
        }
    }

    @ViewBuilder
    private var modelField: some View {
        switch RecorderViewSupport.asrModelField(for: viewModel, settings: settings) {
        case .whisper(let options, _):
            FormFieldGroup(label: "Whisper Model") {
                Picker("Whisper Model", selection: $settings.asrModel) {
                    ForEach(options, id: \.self) { model in
                        Text(model).tag(model)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(SetupFieldChrome())
            }
        case .parakeet(let options, _):
            FormFieldGroup(label: "Parakeet Model") {
                Picker("Parakeet Model", selection: $settings.parakeetModel) {
                    ForEach(options, id: \.self) { model in
                        Text(model).tag(model)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(SetupFieldChrome())
            }
        case .qwen(let options, _):
            FormFieldGroup(label: "Qwen Model") {
                Picker("Qwen Model", selection: $settings.qwenModel) {
                    ForEach(options, id: \.self) { model in
                        Text(model).tag(model)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(SetupFieldChrome())
            }
        case .multiEngine:
            VStack(alignment: .leading, spacing: 6) {
                FieldLabel(text: "ASR Engine")
                HStack(spacing: 8) {
                    StatusBadge(text: "Multi-engine", tone: .accent, systemImage: "cpu")
                    Spacer(minLength: 8)
                    Button("Manage in Settings →") { onOpenSettings?() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DesignTokens.primaryBrand)
                }
                .modifier(SetupFieldChrome())
            }
        }
    }

    private var chunkField: some View {
        FormFieldGroup(label: "Chunk") {
            Stepper(value: $settings.chunkDurationSeconds, in: 2...20) {
                Text("\(settings.chunkDurationSeconds) seconds")
                    .foregroundStyle(DesignTokens.primaryText)
            }
            .modifier(SetupFieldChrome())
        }
    }

    // MARK: - Speaker Panel

    private var speakerPanelCard: some View {
        SectionCard(spacing: 12) {
            SectionHeader(
                title: "Speaker Labels",
                subtitle: "Rename diarization IDs to make the transcript easier to scan.",
                systemImage: "person.2"
            )

            ForEach(viewModel.uniqueSpeakerIds, id: \.self) { speakerId in
                HStack(spacing: 12) {
                    StatusBadge(text: speakerId, tone: .neutral, systemImage: "person.crop.circle")

                    Image(systemName: "arrow.right")
                        .foregroundStyle(DesignTokens.tertiaryText)

                    TextField(
                        "Display name",
                        text: Binding(
                            get: { viewModel.speakerNames[speakerId] ?? "" },
                            set: { newValue in
                                viewModel.renameSpeaker(id: speakerId, name: newValue)
                            }
                        )
                    )
                    .textFieldStyle(.plain)
                    .inputFieldStyle()
                }
            }
        }
    }

    // MARK: - Helpers

    private func paneHeader(title: String, subtitle: String, systemImage: String) -> some View {
        SectionHeader(
            title: title, subtitle: subtitle, systemImage: systemImage, titleSize: 16,
            subtitleSize: 12
        )
        .fixedSize(horizontal: false, vertical: true)
    }

    private var sessionTitle: String {
        let trimmed = settings.meetingTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "New Session" : trimmed
    }

    private var heroDescription: String {
        if viewModel.isRecording {
            return
                "CarelessWhisper is actively capturing audio on-device. Stop recording when the conversation ends, then finish the meeting to generate a summary."
        }

        return
            "Set a session name, confirm your capture source, and start recording when you are ready. Everything stays local until you explicitly export results."
    }

    private var summarySubtitle: String {
        if viewModel.isFinalizing {
            return "CarelessWhisper is generating the meeting summary now."
        }

        if settings.providerKind == .localHeuristic {
            return "Local summary appears after recording stops."
        }

        return "Summary starts automatically after recording stops using the configured provider."
    }

    private var shortCaptureMode: String {
        RecorderViewSupport.shortCaptureMode(for: settings)
    }

    private var shortEngineStatus: String {
        RecorderViewSupport.shortEngineStatus(for: settings)
    }

    private var shortStatus: String {
        RecorderViewSupport.shortStatus(for: viewModel)
    }

    private var activeSummarizerLabel: String {
        RecorderViewSupport.activeSummarizerLabel(for: settings)
    }

    private var signalLevel: Double {
        RecorderViewSupport.signalLevel(for: viewModel)
    }

    private var signalValueText: String {
        RecorderViewSupport.signalValueText(for: viewModel)
    }
}

private struct SetupFieldChrome: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DesignTokens.mutedSurface)
            .clipShape(
                RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusMedium, style: .continuous))
    }
}
