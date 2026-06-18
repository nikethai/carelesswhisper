import Foundation
import Core

public struct TranscriptionRequestOptions: Equatable, Sendable {
    public var model: String
    public var language: String?
    public var diarize: Bool
    public var responseFormat: String

    public init(
        model: String,
        language: String? = nil,
        diarize: Bool = true,
        responseFormat: String = "verbose_json"
    ) {
        self.model = model
        self.language = language
        self.diarize = diarize
        self.responseFormat = responseFormat
    }
}

public protocol ASRClient: Sendable {
    func prepare(model: String) async throws

    func transcribeFile(
        meetingId: UUID,
        fileURL: URL,
        options: TranscriptionRequestOptions
    ) async throws -> [TranscriptSegment]
}

public extension ASRClient {
    func prepare(model: String) async throws {}
}
