---
title: WebSocket ASR and Meeting Participant AX Scraping
status: completed
created: 2026-05-31
updated: 2026-05-31
blockedBy: []
blocks: []
scope:
  - Sources/ASRClient
  - Sources/CarelessWhisperApp/Audio
  - Sources/CarelessWhisperApp/Views
  - Sources/CarelessWhisperApp/SettingsStore.swift
  - Sources/CarelessWhisperApp/AppViewModel.swift
  - Sources/CarelessWhisperApp/MeetingDetection
  - Tests/ASRClientTests
---

# WebSocket ASR and Meeting Participant AX Scraping Plan

## Executive Summary

Add real-time captions backed by a remote CrispASR server and participant-name scraping for Google Meet / Microsoft Teams. Keep local ASR intact. Remote streaming is optional and default-off.

Core design:

1. Current macOS audio capture emits Float PCM.
2. New WebSocket ASR client normalizes to 16 kHz mono PCM and streams to CrispASR.
3. Client consumes `partial`, `final`, and `silence` streaming events.
4. Live caption state renders provisional partials and committed finals.
5. AX participant readers extract meeting roster names from Teams / Google Meet UI.
6. Live speaker names remain conservative; accurate attribution happens post-meeting unless mapping is explicit.

## Existing Context

- `ASRClient.swift` supports file transcription only.
- `StreamingASRClient.swift` exists but is chunk-return oriented; WebSocket captions need event semantics.
- `WhisperServerClient.swift` already handles OpenAI-compatible file ASR and has a `speaker` DTO field.
- `SystemAudioCaptureService` and `MicrophoneCaptureService` already emit `[Float], sampleRate` callbacks.
- `TranscriptSegment` already has `speakerId` and `speakerName`.
- `SettingsStore` has `serverURL`, but no explicit remote streaming settings.

## Non-Goals

- No bundled CrispASR binary.
- No removal of local ASR.
- No browser extension for Google Meet in v1.
- No claim of perfect live diarization.
- No automatic roster-name-to-speaker assignment by list order.

## Target Architecture

```mermaid
flowchart TD
  A[System/Mic Capture] --> B[AudioStreamNormalizer]
  B --> C[CrispASRStreamingClient]
  C --> D[WebSocket Transport]
  D --> E[ASRStreamingEvent]
  E --> F[LiveCaptionState]
  F --> G[Caption Overlay]

  H[Running Meeting App] --> I[AXParticipantReader]
  I --> J[ParticipantSnapshot]
  J --> F

  A --> K[Saved Recording]
  K --> L[Post-meeting file ASR + diarization]
  L --> M[Final transcript]
```

## Key Design Decisions

### Event-native streaming API

Do not force WebSocket events into the existing `StreamingASRClient` shape. Add a small event-native protocol:

```swift
public enum ASRStreamingEvent: Equatable, Sendable {
    case partial(StreamingUtterance)
    case final(StreamingUtterance)
    case silence(timestampMs: Int)
    case connectionState(ASRStreamingConnectionState)
}

public struct StreamingUtterance: Equatable, Sendable {
    public var utteranceId: String
    public var text: String
    public var startMs: Int
    public var endMs: Int
    public var speakerId: String?
    public var speakerName: String?
    public var language: String?
    public var confidence: Double?
}

public protocol ASRStreamingEventClient: Sendable {
    func connect(meetingId: UUID, options: TranscriptionRequestOptions) async throws -> AsyncThrowingStream<ASRStreamingEvent, Error>
    func send(samples: [Float], sampleRate: Double) async throws
    func finish() async throws
    func cancel() async
}
```

### Transport isolation

Use `URLSessionWebSocketTask` behind a protocol so tests can use a fake transport and CrispASR protocol drift is contained:

```swift
protocol ASRStreamingTransport: Sendable {
    func connect(url: URL, headers: [String: String]) async throws
    func send(_ data: Data) async throws
    func receive() -> AsyncThrowingStream<Data, Error>
    func close() async
}
```

### AX scraping is roster discovery, not active-speaker truth

AX readers return names and context. They do not decide who spoke.

