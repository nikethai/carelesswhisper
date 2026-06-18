import Foundation
import Core

public actor QwenLocalClient: ASRClient {
    public init() {}

    public func prepare(model: String) async throws {
        throw CarelessWhisperError.invalidConfiguration(
            "Qwen local runtime is not integrated yet. Route currently falls back to Whisper models."
        )
    }

    public func transcribeFile(
        meetingId: UUID,
        fileURL: URL,
        options: TranscriptionRequestOptions
    ) async throws -> [TranscriptSegment] {
        throw CarelessWhisperError.invalidConfiguration(
            "Qwen local runtime is not integrated yet. Route currently falls back to Whisper models."
        )
    }
}
