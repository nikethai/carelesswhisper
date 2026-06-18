import Foundation
import AVFoundation
import Combine
import Core
import ASRClient
import Pipeline
import MeetingIntel
import Providers
import Connectors

enum SummaryProviderKind: String, CaseIterable, Identifiable {
    case localHeuristic = "Local Heuristic"
    case openAICompatible = "OpenAI Compatible"
    case anthropic = "Anthropic"
    case azureOpenAI = "Azure OpenAI"

    var id: String { rawValue }
}

private struct BufferedAudioChunk: Sendable {
    let samples: [Float]
    let sampleRate: Double
    let offsetMs: Int
    let source: AudioSource
}

@MainActor
final class AppViewModel: ObservableObject {
    // MARK: - Settings (persisted)

    let settings: SettingsStore

    // MARK: - Session state (transient)

    @Published var isRecording: Bool = false
    @Published var isFinalizing: Bool = false
    @Published var status: String = "Idle"
    @Published private(set) var recordingStartedAt: Date?

    @Published var integrationStatus: String = ""
    @Published var segments: [TranscriptSegment] = []
    @Published var rawTranscriptText: String = ""
    @Published var lastRouteDescription: String = ""
    @Published var summaryPreview: String = ""
    @Published private(set) var historySessions: [SessionHistorySummary] = []
    @Published private(set) var historyStatusMessage: String = ""
    @Published private(set) var historyLoadError: String = ""
    @Published var historySearchQuery: String = ""
    @Published var speakerNames: [String: String] = [:]
    @Published var deadLetterCount: Int = 0
    @Published private(set) var axRosterNames: [String] = []

    // MARK: - HUD

    @Published var isHudVisible: Bool = false

    @Published private(set) var inputAudioPeak: Float = 0
    @Published private(set) var inputAudioRMS: Float = 0
    @Published private(set) var capturedSampleCount: Int = 0
    @Published private(set) var transcribedChunkCount: Int = 0
    @Published private(set) var pendingChunkCount: Int = 0
    @Published private(set) var engineStatus: String = "Whisper-only mode"
    @Published private(set) var safetyFallbackCount: Int = 0
    @Published private(set) var parakeetReadinessStatus: String = "Not checked"
    @Published private(set) var qwenReadinessStatus: String = "Not checked"
    @Published private(set) var parakeetReadinessError: String = ""
    @Published private(set) var qwenReadinessError: String = ""
    @Published private(set) var cleanupStatus: String = ""
    @Published private(set) var isCleaningRuntimeArtifacts: Bool = false
    @Published private(set) var baselineAssessment: String = ""

    @Published private(set) var openAICompatibleModels: [String] = []
    @Published var isFetchingOpenAICompatibleModels: Bool = false
    @Published var openAICompatibleModelFetchStatus: String = ""

    private var meetingId = UUID()
    private var accumulatedDurationMs: Int = 0
    private var sessionStartedAt: Date?

    private let micAccumulator = SampleAccumulator()
    private let systemAccumulator = SampleAccumulator()
    private let micCapture = MicrophoneCaptureService()
    private var systemCapture: SystemAudioCaptureService?
    private var flushTask: Task<Void, Never>?
    private var activeTranscribeTask: Task<Void, Never>?
    private var activeLocalStreamingClient: (any StreamingASRClient)?
    private var isRealtimeStreamingActive: Bool = false
    private var activeRemoteStreamingClient: (any ASRStreamingEventClient)?
    private var streamingTask: Task<Void, Never>?
    private var asrClient: any ASRClient
    private var engineRegistry: ASREngineRegistry
    private var preparedEngineModels: [ASREngine: Set<String>] = [:]
    private var preparingEngineTasks: [String: Task<Void, Error>] = [:]

    private var pendingChunks: [BufferedAudioChunk] = []
    private let maxPendingChunks = 24
    private var droppedChunkCount = 0

    private var pipeline = TranscriptPipeline(config: .init(timestampOffsetMs: 0, suppressSilence: true))

    private let transcriptionWorker = TranscriptionWorker()
    private let diarizationService: any DiarizationService
    private let historyStore: SessionHistoryStore?


    // MARK: - AX Roster

    /// Per-app readers tried during each poll cycle.
    /// Zoom reader added when `ZoomParticipantReader` is implemented.
    private let axReaders: [any AXParticipantReader] = [
        GoogleMeetParticipantReader(),
        GoogleMeetParticipantReader(bundleID: AXHelper.safariBundleID),
        TeamsParticipantReader(),
    ]
    private var axRosterPollTask: Task<Void, Never>?
    private let httpClient: HTTPClient = URLSessionHTTPClient()

    private let defaultWhisperModels = [
        "tiny",
        "base",
        "small",
        "medium",
        "large-v3",
        "large-v3-turbo",
        "distil-large-v3.5",
        "distil-large-v3"
    ]

    private let defaultParakeetModels = [
        "parakeet-tdt-0.6b-v2-coreml",
        "parakeet-tdt-0.6b-v3-coreml"
    ]

    private let defaultQwenModels = [
        "qwen3-asr-1.7b"
    ]

    private let defaultOpenAICompatibleModels = [
        "gpt-4o",
        "gpt-4.1",
        "gpt-4.1-mini",
        "gpt-4o-mini",
        "o3-mini"
    ]

    private let defaultAnthropicModels = [
        "claude-sonnet-4-5",
        "claude-opus-4-1",
        "claude-3-7-sonnet-latest",
        "claude-3-5-haiku-latest"
    ]

    private let defaultAzureOpenAIModels = [
        "gpt-4o",
        "gpt-4.1",
        "gpt-4.1-mini",
        "gpt-4o-mini",
        "o3-mini"
    ]

    private let defaultLocalHeuristicModels = [
        "local-heuristic"
    ]

    init(
        settings: SettingsStore = SettingsStore(),
        asrClient: any ASRClient = WhisperKitLocalClient(),
        diarizationService: any DiarizationService = HeuristicSystemAudioDiarizationService()
    ) {
        self.settings = settings
        self.asrClient = asrClient
        self.diarizationService = diarizationService
        self.engineRegistry = Self.buildEngineRegistry(settings: settings, whisperClient: asrClient)

        do {
            self.historyStore = try SessionHistoryStore()
        } catch {
            self.historyStore = nil
            // Note: historyLoadError and historyStatusMessage are set after init completes
            // via refreshSessionHistory() which will detect the nil historyStore.
        }

        micCapture.onSamples = { [weak self] samples, sampleRate in
            guard let self else { return }
            Task {
                let metrics = Self.audioMetrics(for: samples)
                await self.ingestCapturedSamples(samples: samples, sampleRate: sampleRate, metrics: metrics, source: .microphone)
            }
        }

        refreshDeadLetterCount()
        refreshEngineStatus()
        refreshModelReadiness()
        refreshBaselineAssessment()
        refreshSessionHistory()

        // Warm the selected ASR model in the background so first recording starts faster.
        prewarmSelectedASRModelIfNeeded()
    }

    func reconfigureRoutingRuntime() {
        guard !isRecording else {
            status = "Routing changes will apply after stopping recording"
            refreshEngineStatus()
            return
        }

        engineRegistry = Self.buildEngineRegistry(settings: settings, whisperClient: asrClient)
        preparedEngineModels.removeValue(forKey: .parakeetV2)
        preparedEngineModels.removeValue(forKey: .qwen3)
        refreshEngineStatus()
        refreshModelReadiness()
    }

    func refreshModelReadiness() {
        Task { [weak self] in
            guard let self else { return }
            await self.evaluateModelReadiness()
        }
    }

    func prewarmSelectedASRModelIfNeeded() {
        let route = routerDecision()
        Task { [weak self] in
            guard let self else { return }
            _ = try? await self.ensureEnginePrepared(engine: route.engine, model: route.model)
        }
    }

    // MARK: - History

