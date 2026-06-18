import Foundation
import SwiftUI
import Core

@MainActor
final class SettingsStore: ObservableObject {
    // MARK: - Capture

    @AppStorage("languageHint") var languageHint: String = "auto"
    @AppStorage("captureMode") var captureModeRaw: String = CaptureMode.systemAudio.rawValue
    @AppStorage("chunkDurationSeconds") var chunkDurationSeconds: Int = 6
    @AppStorage("meetingTitle") var meetingTitle: String = "Meeting"
    @AppStorage("asrModel") var asrModel: String = "large-v3"
    @AppStorage("asrFallbackModel") var asrFallbackModel: String = "distil-large-v3.5"
    @AppStorage("asrSafetyModel") var asrSafetyModel: String = "medium"
    @AppStorage("enableExperimentalMultiEngine") var enableExperimentalMultiEngine: Bool = false
    @AppStorage("enableFluidAudioStreaming") var enableFluidAudioStreaming: Bool = false
    @AppStorage("enableFluidAudioVAD") var enableFluidAudioVAD: Bool = false
    @AppStorage("enableFluidAudioAdvancedDiarization") var enableFluidAudioAdvancedDiarization: Bool = false
    @AppStorage("modelRegistryURL") var modelRegistryURL: String = ""
    @AppStorage("registryURL") var registryURL: String = ""
    @AppStorage("httpsProxy") var httpsProxy: String = ""
    @AppStorage("parakeetModel") var parakeetModel: String = "parakeet-tdt-0.6b-v3-coreml"
    @AppStorage("qwenModel") var qwenModel: String = "qwen3-asr-1.7b"
    @AppStorage("enableParakeetEnglishRoute") var enableParakeetEnglishRoute: Bool = true
    @AppStorage("enableQwenMultilingualRoute") var enableQwenMultilingualRoute: Bool = false

    // MARK: - Remote Streaming ASR

    @AppStorage("enableRemoteStreamingASR") var enableRemoteStreamingASR: Bool = false
    @AppStorage("remoteASRWebSocketURL") var remoteASRWebSocketURL: String = "ws://127.0.0.1:8080/v1/audio/transcriptions/stream"
    @AppStorage("remoteASRModel") var remoteASRModel: String = "moonshine-base-vi"
    @AppStorage("remoteASRLanguage") var remoteASRLanguage: String = "vi"

    // Optional fallback endpoint; not used by default runtime.
    @AppStorage("serverURL") var serverURL: String = "http://127.0.0.1:8765"

    var captureMode: CaptureMode {
        get { CaptureMode(rawValue: captureModeRaw) ?? .systemAudio }
        set { captureModeRaw = newValue.rawValue }
    }

    var modelDownloadConfig: ModelDownloadConfig {
        .init(
            registryURL: registryURL,
            modelRegistryURL: modelRegistryURL,
            httpsProxy: httpsProxy
        )
    }

    // MARK: - Summary Provider

    @AppStorage("providerKind") var providerKindRaw: String = SummaryProviderKind.localHeuristic.rawValue
    @AppStorage("providerBaseURL") var providerBaseURL: String = "http://127.0.0.1:11434/v1"
    @AppStorage("providerModel") var providerModel: String = "llama3.1"
    @AppStorage("azureDeployment") var azureDeployment: String = ""
    @AppStorage("azureApiVersion") var azureApiVersion: String = "2024-06-01"

    var providerKind: SummaryProviderKind {
        get { SummaryProviderKind(rawValue: providerKindRaw) ?? .localHeuristic }
        set { providerKindRaw = newValue.rawValue }
    }

    var providerAdditionalHeaders: [String: String] {
        parseHeaders(from: providerAdditionalHeadersRaw)
    }

    // MARK: - Obsidian

    @AppStorage("exportToObsidian") var exportToObsidian: Bool = false
    @AppStorage("obsidianVaultPath") var obsidianVaultPath: String = ""
    @AppStorage("obsidianFolder") var obsidianFolder: String = "Meetings"

    // MARK: - Notion

    @AppStorage("exportToNotion") var exportToNotion: Bool = false
    @AppStorage("notionDatabaseId") var notionDatabaseId: String = ""

    // MARK: - Folder export

    @AppStorage("exportToFolder") var exportToFolder: Bool = false
    @AppStorage("folderExportPath") var folderExportPath: String = ""
    @AppStorage("folderExportSubfolder") var folderExportSubfolder: String = "Meetings"
    @AppStorage("folderExportTags") var folderExportTags: String = "meetings, carelesswhisper"

    // MARK: - Webhook

    @AppStorage("exportToWebhook") var exportToWebhook: Bool = false
    @AppStorage("webhookURL") var webhookURL: String = ""

    // MARK: - Display

    @AppStorage("hudEnabled") var hudEnabled: Bool = false

