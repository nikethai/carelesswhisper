import Foundation
import Core

public struct ConnectorFanoutResult: Sendable {
    public var succeeded: [String]
    public var failed: [String: String]

    public init(succeeded: [String], failed: [String: String]) {
        self.succeeded = succeeded
        self.failed = failed
    }
}

public struct ConnectorFanout {
    public var connectors: [any TranscriptConnector]

    public init(connectors: [any TranscriptConnector]) {
        self.connectors = connectors
    }

    public func sendAll(meeting: MeetingSummary, transcript: [TranscriptSegment]) async -> ConnectorFanoutResult {
        var succeeded: [String] = []
        var failed: [String: String] = [:]

        for connector in connectors {
            do {
                try await connector.send(meeting: meeting, transcript: transcript)
                succeeded.append(connector.id)
            } catch {
                failed[connector.id] = error.localizedDescription
            }
        }

        return ConnectorFanoutResult(succeeded: succeeded, failed: failed)
    }
}
