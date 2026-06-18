import Foundation
import Core

public struct WebhookPayload: Codable, Equatable, Sendable {
    public var schemaVersion: String
    public var generatedAtISO: String
    public var meeting: MeetingSummary
    public var transcript: [TranscriptSegment]

    public init(
        schemaVersion: String = "1.0",
        generatedAtISO: String,
        meeting: MeetingSummary,
        transcript: [TranscriptSegment]
    ) {
        self.schemaVersion = schemaVersion
        self.generatedAtISO = generatedAtISO
        self.meeting = meeting
        self.transcript = transcript
    }
}

public struct WebhookConnector: TranscriptConnector {
    public var id: String
    public var endpoint: URL
    public var headers: [String: String]
    public var httpClient: HTTPClient

    public init(
        id: String = "webhook",
        endpoint: URL,
        headers: [String: String] = [:],
        httpClient: HTTPClient = URLSessionHTTPClient()
    ) {
        self.id = id
        self.endpoint = endpoint
        self.headers = headers
        self.httpClient = httpClient
    }

    public func send(meeting: MeetingSummary, transcript: [TranscriptSegment]) async throws {
        let payload = WebhookPayload(
            generatedAtISO: ISO8601DateFormatter().string(from: Date()),
            meeting: meeting,
            transcript: transcript
        )

        let requestBody = try JSONEncoder().encode(payload)
        var requestHeaders = headers
        requestHeaders["Content-Type"] = "application/json"

        let request = HTTPRequest(
            url: endpoint,
            method: "POST",
            headers: requestHeaders,
            body: requestBody
        )

        let response = try await httpClient.send(request)
        guard (200..<300).contains(response.statusCode) else {
            throw CarelessWhisperError.requestFailed("Webhook returned \(response.statusCode)")
        }
    }
}
