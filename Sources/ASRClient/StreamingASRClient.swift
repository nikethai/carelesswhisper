import Foundation
import Core

public protocol StreamingASRClient: ASRClient {
    func beginStreaming(meetingId: UUID, options: TranscriptionRequestOptions) async throws
    func transcribeStreamingChunk(samples: [Float], sampleRate: Double) async throws -> [TranscriptSegment]
    func endStreaming() async throws -> [TranscriptSegment]
}

public extension StreamingASRClient {
    func endStreaming() async throws -> [TranscriptSegment] { [] }
}

public extension ASRClient {
    var supportsStreamingASR: Bool {
        self is any StreamingASRClient
    }
}

