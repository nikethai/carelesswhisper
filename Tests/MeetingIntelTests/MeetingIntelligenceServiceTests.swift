import Foundation
import Testing
import Core
import Providers
import MeetingIntel

struct MockProvider: LLMProvider {
    let id: String = "mock"
    let output: String

    func complete(_ request: LLMCompletionRequest) async throws -> String {
        output
    }
}

@Test func parsesStructuredSummaryJson() async throws {
    let output = """
    {
      "summary": "Good meeting",
      "minutes": ["Reviewed roadmap"],
      "action_items": [{"owner": "Sam", "task": "Create ticket", "due_date_iso": "2026-03-01"}],
      "decisions": ["Proceed with launch"]
    }
    """

    let service = MeetingIntelligenceService(provider: MockProvider(output: output), model: "stub")
    let meetingId = UUID()
    let transcript = [
        TranscriptSegment(
            meetingId: meetingId,
            startMs: 0,
            endMs: 1_000,
            speakerId: "spk_1",
            language: "en",
            text: "Let us launch",
            source: .whisper,
            isSilence: false
        )
    ]

    let summary = try await service.generate(meetingId: meetingId, title: "Launch", transcript: transcript)
    #expect(summary.summary == "Good meeting")
    #expect(summary.minutes.count == 1)
    #expect(summary.actionItems.first?.owner == "Sam")
}

@Test func parsesJsonEmbeddedInMarkdownFence() async throws {
    let output = """
    Here is the summary:

    ```json
    {
      "summary": "Done",
      "minutes": ["A"],
      "action_items": [],
      "decisions": []
    }
    ```
    """

    let service = MeetingIntelligenceService(provider: MockProvider(output: output), model: "stub")
    let meetingId = UUID()

    let summary = try await service.generate(meetingId: meetingId, title: "Demo", transcript: [])
    #expect(summary.summary == "Done")
}
