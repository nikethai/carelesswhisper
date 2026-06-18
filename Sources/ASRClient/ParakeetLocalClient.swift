import Foundation
import Core
#if canImport(AVFoundation)
@preconcurrency import AVFoundation
#endif

#if canImport(FluidAudio)
@preconcurrency import FluidAudio

public actor ParakeetLocalClient: StreamingASRClient {
    private var asrManager: AsrManager?
    private var loadedModels: AsrModels?
    private var loadedVersion: AsrModelVersion?
    private var streamingManager: StreamingAsrManager?
    private var streamingMeetingId: UUID?
    private var streamingOptions: TranscriptionRequestOptions?
    private var streamingUpdatesTask: Task<Void, Never>?
    private var streamingConfirmedSegments: [TranscriptSegment] = []
    private var streamingVolatileSegment: TranscriptSegment?
    private var streamingSegmentSignatures: Set<String> = []
    private var streamingSource: AudioSource = .microphone

    public init() {}

    public func prepare(model: String) async throws {
        let version = try parakeetVersion(for: model)
        if asrManager != nil, loadedVersion == version {
            return
        }

        do {
            let models = try await AsrModels.downloadAndLoad(version: version)
            let manager = AsrManager(config: .init())
            try await manager.initialize(models: models)
            asrManager = manager
            loadedModels = models
            loadedVersion = version
        } catch {
            // Clear any partial state so the next retry starts from a known-good baseline.
            asrManager = nil
            loadedModels = nil
            loadedVersion = nil
            throw CarelessWhisperError.requestFailed(
                "Failed to initialize Parakeet model '\(model)': \(error.localizedDescription)"
            )
        }
    }

    public func transcribeFile(
        meetingId: UUID,
        fileURL: URL,
        options: TranscriptionRequestOptions
    ) async throws -> [TranscriptSegment] {
        let version = try parakeetVersion(for: options.model)
        if asrManager == nil || loadedVersion != version {
            try await prepare(model: options.model)
        }

        guard let manager = asrManager else {
            throw CarelessWhisperError.invalidConfiguration("Parakeet manager is not initialized")
        }

        let preparedClip = try prepareClipForParakeetIfNeeded(fileURL)
        defer { preparedClip.cleanup() }

        let result = try await manager.transcribe(preparedClip.url)
        let text = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            return []
        }

        let confidence = Double(max(0.0, min(1.0, result.confidence)))
        let durationMs = Int(max(0, result.duration * 1000.0))

        return [
            TranscriptSegment(
                meetingId: meetingId,
                startMs: 0,
                endMs: durationMs,
                language: options.language ?? "en",
                text: text,
                confidence: confidence,
                source: .parakeetV2,
                isSilence: confidence < 0.15
            )
        ]
    }

    public func beginStreaming(meetingId: UUID, options: TranscriptionRequestOptions) async throws {
        let version = try parakeetVersion(for: options.model)
        if asrManager == nil || loadedVersion != version {
            try await prepare(model: options.model)
        }

        guard let models = loadedModels else {
            throw CarelessWhisperError.invalidConfiguration("Parakeet manager is not initialized")
        }

        // Tear down previous stream state if needed.
        if let existing = streamingManager {
            await existing.cancel()
        }
        streamingUpdatesTask?.cancel()
        streamingUpdatesTask = nil

        let streamManager = StreamingAsrManager(config: .streaming)
        try await streamManager.start(models: models, source: streamingSource)

        streamingManager = streamManager
        streamingMeetingId = meetingId
        streamingOptions = options
        streamingConfirmedSegments = []
        streamingVolatileSegment = nil
        streamingSegmentSignatures = []

        // Consume updates in background and accumulate transcript segments.
        streamingUpdatesTask = Task { [weak self] in
            guard let self else { return }
            let updates = await streamManager.transcriptionUpdates
            for await update in updates {
                await self.consumeStreamingUpdate(update)
            }
        }
    }

    public func transcribeStreamingChunk(samples: [Float], sampleRate: Double) async throws -> [TranscriptSegment] {
        guard let streamManager = streamingManager else {
            throw CarelessWhisperError.invalidConfiguration("Parakeet streaming session is not started")
        }

        try await forwardStreamingToFluidAudio(
            samples: samples,
            sampleRate: sampleRate,
            streamManager: streamManager
        )

        return streamingSnapshot()
    }

    public func endStreaming() async throws -> [TranscriptSegment] {
        guard let streamManager = streamingManager else {
            return streamingSnapshot()
        }

        _ = try await streamManager.finish()
        streamingUpdatesTask?.cancel()
        streamingUpdatesTask = nil
        streamingManager = nil
        streamingMeetingId = nil
        streamingOptions = nil

        return streamingSnapshot()
    }

    private func parakeetVersion(for model: String) throws -> AsrModelVersion {
        let lower = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if lower == "parakeet-tdt-0.6b-v2-coreml" || lower == "parakeet-tdt-0.6b-v2" || (lower.contains("0.6b") && lower.contains("v2")) {
            return .v2
        }

        if lower == "parakeet-tdt-0.6b-v3-coreml" || lower == "parakeet-tdt-0.6b-v3" || lower.contains("1.1b") || lower.contains("v3") {
            return .v3
        }

        throw CarelessWhisperError.invalidConfiguration(
            "Unsupported Parakeet model '\(model)'. Use Parakeet model IDs (for example `parakeet-tdt-0.6b-v3-coreml`)."
        )
    }

    #if canImport(AVFoundation)
    private struct PreparedClip {
        let url: URL
        let cleanupURL: URL?

        func cleanup() {
            guard let cleanupURL else { return }
            try? FileManager.default.removeItem(at: cleanupURL)
        }
    }

    // Parakeet can behave poorly on very short chunks; pad to minimum duration.
    private func prepareClipForParakeetIfNeeded(_ url: URL, minimumDuration: TimeInterval = 1.5) throws -> PreparedClip {
        let input = try AVAudioFile(forReading: url)
        let format = input.processingFormat
        let duration = Double(input.length) / format.sampleRate

        guard duration < minimumDuration else {
            return PreparedClip(url: url, cleanupURL: nil)
        }

        guard format.commonFormat == .pcmFormatFloat32,
              format.channelCount == 1,
              let buffer = AVAudioPCMBuffer(
                pcmFormat: format,
                frameCapacity: AVAudioFrameCount(ceil(minimumDuration * format.sampleRate))
              ) else {
            // If we cannot safely pad this format, proceed without transformation.
            return PreparedClip(url: url, cleanupURL: nil)
        }

        try input.read(into: buffer)

        let minFrames = AVAudioFrameCount(ceil(minimumDuration * format.sampleRate))
        if buffer.frameLength < minFrames,
           let channel = buffer.floatChannelData?.pointee {
            let start = Int(buffer.frameLength)
            let count = Int(minFrames - buffer.frameLength)
            channel.advanced(by: start).initialize(repeating: 0, count: count)
            buffer.frameLength = minFrames
        }

        let paddedURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("parakeet-padded-\(UUID().uuidString).wav")

        let output = try AVAudioFile(
            forWriting: paddedURL,
            settings: format.settings,
            commonFormat: format.commonFormat,
            interleaved: format.isInterleaved
        )
        try output.write(from: buffer)

        return PreparedClip(url: paddedURL, cleanupURL: paddedURL)
    }

    private func consumeStreamingUpdate(_ update: StreamingTranscriptionUpdate) {
        guard let meetingId = streamingMeetingId else { return }

        let text = update.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        let startMs = Int((update.tokenTimings.first?.startTime ?? 0) * 1000)
        let endMs = Int((update.tokenTimings.last?.endTime ?? update.tokenTimings.first?.endTime ?? 0) * 1000)
        let segment = TranscriptSegment(
            meetingId: meetingId,
            startMs: max(0, startMs),
            endMs: max(endMs, startMs),
            language: streamingOptions?.language ?? "en",
            text: text,
            confidence: update.isConfirmed ? Double(max(0.0, min(1.0, update.confidence))) : nil,
            source: .parakeetV2,
            isSilence: false
        )

        if update.isConfirmed {
            let signature = segmentSignature(segment)
            if !streamingSegmentSignatures.contains(signature) {
                streamingSegmentSignatures.insert(signature)
                streamingConfirmedSegments.append(segment)
            }

            if streamingVolatileSegment?.text == segment.text {
                streamingVolatileSegment = nil
            }
        } else {
            streamingVolatileSegment = segment
        }
    }

    private func streamingSnapshot() -> [TranscriptSegment] {
        if let volatile = streamingVolatileSegment {
            return streamingConfirmedSegments + [volatile]
        }
        return streamingConfirmedSegments
    }

    private func segmentSignature(_ segment: TranscriptSegment) -> String {
        "\(segment.startMs):\(segment.endMs):\(segment.text.lowercased())"
    }

    #if canImport(AVFoundation)
    private func forwardStreamingToFluidAudio(
        samples: [Float],
        sampleRate: Double,
        streamManager: StreamingAsrManager
    ) async throws {
        guard let buffer = makeAudioBuffer(samples: samples, sampleRate: sampleRate) else {
            throw CarelessWhisperError.invalidConfiguration("Unable to create streaming audio buffer")
        }
        await streamManager.streamAudio(buffer)
    }
    #else
    private func forwardStreamingToFluidAudio(
        samples: [Float],
        sampleRate: Double,
        streamManager: StreamingAsrManager
    ) async throws {
        _ = samples
        _ = sampleRate
        _ = streamManager
        throw CarelessWhisperError.invalidConfiguration("Streaming requires AVFoundation")
    }
    #endif

    private func makeAudioBuffer(samples: [Float], sampleRate: Double) -> AVAudioPCMBuffer? {
        guard !samples.isEmpty,
              sampleRate > 0,
              let format = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: sampleRate,
                channels: 1,
                interleaved: false
              ),
              let buffer = AVAudioPCMBuffer(
                pcmFormat: format,
                frameCapacity: AVAudioFrameCount(samples.count)
              ) else {
            return nil
        }

        buffer.frameLength = AVAudioFrameCount(samples.count)
        guard let channel = buffer.floatChannelData?.pointee else {
            return nil
        }

        samples.withUnsafeBufferPointer { src in
            channel.update(from: src.baseAddress!, count: samples.count)
        }

        return buffer
    }
    #else
    private struct PreparedClip {
        let url: URL
        let cleanupURL: URL?

        func cleanup() {
            guard let cleanupURL else { return }
            try? FileManager.default.removeItem(at: cleanupURL)
        }
    }

    private func prepareClipForParakeetIfNeeded(_ url: URL, minimumDuration: TimeInterval = 1.5) throws -> PreparedClip {
        _ = minimumDuration
        return PreparedClip(url: url, cleanupURL: nil)
    }

    private func consumeStreamingUpdate(_ update: StreamingTranscriptionUpdate) {
        _ = update
    }

    private func forwardStreamingToFluidAudio(
        samples: [Float],
        sampleRate: Double,
        streamManager: StreamingAsrManager
    ) async throws {
        _ = samples
        _ = sampleRate
        _ = streamManager
    }
    #endif
}
#else
public actor ParakeetLocalClient: StreamingASRClient {
    public init() {}

    public func prepare(model: String) async throws {
        throw CarelessWhisperError.invalidConfiguration(
            "Parakeet local runtime (FluidAudio) is not available in this build."
        )
    }

    public func transcribeFile(
        meetingId: UUID,
        fileURL: URL,
        options: TranscriptionRequestOptions
    ) async throws -> [TranscriptSegment] {
        throw CarelessWhisperError.invalidConfiguration(
            "Parakeet local runtime (FluidAudio) is not available in this build."
        )
    }

    public func beginStreaming(meetingId: UUID, options: TranscriptionRequestOptions) async throws {
        _ = meetingId
        _ = options
        throw CarelessWhisperError.invalidConfiguration(
            "Parakeet local runtime (FluidAudio) is not available in this build."
        )
    }

    public func transcribeStreamingChunk(samples: [Float], sampleRate: Double) async throws -> [TranscriptSegment] {
        _ = samples
        _ = sampleRate
        throw CarelessWhisperError.invalidConfiguration(
            "Parakeet local runtime (FluidAudio) is not available in this build."
        )
    }

    public func endStreaming() async throws -> [TranscriptSegment] {
        throw CarelessWhisperError.invalidConfiguration(
            "Parakeet local runtime (FluidAudio) is not available in this build."
        )
    }
}
#endif
