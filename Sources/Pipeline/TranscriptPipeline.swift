import Foundation
import Core

public struct TranscriptPipelineConfig: Equatable, Sendable {
    public var timestampOffsetMs: Int
    public var suppressSilence: Bool
    public var silenceMarkers: Set<String>
    public var mergeWindowMs: Int

    public init(
        timestampOffsetMs: Int = 0,
        suppressSilence: Bool = true,
        silenceMarkers: Set<String> = ["[silence]", "[blank_audio]", "[music]"],
        mergeWindowMs: Int = 350
    ) {
        self.timestampOffsetMs = timestampOffsetMs
        self.suppressSilence = suppressSilence
        self.silenceMarkers = silenceMarkers
        self.mergeWindowMs = mergeWindowMs
    }
}

public protocol TranscriptPipelineing: Sendable {
    func process(_ segments: [TranscriptSegment]) -> [TranscriptSegment]
}

public struct TranscriptPipeline: TranscriptPipelineing {
    public var config: TranscriptPipelineConfig

    public init(config: TranscriptPipelineConfig = .init()) {
        self.config = config
    }

    public func process(_ segments: [TranscriptSegment]) -> [TranscriptSegment] {
        let normalized = segments
            .map(normalize)
            .filter { shouldKeep($0) }
            .sorted { lhs, rhs in
                if lhs.startMs == rhs.startMs {
                    return lhs.endMs < rhs.endMs
                }
                return lhs.startMs < rhs.startMs
            }

        return mergeAdjacentSegments(normalized)
    }

    private func normalize(_ segment: TranscriptSegment) -> TranscriptSegment {
        var value = segment
        value.text = value.text.trimmingCharacters(in: .whitespacesAndNewlines)

        let adjustedStart = max(0, value.startMs + config.timestampOffsetMs)
        let adjustedEnd = max(adjustedStart, value.endMs + config.timestampOffsetMs)
        value.startMs = adjustedStart
        value.endMs = adjustedEnd

        let normalizedText = value.text.lowercased()
        if config.silenceMarkers.contains(normalizedText) {
            value.isSilence = true
        }

        return value
    }

    private func shouldKeep(_ segment: TranscriptSegment) -> Bool {
        if config.suppressSilence, segment.isSilence {
            return false
        }

        return !segment.text.isEmpty
    }

    private func mergeAdjacentSegments(_ segments: [TranscriptSegment]) -> [TranscriptSegment] {
        guard !segments.isEmpty else {
            return []
        }

        var result: [TranscriptSegment] = [segments[0]]

        for segment in segments.dropFirst() {
            guard var previous = result.last else {
                result.append(segment)
                continue
            }

            let gap = segment.startMs - previous.endMs
            let sameSpeaker = previous.speakerId == segment.speakerId
            let sameLanguage = previous.language == segment.language
            let sameSource = previous.source == segment.source

            if gap >= 0,
               gap <= config.mergeWindowMs,
               sameSpeaker,
               sameLanguage,
               sameSource {
                previous.endMs = max(previous.endMs, segment.endMs)
                previous.text = "\(previous.text) \(segment.text)".trimmingCharacters(in: .whitespaces)
                previous.confidence = mergeConfidence(previous.confidence, segment.confidence)
                result[result.count - 1] = previous
            } else {
                result.append(segment)
            }
        }

        return result
    }

    private func mergeConfidence(_ lhs: Double?, _ rhs: Double?) -> Double? {
        switch (lhs, rhs) {
        case (.none, .none):
            return nil
        case let (.some(value), .none), let (.none, .some(value)):
            return value
        case let (.some(left), .some(right)):
            return (left + right) / 2
        }
    }
}
