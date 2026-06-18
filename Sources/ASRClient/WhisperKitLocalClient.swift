import Foundation
import Core
@preconcurrency import WhisperKit

public actor WhisperKitLocalClient: ASRClient {
    private var pipelines: [String: WhisperKit] = [:]

    public init() {}

    public func prepare(model: String) async throws {
        _ = try await pipeline(for: model)
    }

    public func transcribeFile(
        meetingId: UUID,
        fileURL: URL,
        options: TranscriptionRequestOptions
    ) async throws -> [TranscriptSegment] {
        let pipeline = try await pipeline(for: options.model)
        let results = try await pipeline.transcribe(audioPath: fileURL.path)

        let fallbackLanguage = options.language ?? "en"
        var output: [TranscriptSegment] = []

        for result in results {
            let resultLanguage = result.language

            if !result.segments.isEmpty {
                for segment in result.segments {
                    let text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { continue }

                    let startMs = Int((segment.start) * 1000)
                    let endMs = Int((segment.end) * 1000)
                    // avgLogprob is negative (typically -0.3 to -3.0).
                    // Normalize to 0–1 range for consistency with WhisperServerClient
                    // which uses (1.0 - noSpeechProb).
                    let normalizedConfidence = max(0.0, min(1.0, 1.0 + Double(segment.avgLogprob)))

                    output.append(
                        TranscriptSegment(
                            meetingId: meetingId,
                            startMs: startMs,
                            endMs: max(endMs, startMs),
                            language: resultLanguage,
                            text: text,
                            confidence: normalizedConfidence,
                            source: .whisper,
                            isSilence: normalizedConfidence < 0.15
                        )
                    )
                }
            } else {
                let text = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { continue }

                output.append(
                    TranscriptSegment(
                        meetingId: meetingId,
                        startMs: 0,
                        endMs: 0,
                        language: resultLanguage.isEmpty ? fallbackLanguage : resultLanguage,
                        text: text,
                        source: .whisper,
                        isSilence: false
                    )
                )
            }
        }

        return output
    }

    private func pipeline(for model: String) async throws -> WhisperKit {
        if let existing = pipelines[model] {
            return existing
        }

        let config = WhisperKitConfig(model: model)
        let pipeline = try await WhisperKit(config)
        pipelines[model] = pipeline
        return pipeline
    }
}
