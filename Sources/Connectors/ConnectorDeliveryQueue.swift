import Foundation
import Core

public struct DeliveryQueueConfig: Sendable {
    public var maxAttempts: Int
    public var initialBackoffMs: UInt64
    public var deadLetterDirectory: URL

    public init(
        maxAttempts: Int = 3,
        initialBackoffMs: UInt64 = 500,
        deadLetterDirectory: URL
    ) {
        self.maxAttempts = maxAttempts
        self.initialBackoffMs = initialBackoffMs
        self.deadLetterDirectory = deadLetterDirectory
    }
}

public struct DeadLetterEvent: Codable, Sendable {
    public let timestampISO: String
    public let connectorId: String
    public let attempt: Int
    public let errorMessage: String
    public let meeting: MeetingSummary
    public let transcript: [TranscriptSegment]
}

public actor ConnectorDeliveryQueue {
    private var connectors: [any TranscriptConnector]
    private var config: DeliveryQueueConfig

    public init(connectors: [any TranscriptConnector], config: DeliveryQueueConfig) {
        self.connectors = connectors
        self.config = config
    }

    public func deliver(meeting: MeetingSummary, transcript: [TranscriptSegment]) async -> ConnectorFanoutResult {
        var succeeded: [String] = []
        var failed: [String: String] = [:]

        for connector in connectors {
            do {
                try await sendWithRetry(connector: connector, meeting: meeting, transcript: transcript)
                succeeded.append(connector.id)
            } catch {
                failed[connector.id] = error.localizedDescription
            }
        }

        return ConnectorFanoutResult(succeeded: succeeded, failed: failed)
    }

    private func sendWithRetry(
        connector: any TranscriptConnector,
        meeting: MeetingSummary,
        transcript: [TranscriptSegment]
    ) async throws {
        var backoff = config.initialBackoffMs

        for attempt in 1...max(1, config.maxAttempts) {
            do {
                try await connector.send(meeting: meeting, transcript: transcript)
                return
            } catch {
                if attempt == config.maxAttempts {
                    try await writeDeadLetter(
                        connectorId: connector.id,
                        attempt: attempt,
                        meeting: meeting,
                        transcript: transcript,
                        errorMessage: error.localizedDescription
                    )
                    throw error
                }

                try? await Task.sleep(nanoseconds: backoff * 1_000_000)
                backoff *= 2
            }
        }
    }

    private func writeDeadLetter(
        connectorId: String,
        attempt: Int,
        meeting: MeetingSummary,
        transcript: [TranscriptSegment],
        errorMessage: String
    ) async throws {
        try FileManager.default.createDirectory(at: config.deadLetterDirectory, withIntermediateDirectories: true)

        let event = DeadLetterEvent(
            timestampISO: ISO8601DateFormatter().string(from: Date()),
            connectorId: connectorId,
            attempt: attempt,
            errorMessage: errorMessage,
            meeting: meeting,
            transcript: transcript
        )

        let data = try JSONEncoder().encode(event)
        let fileName = "dead-letter-\(connectorId)-\(UUID().uuidString).json"
        let fileURL = config.deadLetterDirectory.appending(path: fileName)
        try data.write(to: fileURL)
    }
}
