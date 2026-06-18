import Foundation
import Testing
import Core
import Pipeline

@Test func suppressesSilenceAndAppliesOffset() {
    let meetingId = UUID()
    let pipeline = TranscriptPipeline(
        config: .init(timestampOffsetMs: 1_000, suppressSilence: true)
    )

    let input = [
        TranscriptSegment(
            meetingId: meetingId,
            startMs: 0,
            endMs: 1_000,
            speakerId: "spk_1",
            language: "en",
            text: "[SILENCE]",
            source: .whisper,
            isSilence: false
        ),
        TranscriptSegment(
            meetingId: meetingId,
            startMs: 1_100,
            endMs: 2_000,
            speakerId: "spk_1",
            language: "en",
            text: "hello team",
            source: .whisper,
            isSilence: false
        )
    ]

    let output = pipeline.process(input)
    #expect(output.count == 1)
    #expect(output[0].startMs == 2_100)
    #expect(output[0].endMs == 3_000)
    #expect(output[0].text == "hello team")
}

@Test func mergesAdjacentSegmentsFromSameSpeaker() {
    let meetingId = UUID()
    let pipeline = TranscriptPipeline(
        config: .init(timestampOffsetMs: 0, suppressSilence: false, mergeWindowMs: 500)
    )

    let input = [
        TranscriptSegment(
            meetingId: meetingId,
            startMs: 0,
            endMs: 500,
            speakerId: "spk_1",
            language: "en",
            text: "hello",
            source: .whisper,
            isSilence: false
        ),
        TranscriptSegment(
            meetingId: meetingId,
            startMs: 700,
            endMs: 1_000,
            speakerId: "spk_1",
            language: "en",
            text: "world",
            source: .whisper,
            isSilence: false
        )
    ]

    let output = pipeline.process(input)
    #expect(output.count == 1)
    #expect(output[0].text == "hello world")
    #expect(output[0].endMs == 1_000)
}
