import Foundation
import Core
import ASRClient

actor TranscriptionWorker {
    func transcribeChunk(
        client: any ASRClient,
        meetingId: UUID,
        samples: [Float],
        sampleRate: Double,
        options: TranscriptionRequestOptions
    ) async throws -> [TranscriptSegment] {
        let chunkURL = FileManager.default.temporaryDirectory
            .appending(path: "cw-chunk-\(UUID().uuidString).wav")

        try PCMChunkWriter.writeMonoWAV(samples: samples, sampleRate: sampleRate, to: chunkURL)
        defer {
            try? FileManager.default.removeItem(at: chunkURL)
        }

        return try await client.transcribeFile(
            meetingId: meetingId,
            fileURL: chunkURL,
            options: options
        )
    }
}
