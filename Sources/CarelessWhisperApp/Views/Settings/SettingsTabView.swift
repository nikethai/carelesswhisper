import SwiftUI

// MARK: - Settings Tab View

/// Settings tab containing summary provider and experimental engine configurations
struct SettingsTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @ObservedObject var settings: SettingsStore
    @Environment(\.layoutMode) private var layoutMode

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.sectionSpacing) {
                overviewCard
                settingsContent
            }
            .frame(maxWidth: DesignTokens.contentMaxWidth, alignment: .leading)
            .padding(DesignTokens.standardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(DesignTokens.backgroundLight)
    }

    @ViewBuilder
    private var settingsContent: some View {
        if layoutMode == .compact {
            VStack(alignment: .leading, spacing: DesignTokens.sectionSpacing) {
                captureRoutingCard
                remoteASRCard
                modelOverridesCard
                providerCard
            }
        } else {
            HStack(alignment: .top, spacing: DesignTokens.sectionSpacing) {
                VStack(alignment: .leading, spacing: DesignTokens.sectionSpacing) {
                    captureRoutingCard
                    remoteASRCard
                    modelOverridesCard
                }
                .frame(width: 420)

                providerCard
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var overviewCard: some View {
        SectionCard(background: DesignTokens.heroSurface, spacing: 18) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: "Runtime Controls")

                    Text("Tune capture routing and summary generation")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(DesignTokens.primaryText)

                    Text("These settings shape how audio is routed during capture and which provider generates the final meeting summary. Core app behavior stays the same; this is all configuration.")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(DesignTokens.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 12)

                VStack(alignment: .trailing, spacing: 10) {
                    StatusBadge(text: settings.enableExperimentalMultiEngine ? "Multi-engine enabled" : "Whisper-only mode", tone: settings.enableExperimentalMultiEngine ? .accent : .neutral, systemImage: "cpu")
                    StatusBadge(text: settings.providerKind.rawValue, tone: .success, systemImage: "sparkles")
                }
            }
        }
    }

    private var captureRoutingCard: some View {
        SectionCard(spacing: 18) {
            SectionHeader(
                title: "Capture Routing",
                subtitle: "Control whether experimental multilingual routes participate during local capture.",
                systemImage: "waveform.path.ecg",
                titleSize: 17,
                subtitleSize: 13
            )

            Toggle("Enable experimental multi-engine routing", isOn: $settings.enableExperimentalMultiEngine)
                .toggleStyle(SwitchToggleStyle(tint: DesignTokens.primaryBrand))

            if settings.enableExperimentalMultiEngine {
                VStack(alignment: .leading, spacing: 14) {
                    Toggle("Enable Parakeet route (English)", isOn: $settings.enableParakeetEnglishRoute)
                        .toggleStyle(SwitchToggleStyle(tint: DesignTokens.primaryBrand))

                    Toggle("Enable Qwen route (Vietnamese / Chinese)", isOn: $settings.enableQwenMultilingualRoute)
                        .toggleStyle(SwitchToggleStyle(tint: DesignTokens.primaryBrand))

                    Toggle("Low-latency streaming (Parakeet)", isOn: $settings.enableFluidAudioStreaming)
                        .disabled(!settings.enableParakeetEnglishRoute)
                        .toggleStyle(SwitchToggleStyle(tint: DesignTokens.primaryBrand))

                    Text("Qwen runtime is not integrated yet. Leave the Qwen route disabled if you want Whisper fallback behavior for Vietnamese or Chinese.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DesignTokens.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var remoteASRCard: some View {
        SectionCard(spacing: 18) {
            SectionHeader(
                title: "Remote WebSocket ASR",
                subtitle: "Stream audio to a remote server for transcription via WebSocket.",
                systemImage: "antenna.radiowaves.left.and.right",
                titleSize: 17,
                subtitleSize: 13
            )

            Toggle("Enable remote streaming ASR", isOn: $settings.enableRemoteStreamingASR)
                .toggleStyle(SwitchToggleStyle(tint: DesignTokens.primaryBrand))
                .disabled(!settings.enableExperimentalMultiEngine && !settings.enableFluidAudioStreaming)

            if settings.enableRemoteStreamingASR {
                VStack(alignment: .leading, spacing: 14) {
                    FormFieldGroup(label: "WebSocket URL", spacing: 8) {
                        TextField("ws://127.0.0.1:8080/v1/audio/transcriptions/stream", text: $settings.remoteASRWebSocketURL)
                            .textFieldStyle(.plain)
                            .inputFieldStyle()
                    }

                    FormFieldGroup(label: "Model", spacing: 8) {
                        Text(settings.remoteASRModel)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(DesignTokens.secondaryText)
                            .padding(.vertical, 6)
                    }

                    FormFieldGroup(label: "Language", spacing: 8) {
                        Text(settings.remoteASRLanguage)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(DesignTokens.secondaryText)
                            .padding(.vertical, 6)
                    }

                    Text("Model and language are configured on the CrispASR server.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DesignTokens.tertiaryText)
                        .italic()

                    FormFieldGroup(label: "Auth Token", spacing: 8) {
                        SecureField("Optional bearer token", text: $settings.remoteASRAuthToken)
                            .textFieldStyle(.plain)
                            .inputFieldStyle()
                    }

                    Text("Audio chunks will be streamed to the server over a persistent WebSocket connection. The server must accept raw PCM frames and return partial/final transcript segments as JSON.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DesignTokens.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }


    private var modelOverridesCard: some View {
        SectionCard(spacing: 18) {
            SectionHeader(
                title: "Model Readiness",
                subtitle: "Check local availability and override advanced fallback models when needed.",
                systemImage: "checklist",
                titleSize: 17,
                subtitleSize: 13
            )

            modelPickerCard(
                label: "English Model (Parakeet)",
                selection: $settings.parakeetModel,
                options: viewModel.parakeetModelOptions(including: settings.parakeetModel),
                isEnabled: settings.enableParakeetEnglishRoute,
                readinessText: viewModel.parakeetReadinessStatus,
                readinessError: viewModel.parakeetReadinessError
            )

            modelPickerCard(
                label: "VI / ZH Model (Qwen)",
                selection: $settings.qwenModel,
                options: viewModel.qwenModelOptions(including: settings.qwenModel),
                isEnabled: settings.enableQwenMultilingualRoute,
                readinessText: viewModel.qwenReadinessStatus,
                readinessError: viewModel.qwenReadinessError
            )

            Button("Check Model Readiness") {
                viewModel.refreshModelReadiness()
            }
            .buttonStyle(SecondaryButtonStyle())

            VStack(alignment: .leading, spacing: 12) {
                FormFieldGroup(label: "Fallback Model", spacing: 8) {
                    TextField("Fallback model name", text: $settings.asrFallbackModel)
                        .textFieldStyle(.plain)
                        .inputFieldStyle()
                }

                FormFieldGroup(label: "Safety Model", spacing: 8) {
                    TextField("Safety model name", text: $settings.asrSafetyModel)
                        .textFieldStyle(.plain)
                        .inputFieldStyle()
                }
            }
        }
    }

    private var providerCard: some View {
        SectionCard(spacing: 18) {
            SectionHeader(
                title: "Summary Provider",
                subtitle: "Choose the provider used to turn the captured meeting into a polished summary.",
                systemImage: "brain",
                titleSize: 17,
                subtitleSize: 13
            )

            VStack(alignment: .leading, spacing: 8) {
                FieldLabel(text: "Provider")

                Picker("Provider", selection: Binding(
                    get: { settings.providerKind },
                    set: { settings.providerKind = $0 }
                )) {
                    ForEach(SummaryProviderKind.allCases) { kind in
                        Text(kind.rawValue).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            if settings.providerKind == .openAICompatible {
                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: "Quick Setup")

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(providerPresets, id: \.name) { preset in
                                Button(preset.name) {
                                    settings.providerBaseURL = preset.baseURL
                                    settings.providerModel = preset.defaultModel
                                }
                                .buttonStyle(PresetButtonStyle())
                            }
                        }
                    }
                }
            }

            FormFieldGroup(label: "Base URL", spacing: 8) {
                TextField("https://api.example.com/v1", text: $settings.providerBaseURL)
                    .textFieldStyle(.plain)
                    .inputFieldStyle()
            }

            FormFieldGroup(label: "Model", spacing: 8) {
                Picker("Model", selection: $settings.providerModel) {
                    ForEach(viewModel.providerModelOptions(for: settings.providerKind, including: settings.providerModel), id: \.self) { model in
                        Text(model).tag(model)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if settings.providerKind == .openAICompatible {
                HStack(spacing: 10) {
                    Button {
                        Task {
                            await viewModel.fetchOpenAICompatibleModels(
                                baseURL: settings.providerBaseURL,
                                apiKey: settings.providerApiKey,
                                additionalHeaders: settings.providerAdditionalHeaders
                            )
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if viewModel.isFetchingOpenAICompatibleModels {
                                ProgressView()
                                    .controlSize(.small)
                            }
                            Text(viewModel.isFetchingOpenAICompatibleModels ? "Fetching…" : "Fetch Models")
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle())

                    if !viewModel.openAICompatibleModelFetchStatus.isEmpty {
                        Text(viewModel.openAICompatibleModelFetchStatus)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(DesignTokens.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            FormFieldGroup(label: "API Key", spacing: 8) {
                SecureField("Optional / required depending on provider", text: $settings.providerApiKey)
                    .textFieldStyle(.plain)
                    .inputFieldStyle()
            }


            if settings.providerKind == .openAICompatible {
                FormFieldGroup(label: "Additional Headers", spacing: 8) {
                    VStack(alignment: .leading, spacing: 8) {
                        TextEditor(text: $settings.providerAdditionalHeadersRaw)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 110)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(DesignTokens.mutedSurface)
                            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusMedium))
                            .overlay(
                                RoundedRectangle(cornerRadius: DesignTokens.cornerRadiusMedium)
                                    .stroke(DesignTokens.border, lineWidth: 1)
                            )

                        Text("One header per line: `Header-Name: value` — useful for Cloudflare Access headers like `CF-Access-Client-Id` and `CF-Access-Client-Secret`.")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(DesignTokens.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if settings.providerKind == .azureOpenAI {
                if layoutMode == .compact {
                    VStack(alignment: .leading, spacing: 12) {
                        FormFieldGroup(label: "Azure Deployment", spacing: 8) {
                            TextField("Deployment name", text: $settings.azureDeployment)
                                .textFieldStyle(.plain)
                                .inputFieldStyle()
                        }

                        FormFieldGroup(label: "Azure API Version", spacing: 8) {
                            TextField("2024-06-01", text: $settings.azureApiVersion)
                                .textFieldStyle(.plain)
                                .inputFieldStyle()
                        }
                    }
                } else {
                    HStack(alignment: .top, spacing: 12) {
                        FormFieldGroup(label: "Azure Deployment", spacing: 8) {
                            TextField("Deployment name", text: $settings.azureDeployment)
                                .textFieldStyle(.plain)
                                .inputFieldStyle()
                        }

                        FormFieldGroup(label: "Azure API Version", spacing: 8) {
                            TextField("2024-06-01", text: $settings.azureApiVersion)
                                .textFieldStyle(.plain)
                                .inputFieldStyle()
                        }
                    }
                }
            }
        }
    }

    private func modelPickerCard(
        label: String,
        selection: Binding<String>,
        options: [String],
        isEnabled: Bool,
        readinessText: String,
        readinessError: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: label)

            Picker(label, selection: selection) {
                ForEach(options, id: \.self) { model in
                    Text(model).tag(model)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .disabled(!isEnabled)
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(alignment: .top, spacing: 8) {
                StatusBadge(
                    text: readinessText,
                    tone: readinessText.hasPrefix("Ready") ? .success : .neutral,
                    systemImage: readinessText.hasPrefix("Ready") ? "checkmark.circle.fill" : "clock"
                )

                if !readinessError.isEmpty {
                    Text(readinessError)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DesignTokens.error)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var providerPresets: [(name: String, baseURL: String, defaultModel: String)] {
        [
            (name: "OpenAI", baseURL: "https://api.openai.com/v1", defaultModel: "gpt-4o"),
            (name: "Groq", baseURL: "https://api.groq.com/openai/v1", defaultModel: "llama-3.3-70b-versatile"),
            (name: "Ollama", baseURL: "http://127.0.0.1:11434/v1", defaultModel: "llama3.1"),
            (name: "DeepSeek", baseURL: "https://api.deepseek.com/v1", defaultModel: "deepseek-chat"),
            (name: "xAI", baseURL: "https://api.x.ai/v1", defaultModel: "grok-2")
        ]
    }
}
