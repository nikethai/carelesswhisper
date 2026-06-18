import Foundation
import Core
import ASRClient
import Pipeline
import MeetingIntel
import Connectors

public struct MeetingWorkflowResult: Sendable {
    public var routing: RoutingDecision
    public var processedTranscript: [TranscriptSegment]
    public var summary: MeetingSummary
    public var connectorFanout: ConnectorFanoutResult

    public init(
        routing: RoutingDecision,
        processedTranscript: [TranscriptSegment],
        summary: MeetingSummary,
        connectorFanout: ConnectorFanoutResult
    ) {
        self.routing = routing
        self.processedTranscript = processedTranscript
        self.summary = summary
        self.connectorFanout = connectorFanout
    }
}

public struct MeetingWorkflowService {
    public var router: any LanguageRouting
    public var asrClient: any ASRClient
    public var pipeline: any TranscriptPipelineing
    public var meetingIntel: any MeetingIntelligenceGenerating
    public var fanout: ConnectorFanout

    public init(
        router: any LanguageRouting,
        asrClient: any ASRClient,
        pipeline: any TranscriptPipelineing,
        meetingIntel: any MeetingIntelligenceGenerating,
        fanout: ConnectorFanout
    ) {
        self.router = router
        self.asrClient = asrClient
        self.pipeline = pipeline
        self.meetingIntel = meetingIntel
        self.fanout = fanout
    }

    public func processAudio(
        meetingId: UUID,
        title: String,
        audioURL: URL,
        languageHint: String?,
        languageConfidence: Double?
    ) async throws -> MeetingWorkflowResult {
        let routing = router.decision(
            for: .init(
                languageCode: languageHint,
                confidence: languageConfidence,
                prefersRealtime: true
            )
        )

        let transcribeOptions = TranscriptionRequestOptions(
            model: routing.model,
            language: languageHint,
            diarize: true,
            responseFormat: "verbose_json"
        )

        let rawSegments = try await asrClient.transcribeFile(
            meetingId: meetingId,
            fileURL: audioURL,
            options: transcribeOptions
        )

        let processedTranscript = pipeline.process(rawSegments)
        let summary = try await meetingIntel.generate(
            meetingId: meetingId,
            title: title,
            transcript: processedTranscript
        )

        let fanoutResult = await fanout.sendAll(meeting: summary, transcript: processedTranscript)

        return MeetingWorkflowResult(
            routing: routing,
            processedTranscript: processedTranscript,
            summary: summary,
            connectorFanout: fanoutResult
        )
    }
}