    func refreshSessionHistory(searchQuery: String? = nil) {
        if let searchQuery {
            historySearchQuery = searchQuery
        }

        guard let historyStore else {
            historyLoadError = "History storage is unavailable."
            historyStatusMessage = "Persistence unavailable"
            historySessions = []
            return
        }

        let query = historySearchQuery
        Task { [weak self] in
            guard let self else { return }

            do {
                let sessions = try await historyStore.fetchSessions(matching: query)
                guard self.historySearchQuery == query else { return }
                self.historySessions = sessions
                self.historyLoadError = ""
                self.historyStatusMessage = sessions.isEmpty
                    ? (query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "No saved sessions yet" : "No matches")
                    : "Latest first"
            } catch {
                guard self.historySearchQuery == query else { return }
                self.historySessions = []
                self.historyLoadError = error.localizedDescription
                self.historyStatusMessage = "Failed to load history"
            }
        }
    }

    func loadHistorySessionDetail(id: UUID) async throws -> SessionHistoryDetail? {
        guard let historyStore else {
            throw CarelessWhisperError.requestFailed("History storage is unavailable.")
        }

        return try await historyStore.loadSessionDetail(id: id)
    }

    func deleteHistorySession(id: UUID) {
        guard let historyStore else {
            historyLoadError = "History storage is unavailable."
            return
        }

        Task { [weak self] in
            guard let self else { return }
            do {
                try await historyStore.deleteSession(id: id)
                self.refreshSessionHistory()
            } catch {
                self.historyLoadError = error.localizedDescription
                self.historyStatusMessage = "Delete failed"
            }
        }
    }

    func reexportHistorySession(id: UUID) async {
        guard let historyStore else {
            historyLoadError = "History storage is unavailable."
            return
        }

        do {
            guard let detail = try await historyStore.loadSessionDetail(id: id),
                  let summary = detail.summary else {
                integrationStatus = "Saved session is missing summary data."
                return
            }

            let result = await runConnectors(summary: summary, transcript: detail.transcript)
            if let result {
                let ok = result.succeeded.isEmpty ? "none" : result.succeeded.joined(separator: ", ")
                let fail = result.failed.isEmpty ? "none" : result.failed.keys.sorted().joined(separator: ", ")
                self.integrationStatus = "Delivered: \(ok). Failed: \(fail)."
            } else {
                self.integrationStatus = "No connectors enabled."
            }
            self.refreshDeadLetterCount()
        } catch {
            self.integrationStatus = "Re-export failed: \(error.localizedDescription)"
        }
    }

    // MARK: - AX Roster Polling

    /// Starts periodic AX roster scraping. Runs every 15 seconds on a
    /// background thread so AX calls never block the main actor.
    private func startAXRosterPolling() {
        axRosterPollTask?.cancel()
        axRosterPollTask = Task { [weak self] in
            // Initial delay — give the meeting app time to settle.
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            while !Task.isCancelled {
                guard let self, self.isRecording, !Task.isCancelled else { break }
                let names = await Task.detached(priority: .utility) { [readers = self.axReaders] in
                    await Self.scrapeAllRosters(readers: readers)
                }.value
                await MainActor.run {
                    self.applyAXRosterNames(names)
                }
                try? await Task.sleep(nanoseconds: 15_000_000_000)
            }
        }
    }

