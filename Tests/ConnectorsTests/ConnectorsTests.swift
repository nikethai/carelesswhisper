import Foundation
import Testing
import Core
import Connectors

actor MockHTTPClient: HTTPClient {
    private(set) var requests: [HTTPRequest] = []
    var response: HTTPResponse

    init(response: HTTPResponse) {
        self.response = response
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        requests.append(request)
        return response
    }

    func firstRequest() -> HTTPRequest? {
        requests.first
    }
}

@Test func webhookConnectorSendsSchemaVersionPayload() async throws {
    let mockClient = MockHTTPClient(response: HTTPResponse(statusCode: 200, headers: [:], body: Data()))
    let connector = WebhookConnector(
        endpoint: URL(string: "https://example.com/hook")!,
        httpClient: mockClient
    )

    let summary = MeetingSummary(
        meetingId: UUID(),
        title: "Weekly Sync",
        summary: "Done",
        minutes: [],
        actionItems: [],
        decisions: []
    )

    try await connector.send(meeting: summary, transcript: [])

    let request = await mockClient.firstRequest()
    #expect(request != nil)
    #expect(request?.method == "POST")
    #expect(request?.headers["Content-Type"] == "application/json")

    let body = try #require(request?.body)
    let payload = try JSONDecoder().decode(WebhookPayload.self, from: body)
    #expect(payload.schemaVersion == "1.0")
    #expect(payload.meeting.title == "Weekly Sync")
}

@Test func obsidianConnectorWritesMarkdownFile() async throws {
    let tempDir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

    let connector = ObsidianConnector(config: .init(vaultPath: tempDir.path, folder: "Meetings"))
    let meetingId = UUID()
    let summary = MeetingSummary(
        meetingId: meetingId,
        title: "Product Review",
        summary: "Summary",
        minutes: ["Minute 1"],
        actionItems: [ActionItem(owner: "Alex", task: "Send doc", dueDateISO: nil)],
        decisions: ["Ship beta"]
    )

    let transcript = [
        TranscriptSegment(
            meetingId: meetingId,
            startMs: 0,
            endMs: 1_000,
            speakerId: "spk_1",
            language: "en",
            text: "hello",
            source: .whisper,
            isSilence: false
        )
    ]

    try await connector.send(meeting: summary, transcript: transcript)

    let meetingsFolder = tempDir.appending(path: "Meetings", directoryHint: .isDirectory)
    let files = try FileManager.default.contentsOfDirectory(at: meetingsFolder, includingPropertiesForKeys: nil)

    #expect(files.count == 1)
    let content = try String(contentsOf: files[0], encoding: .utf8)
    #expect(content.contains("# Product Review"))
    #expect(content.contains("## Transcript"))
}

actor FlakyConnector: TranscriptConnector {
    let id: String
    let failuresBeforeSuccess: Int
    private var callCount = 0

    init(id: String, failuresBeforeSuccess: Int) {
        self.id = id
        self.failuresBeforeSuccess = failuresBeforeSuccess
    }

    func send(meeting: MeetingSummary, transcript: [TranscriptSegment]) async throws {
        callCount += 1
        if callCount <= failuresBeforeSuccess {
            throw CarelessWhisperError.requestFailed("temporary failure")
        }
    }
}

@Test func deliveryQueueWritesDeadLetterAfterFinalFailure() async throws {
    let connector = FlakyConnector(id: "flaky", failuresBeforeSuccess: 99)
    let deadLetterDir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    let queue = ConnectorDeliveryQueue(
        connectors: [connector],
        config: .init(maxAttempts: 2, initialBackoffMs: 10, deadLetterDirectory: deadLetterDir)
    )

    let summary = MeetingSummary(
        meetingId: UUID(),
        title: "Retry Test",
        summary: "S",
        minutes: [],
        actionItems: [],
        decisions: []
    )

    let result = await queue.deliver(meeting: summary, transcript: [])
    #expect(result.succeeded.isEmpty)
    #expect(result.failed["flaky"] != nil)

    let files = try FileManager.default.contentsOfDirectory(at: deadLetterDir, includingPropertiesForKeys: nil)
    #expect(files.count == 1)
}

@Test func folderConnectorWritesFrontMatterMarkdownFile() async throws {
    let tempDir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

    let connector = FolderConnector(
        config: .init(directoryPath: tempDir.path, folder: "UpNote", frontMatterTags: ["meetings", "upnote"])
    )

    let meetingId = UUID()
    let summary = MeetingSummary(
        meetingId: meetingId,
        title: "Design Review",
        summary: "Agreed on the next iteration.",
        minutes: ["Reviewed the draft UI"],
        actionItems: [],
        decisions: ["Ship the compact variant"]
    )

    try await connector.send(meeting: summary, transcript: [])

    let outputFolder = tempDir.appending(path: "UpNote", directoryHint: .isDirectory)
    let files = try FileManager.default.contentsOfDirectory(at: outputFolder, includingPropertiesForKeys: nil)

    #expect(files.count == 1)
    let content = try String(contentsOf: files[0], encoding: .utf8)
    #expect(content.contains("---"))
    #expect(content.contains("tags:"))
    #expect(content.contains("  - meetings"))
    #expect(content.contains("  - upnote"))
    #expect(content.contains("## Transcript"))
    #expect(content.contains("# Design Review"))
}