```swift
struct ParticipantSnapshot: Equatable, Sendable {
    var app: MeetingApp
    var meetingTitle: String?
    var participants: [MeetingParticipant]
    var capturedAt: Date
    var source: ParticipantSource
}
```

## Phase 1 — Streaming ASR Foundation

### Files

- Add `Sources/ASRClient/ASRStreamingEventClient.swift`
- Add `Sources/ASRClient/CrispASRStreamingClient.swift`
- Add `Sources/ASRClient/CrispASRStreamingModels.swift`
- Add `Sources/ASRClient/WebSocketTransport.swift`
- Add `Sources/CarelessWhisperApp/Audio/AudioStreamNormalizer.swift`
- Add `Tests/ASRClientTests/CrispASRStreamingClientTests.swift`

### Work

1. Define streaming event models.
2. Parse CrispASR streaming JSON events:
   ```json
   {"type":"partial","utterance_id":1,"text":"we need to fix","t0":10.2,"t1":12.5}
   {"type":"final","utterance_id":1,"text":"We need to fix auth.","t0":10.2,"t1":17.8}
   {"type":"silence","t":18.6}
   ```
3. Handle split JSON lines and multiple JSON lines per WebSocket message.
4. Implement WebSocket transport.
5. Implement Float PCM → 16 kHz mono Int16 LE normalizer.
6. Add fake transport tests.

### Acceptance Criteria

- Parser handles partial/final/silence.
- Parser handles fragmented and batched frames.
- Bad JSON creates scoped parse error, not undefined state.
- Normalizer duration is within one frame of expected 48 kHz → 16 kHz conversion.
- Client is testable without a real CrispASR server.

## Phase 2 — App Integration and Settings

### Files

- Modify `Sources/CarelessWhisperApp/SettingsStore.swift`
- Modify `Sources/CarelessWhisperApp/AppViewModel.swift`
- Modify `Sources/CarelessWhisperApp/Views/Settings/*`
- Add `Sources/CarelessWhisperApp/LiveCaptionState.swift`

### Work

1. Add settings:
   - `enableRemoteStreamingASR`
   - `remoteASRWebSocketURL`
   - `remoteASRModel`
   - `remoteASRLanguage`
   - `remoteASRAuthToken` in Keychain
   - `streamStepMs` default 500
   - `streamFinalSilenceMs` default 800
2. On recording start, connect streaming client if enabled.
3. Forward audio samples to streaming client without blocking capture.
4. Consume event stream in a task.
5. Commit `final` events to transcript; keep `partial` only in caption state.
6. If WebSocket fails, recording continues and file-mode retry remains possible.

### Acceptance Criteria

- Remote streaming off preserves existing behavior.
- WebSocket failure does not stop recording.
- Final events are appended exactly once.
- Partial events do not pollute saved transcript.
- Auth token never goes to UserDefaults.

## Phase 3 — Live Caption Overlay

### Files

- Add `Sources/CarelessWhisperApp/Views/LiveCaptions/LiveCaptionOverlayView.swift`
- Add `Sources/CarelessWhisperApp/Views/LiveCaptions/LiveCaptionWindowController.swift`
- Modify record/main views to toggle overlay.

### Work

1. Add floating non-activating caption panel.
2. Render final utterances and current partial.
3. Style partial text as provisional.
4. Show connection status and latest error.
5. Follow existing native macOS visual system: system colors, subtle borders, no Material/web styling.

### Acceptance Criteria

- Overlay updates while recording.
- Partial and final text are visually distinct.
- Overlay uses native macOS styling consistent with current UI.
- No ASR/business logic in SwiftUI views.

## Phase 4 — AX Participant Scraping

### Files

- Add `Sources/CarelessWhisperApp/MeetingDetection/AXHelper.swift`
- Add `Sources/CarelessWhisperApp/MeetingDetection/MeetingAppDetector.swift`
- Add `Sources/CarelessWhisperApp/MeetingDetection/AXParticipantReader.swift`
- Add `Sources/CarelessWhisperApp/MeetingDetection/TeamsParticipantReader.swift`
- Add `Sources/CarelessWhisperApp/MeetingDetection/GoogleMeetParticipantReader.swift`

