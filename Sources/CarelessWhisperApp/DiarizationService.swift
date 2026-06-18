import Foundation
import Core

protocol DiarizationService: Sendable {
    func diarize(transcript: [TranscriptSegment], captureMode: CaptureMode) async -> [TranscriptSegment]
}

struct HeuristicSystemAudioDiarizationService: DiarizationService {
    private let pauseMsForSwitch: Int
    private let speakerPoolSize: Int

    init(pauseMsForSwitch: Int = 1_200, speakerPoolSize: Int = 3) {
        self.pauseMsForSwitch = pauseMsForSwitch
        self.speakerPoolSize = max(2, speakerPoolSize)
    }

    func diarize(transcript: [TranscriptSegment], captureMode: CaptureMode) async -> [TranscriptSegment] {
        guard captureMode == .systemAudio || captureMode == .microphoneAndSystem else {
            return transcript
        }

        var output: [TranscriptSegment] = []
        output.reserveCapacity(transcript.count)

        var activeSpeaker = 1
        var previousEnd: Int?

        for var segment in transcript {
            let cleanedText = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if cleanedText.isEmpty || segment.isSilence {
                output.append(segment)
                continue
            }

            // Skip segments already attributed (e.g. "you" from mic source tracking).
            // These do not participate in the pause-based speaker counter.
            let alreadyAttributed = segment.speakerId != nil && !(segment.speakerId?.isEmpty ?? true)
            if alreadyAttributed {
                output.append(segment)
                continue
            }

            if let previousEnd {
                let pause = segment.startMs - previousEnd
                if pause >= pauseMsForSwitch {
                    activeSpeaker += 1
                    if activeSpeaker > speakerPoolSize {
                        activeSpeaker = 1
                    }
                }
            }

            segment.speakerId = "spk_\(activeSpeaker)"

            output.append(segment)
            previousEnd = max(segment.endMs, segment.startMs)
        }

        return output
    }
}
