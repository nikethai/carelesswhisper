import Foundation
import Core
import Providers

private struct SummaryResponseDTO: Codable {
    struct ActionItemDTO: Codable {
        let owner: String?
        let task: String
        let dueDateISO: String?

        enum CodingKeys: String, CodingKey {
            case owner
            case task
            case dueDateISO = "due_date_iso"
        }
    }

    let summary: String
    let minutes: [String]
    let actionItems: [ActionItemDTO]
    let decisions: [String]

    enum CodingKeys: String, CodingKey {
        case summary
        case minutes
        case actionItems = "action_items"
        case decisions
    }
}

public protocol MeetingIntelligenceGenerating: Sendable {
    func generate(
        meetingId: UUID,
        title: String,
        transcript: [TranscriptSegment]
    ) async throws -> MeetingSummary
}

public struct MeetingIntelligenceService: MeetingIntelligenceGenerating {
    public var provider: any LLMProvider
    public var model: String

    public init(provider: any LLMProvider, model: String) {
        self.provider = provider
        self.model = model
    }

    public func generate(
        meetingId: UUID,
        title: String,
        transcript: [TranscriptSegment]
    ) async throws -> MeetingSummary {
        let transcriptBody = buildTranscriptBody(transcript)

        let systemPrompt = """
        You are a meeting assistant. Return strict JSON only.
        JSON schema:
        {
          "summary": string,
          "minutes": string[],
          "action_items": [{"owner": string|null, "task": string, "due_date_iso": string|null}],
          "decisions": string[]
        }
        Keep it concise and factual.
        """

        let userPrompt = """
        Meeting title: \(title)

        Transcript:
        \(transcriptBody)
        """

        let raw = try await provider.complete(
            LLMCompletionRequest(system: systemPrompt, user: userPrompt, model: model)
        )

        let dto = try parseSummaryResponse(raw)

        return MeetingSummary(
            meetingId: meetingId,
            title: title,
            summary: dto.summary,
            minutes: dto.minutes,
            actionItems: dto.actionItems.map { .init(owner: $0.owner, task: $0.task, dueDateISO: $0.dueDateISO) },
            decisions: dto.decisions
        )
    }

    private func buildTranscriptBody(_ transcript: [TranscriptSegment]) -> String {
        transcript.map { segment in
            let speaker = segment.speakerName ?? segment.speakerId ?? "speaker"
            let start = String(format: "%.1f", Double(segment.startMs) / 1000)
            let end = String(format: "%.1f", Double(segment.endMs) / 1000)
            return "[\(start)-\(end)] \(speaker): \(segment.text)"
        }.joined(separator: "\n")
    }

    private func parseSummaryResponse(_ raw: String) throws -> SummaryResponseDTO {
        let decoder = JSONDecoder()

        if let directData = raw.data(using: .utf8),
           let decoded = try? decoder.decode(SummaryResponseDTO.self, from: directData) {
            return decoded
        }

        guard let candidateJSON = extractJSONObject(from: raw),
              let data = candidateJSON.data(using: .utf8),
              let decoded = try? decoder.decode(SummaryResponseDTO.self, from: data) else {
            throw CarelessWhisperError.parsingFailed("Model output did not contain valid summary JSON")
        }

        return decoded
    }

    private func extractJSONObject(from raw: String) -> String? {
        guard let startIndex = raw.firstIndex(of: "{"),
              let endIndex = raw.lastIndex(of: "}") else {
            return nil
        }

        return String(raw[startIndex...endIndex])
    }
}