### Work

1. Detect Teams / Google Meet in Chrome / Google Meet in Safari.
2. Check Accessibility permission and expose clear remediation text.
3. Teams strategies:
   - known AX identifiers: `roster-list`, `people-pane`, `participant-list`, `roster-container`
   - AXList / AXTable traversal
   - window title fallback: `Name1, Name2 | Microsoft Teams`
4. Google Meet strategies:
   - Chrome/Safari window title detection
   - AXList / AXTable extraction when participant panel is visible
   - conservative text filtering
5. Normalize names: trim, remove `(you)`, dedupe, filter UI labels / URLs / timestamps.

### Acceptance Criteria

- Missing AX permission produces clear UI, not silent failure.
- Readers return empty snapshot for unknown UI structure.
- Filtering removes labels like mute/chat/share/people.
- Teams title fallback works from fixture strings.
- Google Meet v1 does not require a browser extension.

## Phase 5 — Speaker Naming and Post-Meeting Reconciliation

### Files

- Add `Sources/CarelessWhisperApp/SpeakerMappingService.swift`
- Modify `Sources/CarelessWhisperApp/DiarizationService.swift` only if needed.
- Reuse `TranscriptSegment.speakerName`; avoid `Core` model churn unless necessary.

### Work

1. Live labels:
   - mic track → `You`
   - remote track unknown → `Remote`
   - heuristic remote diarization → `Speaker 1`, `Speaker 2`
2. Participant roster displayed as roster, not automatically assigned to speakers.
3. Post-meeting pass can map stable speaker IDs to roster names by user confirmation.
4. Preserve saved audio for post-meeting diarization.

### Acceptance Criteria

- App never falsely claims `Alice:` live by participant order.
- Existing heuristic diarization remains available.
- Final transcript supports mapped `speakerName`.

## Phase 6 — Documentation and Verification

### Files

- Update `README.md`
- Add `docs/REMOTE_STREAMING_ASR.md`
- Add `docs/MEETING_PARTICIPANT_AX.md`

### Work

1. Document CrispASR setup:
   ```bash
   crispasr --stream --stream-json \
     -m parakeet-tdt-0.6b-v3.gguf \
     --vad \
     --stream-step 500 \
     --stream-final-on-silence-ms 800
   ```
2. Document privacy boundary: audio goes to configured ASR server.
3. Document AX permissions.
4. Document provisional vs final speaker labels.
5. Run targeted tests:
   - `swift test --filter ASRClientTests`
   - additional app tests if available.

## Risks and Mitigations

| Risk | Severity | Mitigation |
|---|---:|---|
| CrispASR WebSocket protocol differs | High | Keep transport/parser isolated; fake transport tests; support bridge later |
| AX scraping breaks on UI updates | High | Multiple strategies, empty snapshots, fixture-based filtering tests |
| Wrong live speaker labels | High | Do not assign roster names without explicit mapping |
| Network backpressure hurts recording | High | Decouple recording from streaming queue |
| Token leakage | Medium | Keychain only; no token in URL query |
| Audio format mismatch | Medium | Single `AudioStreamNormalizer` |

## Verification Checklist

- [ ] Parser unit tests cover partial/final/silence.
- [ ] Normalizer unit tests cover 48 kHz input.
- [ ] Fake WebSocket integration updates caption state.
- [ ] WebSocket disconnect leaves recording active.
- [ ] AX filtering tests cover Teams title strings and common UI labels.
- [ ] Settings token stored in Keychain.
- [ ] README updated to mention optional ASR sidecar.

## Open Questions

1. Confirm actual CrispASR WebSocket message framing on target version. If incompatible, only `CrispASRStreamingClient` changes.
2. Should v1 stream system audio only, or mic + system as two streams? Recommendation: system audio first; mic label can be added without blocking remote captions.
3. Should Google Meet reader auto-open participant panel? Recommendation: no; instruct user if panel is hidden.

## Cook Command

```bash
/ck:cook /Users/nikethai/Documents/Project/Personal/carelesswhisper/plans/260531-1430-websocket-asr-ax-scraping/plan.md
```