    // MARK: - Secret storage (Keychain)

    @Published var providerApiKey: String = "" {
        didSet { persistSecret(providerApiKey, for: keyProviderApiKey) }
    }

    @Published var providerAdditionalHeadersRaw: String = "" {
        didSet { persistSecret(providerAdditionalHeadersRaw, for: keyProviderAdditionalHeaders) }
    }

    @Published var notionToken: String = "" {
        didSet { persistSecret(notionToken, for: keyNotionToken) }
    }

    @Published var webhookBearerToken: String = "" {
        didSet { persistSecret(webhookBearerToken, for: keyWebhookBearerToken) }
    }

    @Published var remoteASRAuthToken: String = "" {
        didSet { persistSecret(remoteASRAuthToken, for: keyRemoteASRAuthToken) }
    }

    @AppStorage("providerApiKey") private var legacyProviderApiKey: String = ""
    @AppStorage("providerAdditionalHeaders") private var legacyProviderAdditionalHeaders: String = ""
    @AppStorage("notionToken") private var legacyNotionToken: String = ""
    @AppStorage("webhookBearerToken") private var legacyWebhookBearerToken: String = ""
    @AppStorage("remoteASRAuthToken") private var legacyRemoteASRAuthToken: String = ""

    private let keychain = KeychainStore()

    private let keyProviderApiKey = "providerApiKey"
    private let keyProviderAdditionalHeaders = "providerAdditionalHeaders"
    private let keyNotionToken = "notionToken"
    private let keyWebhookBearerToken = "webhookBearerToken"
    private let keyRemoteASRAuthToken = "remoteASRAuthToken"

    init() {
        migrateLegacyParakeetModelIfNeeded()

        providerApiKey = readSecret(keyProviderApiKey, legacy: legacyProviderApiKey)
        providerAdditionalHeadersRaw = readSecret(keyProviderAdditionalHeaders, legacy: legacyProviderAdditionalHeaders)
        notionToken = readSecret(keyNotionToken, legacy: legacyNotionToken)
        webhookBearerToken = readSecret(keyWebhookBearerToken, legacy: legacyWebhookBearerToken)
        remoteASRAuthToken = readSecret(keyRemoteASRAuthToken, legacy: legacyRemoteASRAuthToken)

        migrateLegacySecretsIfNeeded()
    }

    private func readSecret(_ key: String, legacy: String) -> String {
        if let value = keychain.read(key) {
            return value
        }
        return legacy
    }

    private func persistSecret(_ value: String, for key: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            keychain.delete(key)
        } else {
            keychain.write(value, for: key)
        }
    }

    private func migrateLegacySecretsIfNeeded() {
        if !legacyProviderApiKey.isEmpty {
            keychain.write(legacyProviderApiKey, for: keyProviderApiKey)
            legacyProviderApiKey = ""
        }

        if !legacyProviderAdditionalHeaders.isEmpty {
            keychain.write(legacyProviderAdditionalHeaders, for: keyProviderAdditionalHeaders)
            legacyProviderAdditionalHeaders = ""
        }

        if !legacyNotionToken.isEmpty {
            keychain.write(legacyNotionToken, for: keyNotionToken)
            legacyNotionToken = ""
        }

        if !legacyWebhookBearerToken.isEmpty {
            keychain.write(legacyWebhookBearerToken, for: keyWebhookBearerToken)
            legacyWebhookBearerToken = ""
        }

        if !legacyRemoteASRAuthToken.isEmpty {
            keychain.write(legacyRemoteASRAuthToken, for: keyRemoteASRAuthToken)
            legacyRemoteASRAuthToken = ""
        }
    }

    private func migrateLegacyParakeetModelIfNeeded() {
        let normalized = parakeetModel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalized == "parakeet-tdt-1.1b" || normalized == "parakeet-tdt-0.6b-v3" {
            parakeetModel = "parakeet-tdt-0.6b-v3-coreml"
            return
        }

        if normalized == "parakeet-tdt-0.6b-v2" {
            parakeetModel = "parakeet-tdt-0.6b-v2-coreml"
        }
    }

    private func parseHeaders(from raw: String) -> [String: String] {
        raw
            .split(whereSeparator: \ .isNewline)
            .reduce(into: [String: String]()) { result, line in
                let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmedLine.isEmpty,
                      let separator = trimmedLine.firstIndex(of: ":") else {
                    return
                }

                let key = trimmedLine[..<separator].trimmingCharacters(in: .whitespacesAndNewlines)
                let value = trimmedLine[trimmedLine.index(after: separator)...].trimmingCharacters(in: .whitespacesAndNewlines)

                guard !key.isEmpty, !value.isEmpty else { return }
                result[key] = value
            }
    }

    var folderExportTagList: [String] {
        folderExportTags
            .split { $0 == "," || $0.isNewline }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
