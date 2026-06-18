import Foundation

public enum TranscriptSource: String, Codable, Sendable {
    case whisper
    case parakeetV2
    case qwen3
    case remoteWebSocket
    case unknown
}

public struct TranscriptSegment: Codable, Equatable, Hashable, Sendable {
    public let id: UUID
    public let meetingId: UUID
    public var startMs: Int
    public var endMs: Int
    public var speakerId: String?
    public var speakerName: String?
    public var language: String
    public var text: String
    public var confidence: Double?
    public var source: TranscriptSource
    public var isSilence: Bool

    public init(
        id: UUID = UUID(),
        meetingId: UUID,
        startMs: Int,
        endMs: Int,
        speakerId: String? = nil,
        speakerName: String? = nil,
        language: String,
        text: String,
        confidence: Double? = nil,
        source: TranscriptSource,
        isSilence: Bool = false
    ) {
        self.id = id
        self.meetingId = meetingId
        self.startMs = startMs
        self.endMs = endMs
        self.speakerId = speakerId
        self.speakerName = speakerName
        self.language = language
        self.text = text
        self.confidence = confidence
        self.source = source
        self.isSilence = isSilence
    }
}

public struct ActionItem: Codable, Equatable, Hashable, Sendable {
    public var owner: String?
    public var task: String
    public var dueDateISO: String?

    public init(owner: String? = nil, task: String, dueDateISO: String? = nil) {
        self.owner = owner
        self.task = task
        self.dueDateISO = dueDateISO
    }
}

public struct MeetingSummary: Codable, Equatable, Hashable, Sendable {
    public var meetingId: UUID
    public var title: String
    public var summary: String
    public var minutes: [String]
    public var actionItems: [ActionItem]
    public var decisions: [String]

    public init(
        meetingId: UUID,
        title: String,
        summary: String,
        minutes: [String],
        actionItems: [ActionItem],
        decisions: [String]
    ) {
        self.meetingId = meetingId
        self.title = title
        self.summary = summary
        self.minutes = minutes
        self.actionItems = actionItems
        self.decisions = decisions
    }
}

public struct MeetingArtifacts: Codable, Equatable, Hashable, Sendable {
    public var summary: MeetingSummary
    public var transcript: [TranscriptSegment]

    public init(summary: MeetingSummary, transcript: [TranscriptSegment]) {
        self.summary = summary
        self.transcript = transcript
    }
}