    /// Tries every reader and merges deduplicated participant names.
    nonisolated private static func scrapeAllRosters(readers: [any AXParticipantReader]) async -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for reader in readers {
            guard let participants = try? await reader.readParticipants() else { continue }
            for p in participants {
                let key = p.name.lowercased()
                if seen.insert(key).inserted {
                    result.append(p.name)
                }
            }
        }
        return result
    }

    /// Publishes the scraped roster for UI consumption.
    ///
    /// Does **not** auto-assign names to speakers — that would be a false-positive
    /// risk. The names are available for the user to pick from the speaker panel.
    private func applyAXRosterNames(_ names: [String]) {
        guard isRecording else { return }
        axRosterNames = names
    }

    // MARK: - Model Selection

    func whisperModelOptions(including current: String) -> [String] {
        normalizedModelList(from: defaultWhisperModels + [current])
    }

    func parakeetModelOptions(including current: String) -> [String] {
        normalizedModelList(from: defaultParakeetModels + [current])
    }

    func qwenModelOptions(including current: String) -> [String] {
        normalizedModelList(from: defaultQwenModels + [current])
    }

    func providerModelOptions(for kind: SummaryProviderKind, including current: String) -> [String] {
        let base: [String]

        switch kind {
        case .localHeuristic:
            base = defaultLocalHeuristicModels

        case .openAICompatible:
            if openAICompatibleModels.isEmpty {
                base = defaultOpenAICompatibleModels
            } else {
                base = openAICompatibleModels
            }

        case .anthropic:
            base = defaultAnthropicModels

        case .azureOpenAI:
            base = defaultAzureOpenAIModels
        }

        return normalizedModelList(from: base + [current])
    }

    func fetchOpenAICompatibleModels(baseURL: String, apiKey: String, additionalHeaders: [String: String] = [:]) async {
        let trimmedBaseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let endpoint = openAICompatibleModelsEndpoint(from: trimmedBaseURL) else {
            openAICompatibleModelFetchStatus = "Invalid base URL"
            return
        }

        isFetchingOpenAICompatibleModels = true
        openAICompatibleModelFetchStatus = "Fetching models..."

        defer {
            isFetchingOpenAICompatibleModels = false
        }

        var headers = additionalHeaders
        headers["Content-Type"] = "application/json"
        let trimmedApiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedApiKey.isEmpty {
            headers["Authorization"] = "Bearer \(trimmedApiKey)"
        }

        do {
            let response = try await httpClient.send(
                HTTPRequest(url: endpoint, method: "GET", headers: headers)
            )

            guard (200..<300).contains(response.statusCode) else {
                openAICompatibleModelFetchStatus = "Fetch failed (\(response.statusCode))"
                return
            }

            let decoded = try JSONDecoder().decode(OpenAICompatibleModelListResponse.self, from: response.body)
            let modelIds = normalizedModelList(from: decoded.data.map { $0.id })

            guard !modelIds.isEmpty else {
                openAICompatibleModelFetchStatus = "No models returned"
                return
            }

            openAICompatibleModels = modelIds
            openAICompatibleModelFetchStatus = "Loaded \(modelIds.count) models"
        } catch {
            openAICompatibleModelFetchStatus = "Fetch failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Speaker Renaming

    func renameSpeaker(id: String, name: String) {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)

        if cleaned.isEmpty {
            speakerNames.removeValue(forKey: id)
        } else {
            speakerNames[id] = cleaned
        }

        for index in segments.indices where segments[index].speakerId == id {
            segments[index].speakerName = cleaned.isEmpty ? nil : cleaned
        }

        rebuildRawTranscriptText()
    }

    var uniqueSpeakerIds: [String] {
        let ids = segments.compactMap { $0.speakerId }
        return Array(Set(ids)).sorted()
    }

    /// Resolve a speaker identifier to a display name using the current mapping
    /// and deterministic placeholder logic.
    func resolvedName(for speakerId: String?) -> String {
        SpeakerNameResolver.displayName(for: speakerId, names: speakerNames)
    }

    /// Stable color bucket for a speaker ID (order-independent).
    /// Returns 0–5 for use with a fixed palette; callers mod as needed.
    func speakerColorIndex(for speakerId: String?) -> Int {
        guard let id = speakerId else { return 0 }
        // Use the numeric suffix of "spk_N" when available, otherwise hash.
        if id.hasPrefix("spk_"), let n = Int(id.dropFirst(4)), n > 0 {
            return (n - 1) % 6
        }
        return abs(id.hashValue) % 6
    }

    // MARK: - Dead-letter

    func refreshDeadLetterCount() {
        let dir = deadLetterDirectory
        let count = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil))?.count ?? 0
        deadLetterCount = count
    }

    func retryDeadLetters() {
        guard deadLetterCount > 0, !isFinalizing else { return }

        isFinalizing = true
        status = "Retrying failed deliveries..."

        Task {
            let files = (try? FileManager.default.contentsOfDirectory(at: deadLetterDirectory, includingPropertiesForKeys: nil)) ?? []
            let connectorsById = Dictionary(uniqueKeysWithValues: buildConnectors().map { ($0.id, $0) })

            var retried = 0
            var failed = 0

            for file in files where file.pathExtension == "json" {
                do {
                    let data = try Data(contentsOf: file)
                    let event = try JSONDecoder().decode(DeadLetterEvent.self, from: data)
                    guard let connector = connectorsById[event.connectorId] else {
                        failed += 1
                        continue
                    }

                    try await connector.send(meeting: event.meeting, transcript: event.transcript)
                    try? FileManager.default.removeItem(at: file)
                    retried += 1
                } catch {
                    failed += 1
                }
            }

            await MainActor.run {
                self.refreshDeadLetterCount()
                self.status = "Retried \(retried) delivery(s), failed \(failed). Remaining: \(self.deadLetterCount)"
                self.isFinalizing = false
            }
        }
    }

    func cleanupRuntimeArtifacts() {
        guard !isCleaningRuntimeArtifacts else { return }

        guard !isRecording else {
            cleanupStatus = "Stop recording before cleaning runtime files"
            return
        }

        let cacheDirectories = runtimeCacheDirectories()
        let tempDirectory = FileManager.default.temporaryDirectory

        isCleaningRuntimeArtifacts = true
        cleanupStatus = "Cleaning ASR cache and temp files..."

        Task { [weak self] in
            guard let self else { return }

            let summary = await Task.detached(priority: .utility) {
                Self.performRuntimeCleanup(
                    cacheDirectories: cacheDirectories,
                    temporaryDirectory: tempDirectory
                )
            }.value

            await MainActor.run {
                self.preparedEngineModels.removeAll()
                self.parakeetReadinessStatus = "Not checked"
                self.parakeetReadinessError = ""
                self.qwenReadinessStatus = "Not checked"
                self.qwenReadinessError = ""
                self.isCleaningRuntimeArtifacts = false

                let freed = ByteCountFormatter.string(fromByteCount: summary.bytesFreed, countStyle: .file)
                var message = "Cleaned \(summary.removedDirectoryCount) cache director"
                message += summary.removedDirectoryCount == 1 ? "y" : "ies"
                message += " and \(summary.removedTempFileCount) temp files (freed ~\(freed))"
                if !summary.errors.isEmpty {
                    message += "; \(summary.errors.count) item(s) could not be removed"
                }
                self.cleanupStatus = message

                self.refreshEngineStatus()
                self.refreshModelReadiness()
            }
        }
    }

    private var deadLetterDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return appSupport
            .appending(path: "carelesswhisper", directoryHint: .isDirectory)
            .appending(path: "dead-letter", directoryHint: .isDirectory)
    }

    private struct RuntimeCleanupSummary: Sendable {
        var removedDirectoryCount: Int = 0
        var removedTempFileCount: Int = 0
        var bytesFreed: Int64 = 0
        var errors: [String] = []
    }

    private func runtimeCacheDirectories() -> [URL] {
        let fm = FileManager.default

        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        let cacheRoot = appSupport?
            .appendingPathComponent("carelesswhisper", isDirectory: true)
            .appendingPathComponent("cache", isDirectory: true)

        let xdg = ProcessInfo.processInfo.environment["XDG_CACHE_HOME"].flatMap {
            URL(fileURLWithPath: $0, isDirectory: true)
        }

        let homeCache = fm.homeDirectoryForCurrentUser.appendingPathComponent(".cache", isDirectory: true)

        let candidates = [
            cacheRoot,
            cacheRoot?.appendingPathComponent("FluidAudio", isDirectory: true),
            cacheRoot?.appendingPathComponent("fluidaudio", isDirectory: true),
            xdg?.appendingPathComponent("FluidAudio", isDirectory: true),
            xdg?.appendingPathComponent("fluidaudio", isDirectory: true),
            appSupport?.appendingPathComponent("FluidAudio", isDirectory: true),
            homeCache.appendingPathComponent("FluidAudio", isDirectory: true),
            homeCache.appendingPathComponent("fluidaudio", isDirectory: true)
        ]

        var seen: Set<String> = []
        return candidates
            .compactMap { $0 }
            .filter { seen.insert($0.standardizedFileURL.path).inserted }
    }

    nonisolated private static func performRuntimeCleanup(
        cacheDirectories: [URL],
        temporaryDirectory: URL
    ) -> RuntimeCleanupSummary {
        var summary = RuntimeCleanupSummary()
        let fm = FileManager.default

        for directory in cacheDirectories {
            let path = directory.path
            guard fm.fileExists(atPath: path) else { continue }

            let bytes = directoryAllocatedSize(at: directory)
            do {
                try fm.removeItem(at: directory)
                summary.removedDirectoryCount += 1
                summary.bytesFreed += bytes
            } catch {
                summary.errors.append("\(path): \(error.localizedDescription)")
            }
        }

        do {
            let entries = try fm.contentsOfDirectory(
                at: temporaryDirectory,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey],
                options: [.skipsHiddenFiles]
            )

            for url in entries {
                let name = url.lastPathComponent
                guard name.hasPrefix("cw-chunk-") || name.hasPrefix("parakeet-padded-") else {
                    continue
                }

                let bytes = fileAllocatedSize(at: url)
                do {
                    try fm.removeItem(at: url)
                    summary.removedTempFileCount += 1
                    summary.bytesFreed += bytes
                } catch {
                    summary.errors.append("\(url.path): \(error.localizedDescription)")
                }
            }
        } catch {
            summary.errors.append("\(temporaryDirectory.path): \(error.localizedDescription)")
        }

        return summary
    }

    nonisolated private static func directoryAllocatedSize(at directory: URL) -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }

        var total: Int64 = 0

        for case let item as URL in enumerator {
            total += fileAllocatedSize(at: item)
        }

        return total
    }

    nonisolated private static func fileAllocatedSize(at url: URL) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileSizeKey])
        guard values?.isRegularFile == true else { return 0 }
        if let allocated = values?.totalFileAllocatedSize {
            return Int64(allocated)
        }
        if let fileSize = values?.fileSize {
            return Int64(fileSize)
        }
        return 0
    }

    // MARK: - HUD Control

    func toggleHud() {
        isHudVisible.toggle()
    }


    // MARK: - Recording

    func toggleRecording() {
        if isRecording {
            Task {
                await self.stopRecordingFlow()
            }
        } else {
            Task {
                await self.startRecordingFlow()
            }
        }
    }

    private func startRecordingFlow() async {
        guard !isRecording else { return }

        status = "Preparing local ASR..."
        meetingId = UUID()
        accumulatedDurationMs = 0
        segments = []
        rawTranscriptText = ""
        summaryPreview = ""
        integrationStatus = ""
        speakerNames = [:]
        axRosterNames = []
        axRosterPollTask?.cancel()
        axRosterPollTask = nil
        pendingChunks = []
        droppedChunkCount = 0
        inputAudioPeak = 0
        inputAudioRMS = 0
        capturedSampleCount = 0
        transcribedChunkCount = 0
        pendingChunkCount = 0
        safetyFallbackCount = 0
        isRealtimeStreamingActive = false
        activeLocalStreamingClient = nil
        activeRemoteStreamingClient = nil
        streamingTask?.cancel()
        streamingTask = nil
        recordingStartedAt = nil
        sessionStartedAt = nil
        await micAccumulator.clear()
        await systemAccumulator.clear()

        // Pre-populate the local-user speaker slot so the UI shows "You" immediately.
        let captureMode = settings.captureMode
        if captureMode == .microphone || captureMode == .microphoneAndSystem {
            speakerNames["you"] = "You"
        }

        do {
            let route = routerDecision()
            let wantsStreaming = shouldUseRealtimeStreaming(for: route)

            if !wantsStreaming {
                try await startCaptureDevices()
                let startedAt = Date()
                recordingStartedAt = startedAt
                sessionStartedAt = startedAt
                isRecording = true
                startFlushLoop()
                startAXRosterPolling()
                status = "Recording… preparing model"

                do {
                    try await ensureEnginePrepared(engine: route.engine, model: route.model)
                } catch {
                    if route.engine == .whisper {
                        throw error
                    }

                    let fallbackModel = normalizedASRModelName(settings.asrSafetyModel)
                    print(
                        "[ASR startup] \(route.engine.rawValue) failed for model \(route.model): \(error.localizedDescription). " +
                        "Continuing with Whisper fallback (\(fallbackModel))."
                    )

                    _ = try? await ensureEnginePrepared(engine: .whisper, model: fallbackModel)
                    safetyFallbackCount += 1
                    lastRouteDescription = "whisper / \(fallbackModel) (startup fallback)"
                    status = "Primary engine unavailable; using Whisper fallback"
                }

                updateRecordingStatus()
                return
            }

            do {
                try await ensureEnginePrepared(engine: route.engine, model: route.model)
            } catch {
                if route.engine == .whisper {
                    throw error
                }

                let fallbackModel = normalizedASRModelName(settings.asrSafetyModel)
                print(
                    "[ASR startup] \(route.engine.rawValue) failed for model \(route.model): \(error.localizedDescription). " +
                    "Continuing with Whisper fallback (\(fallbackModel))."
                )

                _ = try? await ensureEnginePrepared(engine: .whisper, model: fallbackModel)
                safetyFallbackCount += 1
                lastRouteDescription = "whisper / \(fallbackModel) (startup fallback)"
                status = "Primary engine unavailable; using Whisper fallback"
            }

            do {
                try await beginRealtimeStreamingIfPossible(route: route)
            } catch {
                isRealtimeStreamingActive = false
                activeLocalStreamingClient = nil
                status = "Streaming unavailable; using chunked mode"
            }

            // Remote WebSocket streaming takes priority when enabled.
            if settings.enableRemoteStreamingASR {
                do {
                    try await beginRemoteWebSocketStreaming()
                } catch {
                    print("[Remote ASR] WebSocket start failed: \(error.localizedDescription). Recording continues locally.")
                    activeRemoteStreamingClient = nil
                    streamingTask?.cancel()
                    streamingTask = nil
                }
            }

            try await startCaptureDevices()
            let startedAt = Date()
            recordingStartedAt = startedAt
            sessionStartedAt = startedAt
            if isRealtimeStreamingActive {
                flushTask?.cancel()
                flushTask = nil
            } else {
                startFlushLoop()
            }
            isRecording = true
            startAXRosterPolling()
            updateRecordingStatus()
        } catch {
            status = startErrorMessage(for: error)
            isRecording = false
            recordingStartedAt = nil
            sessionStartedAt = nil
            flushTask?.cancel()
            flushTask = nil
            micCapture.stop()
            if let systemCapture {
                await systemCapture.stop()
                self.systemCapture = nil
            }
            activeLocalStreamingClient = nil
            isRealtimeStreamingActive = false
            activeRemoteStreamingClient = nil
            streamingTask?.cancel()
            streamingTask = nil
        }
    }

    private func stopRecordingFlow() async {
        guard isRecording else { return }

        flushTask?.cancel()
        flushTask = nil

        axRosterPollTask?.cancel()
        axRosterPollTask = nil

        micCapture.stop()

        if let systemCapture {
            await systemCapture.stop()
            self.systemCapture = nil
        }


        // Gracefully shutdown remote WebSocket streaming.
        if let remoteClient = activeRemoteStreamingClient {
            await remoteClient.stopStream()
        }
        streamingTask?.cancel()
        streamingTask = nil
        activeRemoteStreamingClient = nil

        if let streamingClient = activeLocalStreamingClient {
            do {
                let streamed = try await streamingClient.endStreaming()
                applyStreamingTranscription(streamed)
            } catch {
                status = "Streaming shutdown error: \(error.localizedDescription)"
            }
            activeLocalStreamingClient = nil
            isRealtimeStreamingActive = false
        }

        // Keep processing pending chunks before stopping completely.
        await flushCurrentChunk()

        while let task = activeTranscribeTask {
            await task.value
        }

        await flushCurrentChunk()

        isRecording = false
        recordingStartedAt = nil

        if !segments.isEmpty {
            beginSummaryFinalization()
        } else {
            status = "Stopped"
            summaryPreview = ""
        }
    }

    func finalizeMeeting() {
        guard !isRecording else {
            status = "Stop recording before finalizing"
            return
        }

        guard !segments.isEmpty else {
            status = "No transcript to finalize"
            return
        }

        beginSummaryFinalization()
    }

    private func beginSummaryFinalization() {
        guard !segments.isEmpty else {
            status = "No transcript to finalize"
            return
        }

        guard !isFinalizing else { return }

        isFinalizing = true
        status = "Generating summary..."

        Task {
            do {
                var transcript = self.segments

                if settings.captureMode == .systemAudio || settings.captureMode == .microphoneAndSystem {
                    await MainActor.run {
                        self.status = "Diarizing speakers..."
                    }
                    transcript = await diarizationService.diarize(transcript: transcript, captureMode: settings.captureMode)
                    await MainActor.run {
                        self.segments = transcript
                        self.rebuildRawTranscriptText()
                    }
                }

                let summary = try await buildMeetingSummary(transcript: transcript)
                let renderedSummary = SessionHistoryFormatting.renderSummary(summary)

                await MainActor.run {
                    self.summaryPreview = renderedSummary
                }

                try await persistSessionHistory(
                    summary: summary,
                    renderedSummary: renderedSummary,
                    transcript: transcript
                )

                let result = await runConnectors(summary: summary, transcript: transcript)

                await MainActor.run {
                    if let result {
                        let ok = result.succeeded.isEmpty ? "none" : result.succeeded.joined(separator: ", ")
                        let fail = result.failed.isEmpty ? "none" : result.failed.keys.sorted().joined(separator: ", ")
                        self.integrationStatus = "Delivered: \(ok). Failed: \(fail)."
                    } else {
                        self.integrationStatus = "No connectors enabled."
                    }
                    self.refreshDeadLetterCount()
                    self.refreshSessionHistory()
                    self.status = "Finalized"
                    self.isFinalizing = false
                }
            } catch {
                await MainActor.run {
                    self.status = "Finalize failed: \(error.localizedDescription)"
                    self.isFinalizing = false
                }
            }
        }
    }

    func clearTranscript() {
        segments.removeAll()
        rawTranscriptText = ""
        summaryPreview = ""
        integrationStatus = ""
        accumulatedDurationMs = 0
        speakerNames = [:]
        axRosterNames = []
        axRosterPollTask?.cancel()
        axRosterPollTask = nil
        pendingChunks = []
        droppedChunkCount = 0
        pendingChunkCount = 0
        activeLocalStreamingClient = nil
        isRealtimeStreamingActive = false
        activeRemoteStreamingClient = nil
        streamingTask?.cancel()
        streamingTask = nil
        recordingStartedAt = nil
        sessionStartedAt = nil
        Task {
            await micAccumulator.clear()
            await systemAccumulator.clear()
        }
    }

    private func persistSessionHistory(
        summary: MeetingSummary,
        renderedSummary: String,
        transcript: [TranscriptSegment]
    ) async throws {
        guard let historyStore else {
            return
        }

        let durationSeconds = max(
            Double(accumulatedDurationMs) / 1000,
            Double(transcript.last?.endMs ?? 0) / 1000
        )

        let input = SessionPersistenceInput(
            id: meetingId,
            title: settings.meetingTitle,
            date: sessionStartedAt ?? Date(),
            durationSeconds: durationSeconds,
            asrModel: settings.asrModel,
            language: transcript.last?.language ?? settings.languageHint,
            transcript: transcript,
            summary: summary,
            renderedSummary: renderedSummary
        )

        try await historyStore.saveSession(input)
    }

    // MARK: - Capture

    private func startCaptureDevices() async throws {
        try await ensureMicrophonePermissionIfNeeded()

        switch settings.captureMode {
        case .microphone:
            try micCapture.start()

        case .systemAudio:
            try await startSystemAudioCaptureOnly()

        case .microphoneAndSystem:
            try micCapture.start()
            try await startSystemAudioCaptureOnly()
        }
    }

    private func ensureMicrophonePermissionIfNeeded() async throws {
        let requiresMic = settings.captureMode == .microphone || settings.captureMode == .microphoneAndSystem
        guard requiresMic else { return }

        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return

        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .audio)
            if !granted {
                throw CarelessWhisperError.requestFailed(
                    "Microphone permission denied. Grant access in System Settings > Privacy & Security > Microphone."
                )
            }

        case .denied, .restricted:
            throw CarelessWhisperError.requestFailed(
                "Microphone permission denied. Grant access in System Settings > Privacy & Security > Microphone."
            )

        @unknown default:
            throw CarelessWhisperError.requestFailed(
                "Unable to determine microphone permission state."
            )
        }
    }

    private func startSystemAudioCaptureOnly() async throws {
        guard #available(macOS 14.0, *) else {
            throw CarelessWhisperError.invalidConfiguration("System audio capture requires macOS 14+")
        }

        let capture = SystemAudioCaptureService()
        capture.onSamples = { [weak self] samples, sampleRate in
            guard let self else { return }
            Task {
                let metrics = Self.audioMetrics(for: samples)
                await self.ingestCapturedSamples(samples: samples, sampleRate: sampleRate, metrics: metrics, source: .systemAudio)
            }
        }

        do {
            try await capture.start()
            self.systemCapture = capture
        } catch {
            let description = error.localizedDescription.lowercased()
            if description.contains("tcc") || description.contains("denied") || description.contains("permission") || description.contains("not authorized") {
                throw CarelessWhisperError.requestFailed(
                    "System audio capture requires Screen Recording permission in System Settings > Privacy & Security > Screen Recording."
                )
            }
            throw error
        }
    }

    // MARK: - Flush loop

    private func startFlushLoop() {
        let duration = UInt64(effectiveFlushIntervalSeconds())
        flushTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: duration * 1_000_000_000)
                await self.flushCurrentChunk()
            }
        }
    }

    private func shouldUseRealtimeStreaming(for route: RoutingDecision) -> Bool {
        guard settings.enableFluidAudioStreaming else {
            return false
        }

        guard route.engine == .parakeetV2 else {
            return false
        }

        return true
    }

    private func beginRealtimeStreamingIfPossible(route: RoutingDecision) async throws {
        guard shouldUseRealtimeStreaming(for: route) else {
            isRealtimeStreamingActive = false
            activeLocalStreamingClient = nil
            return
        }

        let client = try await resolveClient(for: route.engine)
        guard let streamingClient = client as? any StreamingASRClient else {
            throw CarelessWhisperError.invalidConfiguration(
                "Selected ASR engine does not support realtime streaming"
            )
        }

        let languageHint = settings.languageHint == "auto" ? nil : settings.languageHint
        let model = normalizedASRModelName(route.model)
        let options = TranscriptionRequestOptions(
            model: model,
            language: languageHint,
            diarize: true,
            responseFormat: "verbose_json"
        )

        try await streamingClient.beginStreaming(meetingId: meetingId, options: options)
        activeLocalStreamingClient = streamingClient
        isRealtimeStreamingActive = true
        lastRouteDescription = "\(route.engine.rawValue) / \(model) (realtime streaming)"
    }

    // MARK: - Remote WebSocket Streaming

    private func beginRemoteWebSocketStreaming() async throws {
        let urlString = settings.remoteASRWebSocketURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: urlString), url.scheme == "ws" || url.scheme == "wss" else {
            throw CarelessWhisperError.invalidConfiguration("Invalid remote ASR WebSocket URL")
        }

        var headers: [String: String] = [:]
        let token = settings.remoteASRAuthToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if !token.isEmpty { headers["Authorization"] = "Bearer \(token)" }

        let transport = URLSessionWebSocketTransport()
        let client = CrispASRStreamingClient(transport: transport, serverURL: url, headers: headers)
        let stream = client.startStream()


        activeRemoteStreamingClient = client
        status = "Connecting to remote ASR..."

        streamingTask = Task { [weak self] in
            guard let self else { return }
            await self.processRemoteStreamingEvents(stream)
            await MainActor.run {
                self.activeRemoteStreamingClient = nil
                self.streamingTask = nil
            }
        }
    }

    private func processRemoteStreamingEvents(_ stream: AsyncThrowingStream<ASRStreamingEvent, Error>) async {
        do {
            for try await event in stream {
                switch event {
                case .partial(let utterance):
                    await MainActor.run {
                        self.applyRemotePartialUtterance(utterance)
                    }
                case .final(let utterance):
                    await MainActor.run {
                        self.applyRemoteFinalUtterance(utterance)
                    }
                case .silence:
                    break
                case .connectionState(let state):
                    await MainActor.run {
                        self.handleRemoteConnectionState(state)
                    }
                }
            }
        } catch {
            // Stream terminated (expected on stopStream(), or transport error).
            // Do not rethrow — the Task cleanup in beginRemoteWebSocketStreaming handles nil-out.
            print("[Remote ASR] Stream ended: \(error.localizedDescription)")
        }
    }

    private func applyRemotePartialUtterance(_ utterance: StreamingUtterance) {
        guard isRecording else { return }

        let partial = TranscriptSegment(
            meetingId: meetingId,
            startMs: utterance.startMs,
            endMs: utterance.endMs,
            speakerId: utterance.speakerId,
            speakerName: SpeakerNameResolver.displayName(for: utterance.speakerId, names: speakerNames),
            language: utterance.language ?? settings.languageHint,
            text: utterance.text,
            confidence: nil,
            source: .remoteWebSocket
        )

        // Replace only the volatile remote hypothesis; keep confirmed segments.
        var next = segments.filter { !($0.source == .remoteWebSocket && $0.confidence == nil) }
        if !utterance.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            next.append(partial)
        }

        if next != segments {
            segments = next
            rebuildRawTranscriptText()
        }

        updateRecordingStatus(isTranscribing: true)
    }

    private func applyRemoteFinalUtterance(_ utterance: StreamingUtterance) {
        guard isRecording else { return }

        let final = TranscriptSegment(
            meetingId: meetingId,
            startMs: utterance.startMs,
            endMs: utterance.endMs,
            speakerId: utterance.speakerId,
            speakerName: SpeakerNameResolver.displayName(for: utterance.speakerId, names: speakerNames),
            language: utterance.language ?? settings.languageHint,
            text: utterance.text,
            confidence: utterance.confidence,
            source: .remoteWebSocket
        )

        // Remove any volatile remote hypothesis, then append the confirmed final once.
        segments.removeAll { $0.source == .remoteWebSocket && $0.confidence == nil }
        let key = Self.transcriptSegmentKey(final)
        let alreadyPresent = segments.contains { Self.transcriptSegmentKey($0) == key }
        if !alreadyPresent && !utterance.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            segments.append(final)
            transcribedChunkCount += 1
        }

        rebuildRawTranscriptText()
        updateRecordingStatus(isTranscribing: true)
    }

    private func handleRemoteConnectionState(_ state: ASRStreamingConnectionState) {
        switch state {
        case .connecting:
            status = "Connecting to remote ASR..."
        case .connected:
            status = "Recording (remote WebSocket)"
        case .disconnected:
            status = "Remote ASR disconnected; recording continues locally"
        case .failed(let error):
            print("[Remote ASR] Connection failed: \(error.localizedDescription)")
            status = "Remote ASR failed; recording continues locally"
        }
    }


    private func ingestCapturedSamples(samples: [Float], sampleRate: Double, metrics: (peak: Float, rms: Float), source: AudioSource) async {
        await MainActor.run {
            self.inputAudioPeak = metrics.peak
            self.inputAudioRMS = metrics.rms
            self.capturedSampleCount += samples.count
        }

        // Forward to remote WebSocket if active.
        if let remoteClient = activeRemoteStreamingClient {
            let pcmData = AudioStreamNormalizer.normalize(
                samples: samples,
                sampleRate: sampleRate,
                channelCount: 1
            )
            if !pcmData.isEmpty {
                do {
                    try await remoteClient.sendAudio(pcmData)
                } catch {
                    print("[Remote ASR] sendAudio failed: \(error.localizedDescription)")
                }
            }
            return // Remote path handles its own transcript; skip local accumulator.
        }

        // Existing local streaming path.
        if isRealtimeStreamingActive, let streamingClient = activeLocalStreamingClient {
            do {
                let streamed = try await streamingClient.transcribeStreamingChunk(
                    samples: samples,
                    sampleRate: sampleRate
                )
                await MainActor.run {
                    self.applyStreamingTranscription(streamed)
                }
                return
            } catch {
                await MainActor.run {
                    self.status = "Realtime streaming error; falling back to chunked mode"
                    self.isRealtimeStreamingActive = false
                    self.activeLocalStreamingClient = nil
                }
            }
        }

        // Route to source-specific accumulator.
        switch source {
        case .microphone:
            await micAccumulator.append(samples: samples, sampleRate: sampleRate)
        case .systemAudio:
            await systemAccumulator.append(samples: samples, sampleRate: sampleRate)
        }
    }


    private func applyStreamingTranscription(_ streamed: [TranscriptSegment]) {
        guard isRecording else { return }

        // Replace only the transient Parakeet "volatile" hypothesis line while retaining
        // all confirmed segments and any non-streaming segments already in the timeline.
        var nextTimeline = segments.filter { !($0.source == .parakeetV2 && $0.confidence == nil) }
        var existingKeySet = Set(nextTimeline.map(Self.transcriptSegmentKey))

        var newChunkCount = 0

        for segment in streamed where segment.confidence != nil {
            let key = Self.transcriptSegmentKey(segment)
            if existingKeySet.contains(key) {
                continue
            }

            if !segment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                newChunkCount += 1
            }

            nextTimeline.append(segment)
            existingKeySet.insert(key)
        }

        if let volatile = streamed.last(where: { $0.confidence == nil }) {
            let key = Self.transcriptSegmentKey(volatile)
            if !existingKeySet.contains(key) {
                nextTimeline.append(volatile)
            }
        }

        if nextTimeline != segments {
            segments = nextTimeline
            rebuildRawTranscriptText()
        }

        if newChunkCount > 0 {
            transcribedChunkCount += newChunkCount
        }

        updateRecordingStatus(isTranscribing: true)
    }

    nonisolated private static func transcriptSegmentKey(_ segment: TranscriptSegment) -> String {
        "\(segment.meetingId.uuidString)|\(segment.startMs)|\(segment.endMs)|\(segment.text.lowercased())|\(segment.source.rawValue)"
    }

    private func flushCurrentChunk() async {
        if isRealtimeStreamingActive {
            updateRecordingStatus(isTranscribing: true)
            return
        }

        if let latest = await micAccumulator.takeAll() {
            enqueueBufferedChunk(samples: latest.samples, sampleRate: latest.sampleRate, source: .microphone)
        }

        if let latest = await systemAccumulator.takeAll() {
            enqueueBufferedChunk(samples: latest.samples, sampleRate: latest.sampleRate, source: .systemAudio)
        }

        startNextTranscriptionIfNeeded()
    }

    private func startNextTranscriptionIfNeeded() {
        guard activeTranscribeTask == nil else {
            updateRecordingStatus()
            return
        }

        guard !pendingChunks.isEmpty else {
            updateRecordingStatus()
            return
        }

        let chunk = pendingChunks.removeFirst()
        pendingChunkCount = pendingChunks.count

        let route = routerDecision()

        let model = normalizedASRModelName(route.model)
        let languageHint = settings.languageHint == "auto" ? nil : settings.languageHint
        let localMeetingId = meetingId
        let localEngine = route.engine

        lastRouteDescription = "\(localEngine.rawValue) / \(model)"
        updateRecordingStatus(isTranscribing: true)

        activeTranscribeTask = Task { [weak self] in
            guard let self else { return }

            do {
                let client = try await self.resolveClient(for: localEngine)
                try await self.ensureEnginePrepared(engine: localEngine, model: model)

                let options = TranscriptionRequestOptions(
                    model: model,
                    language: languageHint,
                    diarize: true,
                    responseFormat: "verbose_json"
                )

                let raw = try await transcriptionWorker.transcribeChunk(
                    client: client,
                    meetingId: localMeetingId,
                    samples: chunk.samples,
                    sampleRate: chunk.sampleRate,
                    options: options
                )

                await MainActor.run {
                    self.applyTranscription(raw, offsetMs: chunk.offsetMs, source: chunk.source)
                }
            } catch {
                // If multi-engine route fails, immediately fall back to a known-good Whisper safety model.
                let fallbackModel = self.normalizedASRModelName(self.settings.asrSafetyModel)

                do {
                    let fallbackClient = try await self.resolveClient(for: .whisper)
                    try await self.ensureEnginePrepared(engine: .whisper, model: fallbackModel)

                    let fallbackRaw = try await transcriptionWorker.transcribeChunk(
                        client: fallbackClient,
                        meetingId: localMeetingId,
                        samples: chunk.samples,
                        sampleRate: chunk.sampleRate,
                        options: .init(
                            model: fallbackModel,
                            language: languageHint,
                            diarize: true,
                            responseFormat: "verbose_json"
                        )
                    )

                    await MainActor.run {
                        self.safetyFallbackCount += 1
                        self.lastRouteDescription = "whisper / \(fallbackModel) (safety fallback)"
                        self.applyTranscription(fallbackRaw, offsetMs: chunk.offsetMs, source: chunk.source)
                    }
                } catch {
                    await MainActor.run {
                        self.status = "Transcription error: \(error.localizedDescription)"
                    }
                }
            }

            await MainActor.run {
                self.activeTranscribeTask = nil
            }

            await MainActor.run {
                self.startNextTranscriptionIfNeeded()
            }
        }
    }

    private func enqueueBufferedChunk(samples: [Float], sampleRate: Double, source: AudioSource) {
        guard !samples.isEmpty else { return }

        let offsetMs = accumulatedDurationMs
        let durationMs = Int((Double(samples.count) / sampleRate) * 1000.0)
        accumulatedDurationMs += max(0, durationMs)

        pendingChunks.append(
            BufferedAudioChunk(samples: samples, sampleRate: sampleRate, offsetMs: offsetMs, source: source)
        )
        pendingChunkCount = pendingChunks.count

        if pendingChunks.count > maxPendingChunks {
            pendingChunks.removeFirst()
            droppedChunkCount += 1
            pendingChunkCount = pendingChunks.count
        }

        updateRecordingStatus()
    }

    private func applyTranscription(_ raw: [TranscriptSegment], offsetMs: Int, source: AudioSource) {
        if !raw.isEmpty {
            transcribedChunkCount += 1
        }

        var processed = pipeline.process(raw)

        for index in processed.indices {
            processed[index].startMs += offsetMs
            processed[index].endMs += offsetMs

            if source == .microphone {
                // Microphone audio is the local user — attribute unconditionally.
                processed[index].speakerId = "you"
                processed[index].speakerName = speakerNames["you"] ?? "You"
            } else {
                processed[index].speakerName = SpeakerNameResolver.displayName(
                    for: processed[index].speakerId,
                    speakerName: processed[index].speakerName,
                    names: speakerNames
                )
            }
        }

        segments.append(contentsOf: processed)
        rebuildRawTranscriptText()

        updateRecordingStatus()
    }

    private func effectiveFlushIntervalSeconds() -> Int {
        let configured = max(2, settings.chunkDurationSeconds)
        let model = selectedASRModel().lowercased()

        if model.contains("turbo") {
            return configured
        }

        if model.contains("large-v3") {
            return max(configured, 12)
        }

        if model.contains("large") {
            return max(configured, 10)
        }

        return configured
    }

    private func updateRecordingStatus(isTranscribing: Bool = false) {
        guard isRecording else {
            status = "Stopped"
            return
        }

        if isRealtimeStreamingActive {
            status = "Recording (realtime streaming)"
            return
        }

        if activeRemoteStreamingClient != nil {
            status = "Recording (remote WebSocket)"
            return
        }


        if safetyFallbackCount > 0 {
            status = "Recording (fallbacks \(safetyFallbackCount), queued \(pendingChunkCount))"
            return
        }

        if droppedChunkCount > 0 {
            status = "Recording (buffer warning: dropped \(droppedChunkCount) chunk(s), queued \(pendingChunkCount))"
            return
        }

        if isTranscribing || activeTranscribeTask != nil {
            status = "Recording (transcribing...)"
            return
        }

        if pendingChunkCount > 0 {
            status = "Recording (queued \(pendingChunkCount))"
            return
        }

        status = "Recording"
    }

    private func selectedASRModel() -> String {
        let route = routerDecision()
        return normalizedASRModelName(route.model)
    }

    private func routerDecision() -> RoutingDecision {
        let languageCode = settings.languageHint == "auto" ? "en" : settings.languageHint
        let parakeetEnabled = settings.enableExperimentalMultiEngine && settings.enableParakeetEnglishRoute
        let qwenEnabled = settings.enableExperimentalMultiEngine && settings.enableQwenMultilingualRoute
        let parakeetModel = settings.parakeetModel.trimmingCharacters(in: .whitespacesAndNewlines)
        let qwenModel = settings.qwenModel.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackModel = settings.asrFallbackModel.trimmingCharacters(in: .whitespacesAndNewlines)
        let safetyModel = settings.asrSafetyModel.trimmingCharacters(in: .whitespacesAndNewlines)

        let router = DefaultLanguageRouter(
            parakeetEnglishModel: parakeetModel.isEmpty ? "parakeet-tdt-0.6b-v3-coreml" : parakeetModel,
            qwenMultilingualModel: qwenModel.isEmpty ? "qwen3-asr-1.7b" : qwenModel,
            whisperFallbackModel: fallbackModel.isEmpty ? "distil-large-v3.5" : fallbackModel,
            whisperSafetyModel: safetyModel.isEmpty ? "medium" : safetyModel,
            enableParakeetEnglishRoute: parakeetEnabled,
            enableQwenMultilingualRoute: qwenEnabled
        )

        return router.decision(
            for: .init(
                languageCode: languageCode,
                confidence: nil,
                prefersRealtime: true
            )
        )
    }

    private func normalizedASRModelName(_ model: String) -> String {
        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else {
            return "distil-large-v3.5"
        }

        let aliases: [String: String] = [
            "distil-large-v3.5": "distil-whisper_distil-large-v3",
            "distil-large-v3": "distil-whisper_distil-large-v3",
            "large-v3-turbo": "openai_whisper-large-v3_turbo",
            "parakeet-tdt-0.6b-v2": "parakeet-tdt-0.6b-v2-coreml",
            "parakeet-tdt-0.6b-v2-coreml": "parakeet-tdt-0.6b-v2-coreml",
            "parakeet-tdt-0.6b-v3": "parakeet-tdt-0.6b-v3-coreml",
            "parakeet-tdt-0.6b-v3-coreml": "parakeet-tdt-0.6b-v3-coreml",
            "parakeet-tdt-1.1b": "parakeet-tdt-0.6b-v3-coreml",
            "qwen3-asr-1.7b": "qwen3-asr-1.7b"
        ]

        return aliases[trimmed] ?? model
    }

    private func resolveClient(for engine: ASREngine) async throws -> any ASRClient {
        if !settings.enableExperimentalMultiEngine || engine == .whisper {
            return asrClient
        }

        if let client = await engineRegistry.client(for: engine) {
            return client
        }

        throw CarelessWhisperError.invalidConfiguration("ASR engine \(engine.rawValue) is unavailable")
    }

    private static func buildEngineRegistry(settings: SettingsStore, whisperClient: any ASRClient) -> ASREngineRegistry {
        let parakeetClient: (any ASRClient)? = {
            guard settings.enableExperimentalMultiEngine else {
                return nil
            }
            return ParakeetLocalClient()
        }()

        let qwenClient: (any ASRClient)? = {
            guard settings.enableExperimentalMultiEngine, settings.enableQwenMultilingualRoute else {
                return nil
            }
            return QwenLocalClient()
        }()

        return ASREngineRegistry(
            whisperClient: whisperClient,
            parakeetClient: parakeetClient,
            qwenClient: qwenClient
        )
    }

    private func refreshEngineStatus() {
        guard settings.enableExperimentalMultiEngine else {
            engineStatus = "Mode: Whisper-only"
            return
        }

        if settings.enableParakeetEnglishRoute && settings.enableQwenMultilingualRoute {
            engineStatus = "Mode: Multi-engine local (Parakeet + Qwen + Whisper fallback)"
        } else if settings.enableParakeetEnglishRoute {
            engineStatus = "Mode: Multi-engine local (Parakeet + Whisper fallback; Qwen disabled)"
        } else {
            engineStatus = "Mode: Multi-engine local (Whisper fallback routes only)"
        }

        if settings.enableFluidAudioStreaming && settings.enableParakeetEnglishRoute {
            engineStatus += " · Realtime streaming enabled"
        }

        refreshBaselineAssessment()
    }

    private func refreshBaselineAssessment() {
        let route = routerDecision()
        let capabilities = route.engine.capabilities
        var parts: [String] = []

        parts.append("Route: \(route.engine.rawValue)")
        parts.append("Streaming: \(capabilities.supportsRealtimeStreaming ? "ready" : "not-ready")")
        parts.append("VAD: \(capabilities.supportsBuiltInVAD ? "ready" : "not-ready")")
        parts.append("Diarization: \(capabilities.supportsAdvancedDiarization ? "ready" : "not-ready")")

        let downloadConfig = settings.modelDownloadConfig
        if downloadConfig.hasCustomRegistry {
            parts.append("Registry: custom")
        }
        if downloadConfig.hasProxy {
            parts.append("Proxy: configured")
        }

        baselineAssessment = parts.joined(separator: " · ")
    }

    private func evaluateModelReadiness() async {
        guard settings.enableExperimentalMultiEngine else {
            parakeetReadinessStatus = "Disabled"
            qwenReadinessStatus = "Disabled"
            parakeetReadinessError = ""
            qwenReadinessError = ""
            return
        }

        if settings.enableParakeetEnglishRoute {
            let parakeetModel = normalizedASRModelName(settings.parakeetModel)
            parakeetReadinessStatus = "Preparing/downloading \(parakeetModel)..."
            parakeetReadinessError = ""

            do {
                try await ensureEnginePrepared(engine: .parakeetV2, model: parakeetModel)
                parakeetReadinessStatus = "Ready (\(parakeetModel))"
                parakeetReadinessError = ""
            } catch {
                let reason = abbreviatedReadinessError(error)
                parakeetReadinessStatus = "Failed (\(parakeetModel))"
                parakeetReadinessError = reason
                print("[ASR readiness] Parakeet failed for model \(parakeetModel): \(reason)")
            }
        } else {
            parakeetReadinessStatus = "Disabled"
            parakeetReadinessError = ""
        }

        if settings.enableQwenMultilingualRoute {
            let qwenModel = normalizedASRModelName(settings.qwenModel)
            qwenReadinessStatus = "Preparing/downloading \(qwenModel)..."
            qwenReadinessError = ""
            do {
                try await ensureEnginePrepared(engine: .qwen3, model: qwenModel)
                qwenReadinessStatus = "Ready (\(qwenModel))"
                qwenReadinessError = ""
            } catch {
                let reason = abbreviatedReadinessError(error)
                qwenReadinessStatus = "Failed (\(qwenModel))"
                qwenReadinessError = reason
                print("[ASR readiness] Qwen failed for model \(qwenModel): \(reason)")
            }
        } else {
            qwenReadinessStatus = "Disabled (using Whisper fallback)"
            qwenReadinessError = ""
        }
    }

    private func abbreviatedReadinessError(_ error: Error) -> String {
        let message: String
        if let known = error as? CarelessWhisperError,
           let description = known.errorDescription {
            message = description
        } else {
            message = error.localizedDescription
        }

        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > 120 else { return trimmed }
        let index = trimmed.index(trimmed.startIndex, offsetBy: 120)
        return "\(trimmed[..<index])..."
    }

    private func ensureEnginePrepared(engine: ASREngine, model: String) async throws {
        let normalizedModel = normalizedASRModelName(model)
        let cacheKey = "\(engine.rawValue)::\(normalizedModel)"

        if preparedEngineModels[engine, default: []].contains(normalizedModel) {
            return
        }

        if let task = preparingEngineTasks[cacheKey] {
            try await task.value
            preparedEngineModels[engine, default: []].insert(normalizedModel)
            return
        }

        let client = try await resolveClient(for: engine)
        let task = Task<Void, Error> {
            try await client.prepare(model: normalizedModel)
        }

        preparingEngineTasks[cacheKey] = task

        defer {
            preparingEngineTasks.removeValue(forKey: cacheKey)
        }

        try await task.value
        preparedEngineModels[engine, default: []].insert(normalizedModel)
    }

    @discardableResult
    private func openAICompatibleModelsEndpoint(from baseURL: String) -> URL? {
        guard var components = URLComponents(string: baseURL) else {
            return nil
        }

        var path = components.path
        while path.hasSuffix("/") {
            path.removeLast()
        }

        if path.hasSuffix("/chat/completions") {
            path = String(path.dropLast("/chat/completions".count))
        }

        if path.isEmpty {
            path = "/v1/models"
        } else if path.hasSuffix("/v1") {
            path += "/models"
        } else {
            path += "/v1/models"
        }

        components.path = path
        components.query = nil
        return components.url
    }

    private func normalizedModelList(from input: [String]) -> [String] {
        var seen: Set<String> = []
        let unique = input
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .filter { seen.insert($0).inserted }

        return unique.sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    private func startErrorMessage(for error: Error) -> String {
        if let error = error as? CarelessWhisperError,
           let description = error.errorDescription {
            return description
        }

        let message = error.localizedDescription
        if message.lowercased().contains("screen recording") {
            return "System audio capture failed — grant Screen Recording permission in System Settings > Privacy & Security."
        }
        if message.lowercased().contains("microphone") {
            return "Microphone capture failed — grant Microphone permission in System Settings > Privacy & Security."
        }

        return "Failed to start: \(message)"
    }

    // MARK: - Summary

    private func buildMeetingSummary(transcript: [TranscriptSegment]) async throws -> MeetingSummary {
        switch settings.providerKind {
        case .localHeuristic:
            return localHeuristicSummary(from: transcript)

        case .openAICompatible:
            guard let baseURL = URL(string: settings.providerBaseURL) else {
                throw CarelessWhisperError.invalidConfiguration("Invalid OpenAI-compatible base URL")
            }

            let provider = OpenAICompatibleProvider(
                id: "openai-compatible",
                baseURL: baseURL,
                apiKey: settings.providerApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : settings.providerApiKey,
                additionalHeaders: settings.providerAdditionalHeaders
            )

            let service = MeetingIntelligenceService(provider: provider, model: settings.providerModel)
            return try await service.generate(meetingId: meetingId, title: settings.meetingTitle, transcript: transcript)

        case .anthropic:
            let key = settings.providerApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else {
                throw CarelessWhisperError.invalidConfiguration("Anthropic API key is required")
            }

            let model = settings.providerModel.trimmingCharacters(in: .whitespacesAndNewlines)
            let provider = AnthropicProvider(
                apiKey: key,
                modelDefault: model.isEmpty ? "claude-sonnet-4-5" : model
            )

            let service = MeetingIntelligenceService(provider: provider, model: model)
            return try await service.generate(meetingId: meetingId, title: settings.meetingTitle, transcript: transcript)

        case .azureOpenAI:
            guard let endpoint = URL(string: settings.providerBaseURL) else {
                throw CarelessWhisperError.invalidConfiguration("Invalid Azure endpoint URL")
            }

            let key = settings.providerApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else {
                throw CarelessWhisperError.invalidConfiguration("Azure API key is required")
            }

            let deployment = settings.azureDeployment.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !deployment.isEmpty else {
                throw CarelessWhisperError.invalidConfiguration("Azure deployment is required")
            }

            let provider = AzureOpenAIProvider(
                endpoint: endpoint,
                deployment: deployment,
                apiVersion: settings.azureApiVersion,
                apiKey: key
            )

            let service = MeetingIntelligenceService(provider: provider, model: settings.providerModel)
            return try await service.generate(meetingId: meetingId, title: settings.meetingTitle, transcript: transcript)
        }
    }

    // MARK: - Connectors

    private func buildConnectors() -> [any TranscriptConnector] {
        var connectors: [any TranscriptConnector] = []

        if settings.exportToObsidian {
            let vaultPath = settings.obsidianVaultPath.trimmingCharacters(in: .whitespacesAndNewlines)
            if !vaultPath.isEmpty {
                connectors.append(
                    ObsidianConnector(
                        config: .init(vaultPath: vaultPath, folder: settings.obsidianFolder)
                    )
                )
            }
        }

        if settings.exportToWebhook {
            if let url = URL(string: settings.webhookURL.trimmingCharacters(in: .whitespacesAndNewlines)) {
                var headers: [String: String] = [:]
                let token = settings.webhookBearerToken.trimmingCharacters(in: .whitespacesAndNewlines)
                if !token.isEmpty {
                    headers["Authorization"] = "Bearer \(token)"
                }

                connectors.append(
                    WebhookConnector(endpoint: url, headers: headers)
                )
            }
        }

        if settings.exportToNotion {
            let token = settings.notionToken.trimmingCharacters(in: .whitespacesAndNewlines)
            let db = settings.notionDatabaseId.trimmingCharacters(in: .whitespacesAndNewlines)
            if !token.isEmpty, !db.isEmpty {
                connectors.append(
                    NotionConnector(config: .init(token: token, parentDatabaseId: db))
                )
            }
        }

        if settings.exportToFolder {
            let path = settings.folderExportPath.trimmingCharacters(in: .whitespacesAndNewlines)
            if !path.isEmpty {
                connectors.append(
                    FolderConnector(
                        config: .init(
                            directoryPath: path,
                            folder: settings.folderExportSubfolder,
                            frontMatterTags: settings.folderExportTagList
                        )
                    )
                )
            }
        }

        return connectors
    }

    private func runConnectors(summary: MeetingSummary, transcript: [TranscriptSegment]) async -> ConnectorFanoutResult? {
        let connectors = buildConnectors()

        guard !connectors.isEmpty else {
            return nil
        }

        let queue = ConnectorDeliveryQueue(
            connectors: connectors,
            config: .init(maxAttempts: 3, initialBackoffMs: 500, deadLetterDirectory: deadLetterDirectory)
        )

        return await queue.deliver(meeting: summary, transcript: transcript)
    }

    // MARK: - Local heuristic

    private func localHeuristicSummary(from transcript: [TranscriptSegment]) -> MeetingSummary {
        let topLines = transcript.prefix(5).map { $0.text }

        let actions = transcript
            .filter { segment in
                let text = segment.text.lowercased()
                return text.contains("action") || text.contains("todo") || text.contains("follow up")
            }
            .prefix(5)
            .map { ActionItem(task: $0.text) }

        let decisions = transcript
            .filter { segment in
                let text = segment.text.lowercased()
                return text.contains("decide") || text.contains("decision")
            }
            .prefix(5)
            .map { $0.text }

        return MeetingSummary(
            meetingId: meetingId,
            title: settings.meetingTitle,
            summary: topLines.joined(separator: " "),
            minutes: topLines,
            actionItems: actions,
            decisions: decisions
        )
    }

    // MARK: - Rendering

    private func renderSummary(_ summary: MeetingSummary) -> String {
        SessionHistoryFormatting.renderSummary(summary)
    }

    private func rebuildRawTranscriptText() {
        rawTranscriptText = segments.map { segment in
            let speaker = SpeakerNameResolver.displayName(
                for: segment.speakerId,
                speakerName: segment.speakerName,
                names: speakerNames
            )
            let start = String(format: "%.1f", Double(segment.startMs) / 1000)
            let end = String(format: "%.1f", Double(segment.endMs) / 1000)
            return "[\(start)-\(end)] \(speaker): \(segment.text)"
        }.joined(separator: "\n")
    }

    nonisolated private static func audioMetrics(for samples: [Float]) -> (peak: Float, rms: Float) {
        guard !samples.isEmpty else {
            return (0, 0)
        }

        var peak: Float = 0
        var sumSquares: Float = 0

        for sample in samples {
            let absolute = abs(sample)
            if absolute > peak {
                peak = absolute
            }
            sumSquares += sample * sample
        }

        let rms = sqrt(sumSquares / Float(samples.count))
        return (peak, rms)
    }
}

private struct OpenAICompatibleModelListResponse: Decodable {
    struct Item: Decodable {
        let id: String
    }

    let data: [Item]
}
