import Foundation
import Core

public protocol TranscriptConnector: Sendable {
    var id: String { get }
    func send(meeting: MeetingSummary, transcript: [TranscriptSegment]) async throws
}

public struct ConnectorError: Error, LocalizedError, Sendable {
    public let connectorId: String
    public let underlying: Error

    public init(connectorId: String, underlying: Error) {
        self.connectorId = connectorId
        self.underlying = underlying
    }

    public var errorDescription: String? {
        "Connector \(connectorId) failed: \(underlying.localizedDescription)"
    }
}
