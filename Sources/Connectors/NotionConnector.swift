import Foundation
import Core

public struct NotionConnectorConfig: Equatable, Sendable {
    public var token: String
    public var parentDatabaseId: String
    public var notionVersion: String

    public init(token: String, parentDatabaseId: String, notionVersion: String = "2022-06-28") {
        self.token = token
        self.parentDatabaseId = parentDatabaseId
        self.notionVersion = notionVersion
    }
}

public struct NotionConnector: TranscriptConnector {
    public var id: String
    public var config: NotionConnectorConfig
    public var httpClient: HTTPClient

    public init(
        id: String = "notion",
        config: NotionConnectorConfig,
        httpClient: HTTPClient = URLSessionHTTPClient()
    ) {
        self.id = id
        self.config = config
        self.httpClient = httpClient
    }

    public func send(meeting: MeetingSummary, transcript: [TranscriptSegment]) async throws {
        guard !config.token.isEmpty else {
            throw CarelessWhisperError.invalidConfiguration("Notion token is empty")
        }

        let endpoint = URL(string: "https://api.notion.com/v1/pages")!
        let payload = buildPayload(meeting: meeting, transcript: transcript)
        let data = try JSONSerialization.data(withJSONObject: payload, options: [])

        let request = HTTPRequest(
            url: endpoint,
            method: "POST",
            headers: [
                "Authorization": "Bearer \(config.token)",
                "Notion-Version": config.notionVersion,
                "Content-Type": "application/json"
            ],
            body: data
        )

        let response = try await httpClient.send(request)
        guard (200..<300).contains(response.statusCode) else {
            throw CarelessWhisperError.requestFailed("Notion returned \(response.statusCode)")
        }
    }

    private func buildPayload(meeting: MeetingSummary, transcript: [TranscriptSegment]) -> [String: Any] {
        let titleProperty: [String: Any] = [
            "title": [
                ["text": ["content": meeting.title]]
            ]
        ]

        let summaryText = meeting.summary
        let minutesText = meeting.minutes.map { "• \($0)" }.joined(separator: "\n")
        let actionsText = meeting.actionItems.map { item in
            var line = "• \(item.task)"
            if let owner = item.owner, !owner.isEmpty {
                line += " (owner: \(owner))"
            }
            return line
        }.joined(separator: "\n")

        let transcriptText = transcript.map { segment in
            let speaker = segment.speakerName ?? segment.speakerId ?? "speaker"
            let t0 = String(format: "%.1f", Double(segment.startMs) / 1000)
            let t1 = String(format: "%.1f", Double(segment.endMs) / 1000)
            return "[\(t0)-\(t1)] \(speaker): \(segment.text)"
        }.joined(separator: "\n")

        func paragraph(_ text: String) -> [String: Any] {
            [
                "object": "block",
                "type": "paragraph",
                "paragraph": [
                    "rich_text": [
                        ["type": "text", "text": ["content": text]]
                    ]
                ]
            ]
        }

        return [
            "parent": ["database_id": config.parentDatabaseId],
            "properties": ["Name": titleProperty],
            "children": [
                paragraph("Summary: \(summaryText)"),
                paragraph("Minutes:\n\(minutesText.isEmpty ? "None" : minutesText)"),
                paragraph("Action Items:\n\(actionsText.isEmpty ? "None" : actionsText)"),
                paragraph("Transcript:\n\(transcriptText)")
            ]
        ]
    }
}
