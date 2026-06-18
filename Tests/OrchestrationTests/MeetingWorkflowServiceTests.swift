import Foundation
import Testing
import Core
import ASRClient
import Pipeline
import MeetingIntel
import Connectors
import Orchestration

struct StubRouter: LanguageRouting {
    let decisionValue: RoutingDecision

    func decision(for input: LanguageRoutingInput) -> RoutingDecision {
        decisionValue
    }
}

struct StubASRClient: ASRClient {
    let segments: [TranscriptSegment]
    let error: Error?

    func transcribeFile(meetingId: UUID, fileURL: URL, options: TranscriptionRequestOptions) async throws -> [TranscriptSegment] {
        if let error {
            throw error
        }
        return segments
    }
}

struct StubPipeline: TranscriptPipelineing {
    func process(_ segments: [TranscriptSegment]) -> [TranscriptSegment] {
        segments
    }
}

struct StubMeetingIntel: MeetingIntelligenceGenerating {
    let summary: MeetingSummary
    let error: Error?

    func generate(meetingId: UUID, title: String, transcript: [TranscriptSegment]) async throws -> MeetingSummary {
        if let error {
            throw error
        }
        return summary
    }
}

actor StubConnector: TranscriptConnector {
    let id: String
    let shouldFail: Bool

    init(id: String, shouldFail: Bool = false) {
        self.id = id
        self.shouldFail = shouldFail
    }

    func send(meeting: MeetingSummary, transcript: [TranscriptSegment]) async throws {
        if shouldFail {
            throw CarelessWhisperError.requestFailed("forced failure")
        }
    }
}

@Test func processAudioHappyPathReturnsSummaryAndFanout() async throws {
    let meetingId = UUID()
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

    let summary = MeetingSummary(
        meetingId: meetingId,
        title: "Sync",
        summary: "ok",
        minutes: ["m1"],
        actionItems: [],
        decisions: []
    )

    let service = MeetingWorkflowService(
        router: StubRouter(decisionValue: .init(engine: .whisper, model: "large-v3", reason: "test")),
        asrClient: StubASRClient(segments: transcript, error: nil),
        pipeline: StubPipeline(),
        meetingIntel: StubMeetingIntel(summary: summary, error: nil),
        fanout: ConnectorFanout(connectors: [StubConnector(id: "obsidian")])
    )

    let audioURL = FileManager.default.temporaryDirectory.appending(path: "dummy.wav")
    try Data().write(to: audioURL)

    let result = try await service.processAudio(
        meetingId: meetingId,
        title: "Sync",
        audioURL: audioURL,
        languageHint: "en",
        languageConfidence: 0.95
    )

    #expect(result.routing.engine == .whisper)
    #expect(result.processedTranscript.count == 1)
    #expect(result.summary.summary == "ok")
    #expect(result.connectorFanout.succeeded == ["obsidian"])
}

@Test func processAudioPropagatesMeetingIntelFailure() async throws {
    let meetingId = UUID()
    let transcript = [
        TranscriptSegment(
            meetingId: meetingId,
            startMs: 0,
            endMs: 500,
            language: "en",
            text: "hello",
            source: .whisper,
            isSilence: false
        )
    ]

    let placeholderSummary = MeetingSummary(
        meetingId: meetingId,
        title: "Sync",
        summary: "placeholder",
        minutes: [],
        actionItems: [],
        decisions: []
    )

    let service = MeetingWorkflowService(
        router: StubRouter(decisionValue: .init(engine: .whisper, model: "large-v3", reason: "test")),
        asrClient: StubASRClient(segments: transcript, error: nil),
        pipeline: StubPipeline(),
        meetingIntel: StubMeetingIntel(summary: placeholderSummary, error: CarelessWhisperError.parsingFailed("bad output")),
        fanout: ConnectorFanout(connectors: [])
    )

    let audioURL = FileManager.default.temporaryDirectory.appending(path: "dummy-2.wav")
    try Data().write(to: audioURL)

    await #expect(throws: CarelessWhisperError.self) {
        try await service.processAudio(
            meetingId: meetingId,
            title: "Sync",
            audioURL: audioURL,
            languageHint: "en",
            languageConfidence: 0.95
        )
    }
}

@Test func processAudioCapturesPartialConnectorFailures() async throws {
    let meetingId = UUID()
    let transcript = [
        TranscriptSegment(
            meetingId: meetingId,
            startMs: 0,
            endMs: 1_000,
            language: "en",
            text: "hello",
            source: .whisper,
            isSilence: false
        )
    ]

    let summary = MeetingSummary(
        meetingId: meetingId,
        title: "Sync",
        summary: "ok",
        minutes: [],
        actionItems: [],
        decisions: []
    )

    let service = MeetingWorkflowService(
        router: StubRouter(decisionValue: .init(engine: .whisper, model: "large-v3", reason: "test")),
        asrClient: StubASRClient(segments: transcript, error: nil),
        pipeline: StubPipeline(),
        meetingIntel: StubMeetingIntel(summary: summary, error: nil),
        fanout: ConnectorFanout(connectors: [
            StubConnector(id: "obsidian"),
            StubConnector(id: "notion", shouldFail: true)
        ])
    )

    let audioURL = FileManager.default.temporaryDirectory.appending(path: "dummy-3.wav")
    try Data().write(to: audioURL)

    let result = try await service.processAudio(
        meetingId: meetingId,
        title: "Sync",
        audioURL: audioURL,
        languageHint: "en",
        languageConfidence: 0.95
    )

    #expect(result.connectorFanout.succeeded == ["obsidian"])
    #expect(result.connectorFanout.failed["notion"] != nil)
}
