---
title: Fix WebSocket ASR Review Findings
status: completed
created: 2026-05-31
updated: 2026-05-31
blockedBy: []
blocks: [260531-1430-websocket-asr-ax-scraping]
scope:
  - Sources/ASRClient/ASRStreamingEvent.swift
  - Sources/ASRClient/CrispASRStreamingClient.swift
  - Sources/ASRClient/WebSocketTransport.swift
  - Sources/CarelessWhisperApp/AppViewModel.swift
  - Sources/CarelessWhisperApp/Views/MainContentView.swift
  - Sources/CarelessWhisperApp/Views/LiveCaptions/HudWindowController.swift
  - Sources/CarelessWhisperApp/Views/LiveCaptions/HudOverlayView.swift
  - Sources/CarelessWhisperApp/SettingsStore.swift
  - Tests/ASRClientTests/CrispASRStreamingClientTests.swift
  - Tests/CoreTests
---

# Fix WebSocket ASR Review Findings

## Executive Summary

The previous WebSocket ASR implementation compiled and tests passed, but review found it is not production-correct. This plan fixes the concrete blockers before any further feature work:

1. Match CrispASR's real streaming JSON schema (`utterance_id`, `t0`, `t1`, `t`) instead of invented `offsets` / `duration_ms`.
2. Remove or wire dead settings (`remoteASRAuthToken`, `remoteASRModel`, `remoteASRLanguage`). Recommendation: wire auth; remove model/language from runtime claims unless a supported handshake exists.
3. Prevent audio corruption in `microphoneAndSystem` remote streaming by disabling remote streaming for mixed capture until a real mixer or dual-stream protocol exists.
4. Make the HUD truly floating by using `HudWindowController`, or downgrade claims/docs to "in-app captions". Recommendation: use the existing controller.

## Relationship to Existing Plan

This plan **blocks** `260531-1430-websocket-asr-ax-scraping` because that plan produced an implementation that review rejected. The original plan is marked `blocked-review-failed` and must not be considered complete until this fix plan is implemented and reviewed.

## Review Findings Being Addressed

### F1 — CrispASR wire protocol mismatch

Current code decodes:

```json
{"type":"partial","text":"hello","offsets":{"from":0,"to":500}}
{"type":"silence","duration_ms":800}
```

CrispASR docs define:

```json
{"type":"partial","utterance_id":1,"text":"hello","t0":10.20,"t1":13.20}
{"type":"final","utterance_id":1,"text":"hello world","t0":10.20,"t1":17.80}
{"type":"silence","t":18.60}
```

### F2 — Dead remote settings

The UI exposes auth/model/language, but runtime only reads URL. Auth token is never sent; model/language are never sent or encoded in a supported server handshake.

### F3 — Mixed mic+system stream corruption

Current remote path forwards mic callbacks and system callbacks into the same socket as separate mono frames. That is not a single coherent audio timeline.

### F4 — HUD not truly floating

`HudWindowController` exists but is unused. `MainContentView` renders `HudOverlayView` inline inside the app window, so captions do not float above Meet/Teams.

## Design Decisions

### 1. Canonical event model mirrors CrispASR docs

Replace `UtteranceOffsets` with second-based wire DTO fields and millisecond computed fields.

Target public model:

```swift
public struct StreamingUtterance: Codable, Equatable, Sendable {
    public var utteranceId: String
    public var text: String
    public var startMs: Int
    public var endMs: Int
    public var speakerId: String?
    public var speakerName: String?
    public var language: String?
    public var confidence: Double?
}
```

Wire DTO should be separate and private/internal:

```swift
struct CrispASRStreamingEventDTO: Decodable {
    let type: String
    let utteranceId: Int?
    let text: String?
    let t0: Double?
    let t1: Double?
    let t: Double?

    enum CodingKeys: String, CodingKey {
        case type
        case utteranceId = "utterance_id"
        case text
        case t0
        case t1
        case t
    }
}
```

`ASRStreamingEvent.silence` should carry `timestampMs` because CrispASR gives timeline `t`, not duration:

```swift
case silence(timestampMs: Int)
```

### 2. Keep parser as a named unit

Add/keep an explicit parser to avoid coupling wire format to the client loop:

```swift
public enum CrispASRStreamingParser {
    public static func parseLine(_ line: String) throws -> ASRStreamingEvent?
}
```

This becomes the contract test target.

### 3. Auth support only where transport supports it

Change transport protocol:

```swift
public protocol ASRStreamingTransport: Sendable {
    func connect(to url: URL, headers: [String: String]) async throws
    func send(_ data: Data) async throws
    func send(_ text: String) async throws
    func receive() async throws -> WebSocketMessage
    func disconnect() async
}
```

`URLSessionWebSocketTransport` should create `URLRequest`, apply headers, then create the websocket task.

Wire `settings.remoteASRAuthToken` into `Authorization: Bearer ...` if non-empty.

### 4. Model/language settings must stop lying

CrispASR CLI `--stream --stream-json` model/language are process startup flags, not per-WebSocket fields. Unless the target server supports a JSON control handshake, do not send invented fields.

Options:
- Keep `remoteASRModel` / `remoteASRLanguage` as documentation-only labels with UI copy: "configured on server".
- Or remove fields from UI for now.

Recommendation: remove or disable editable model/language fields in v1 settings and replace with explanatory static text.

### 5. Remote stream only one coherent audio source in v1

Remote WebSocket v1 should support:

- `.systemAudio`
- `.microphone`

Remote WebSocket v1 should reject/disable:

- `.microphoneAndSystem`

When user enables remote streaming with mixed capture, show status:

> Remote WebSocket captions require Microphone or System Audio capture. Mic + System will use local chunked transcription until mixing support lands.

Do not silently interleave sources.

### 6. HUD controller must be the presentation path

`MainContentView` should not inline `HudOverlayView` for the real overlay. It should:

- own `@StateObject private var hudController` or create a controller tied to `viewModel`
- call `hudController.present()` / `dismiss()` when `viewModel.isHudVisible` changes
- keep inline overlay only if explicitly named "in-window preview"; otherwise remove it

## Implementation Phases

## Phase 1 — Fix Streaming Wire Contract

### Files

- `Sources/ASRClient/ASRStreamingEvent.swift`
- `Sources/ASRClient/CrispASRStreamingClient.swift`
- `Tests/ASRClientTests/CrispASRStreamingClientTests.swift`

### Work

1. Replace `offsets`-based Codable logic with CrispASR DTO parsing.
2. Implement `CrispASRStreamingParser.parseLine(_:)`.
3. Convert `t0`/`t1` seconds to integer ms using stable rounding.
4. Parse silence `t` as timeline timestamp ms.
5. Ensure missing required fields on `partial` / `final` throws a clear parser error.
6. Stop silently dropping malformed server lines in the client; surface parser errors to the event stream unless they are empty whitespace lines.

### Tests

Add exact upstream samples:

```swift
{"type":"partial","utterance_id":1,"text":"is that they can be tuned","t0":10.20,"t1":13.20}
{"type":"final","utterance_id":1,"text":"is that they can be tuned and adjusted.","t0":10.20,"t1":17.80}
{"type":"silence","t":18.60}
```

Acceptance:

- partial utterance id `"1"`, start `10200`, end `13200`
- final utterance id `"1"`, start `10200`, end `17800`
- silence timestamp `18600`

## Phase 2 — Fix Auth and Dead Settings

### Files

- `Sources/ASRClient/WebSocketTransport.swift`
- `Sources/ASRClient/CrispASRStreamingClient.swift`
- `Sources/CarelessWhisperApp/AppViewModel.swift`
- `Sources/CarelessWhisperApp/Views/Settings/SettingsTabView.swift`
- `Sources/CarelessWhisperApp/SettingsStore.swift`
- docs

### Work

1. Add headers parameter to transport connect.
2. Make `URLSessionWebSocketTransport` use `URLRequest` with headers.
3. Add auth token injection in `AppViewModel.beginRemoteWebSocketStreaming()`:

```swift
var headers: [String: String] = [:]
let token = settings.remoteASRAuthToken.trimmingCharacters(in: .whitespacesAndNewlines)
if !token.isEmpty { headers["Authorization"] = "Bearer \(token)" }
```

4. Remove or disable runtime model/language UI fields. Preferred UI text:

> Model and language are configured when starting CrispASR. This client only streams PCM and reads JSON events.

5. Update docs accordingly.

### Tests

- Mock transport receives headers.
- Empty token sends no Authorization header.
- Non-empty token sends exactly `Bearer <token>`.

## Phase 3 — Prevent Mixed-Capture Corruption

### Files

- `Sources/CarelessWhisperApp/AppViewModel.swift`
- `Sources/CarelessWhisperApp/Views/Settings/SettingsTabView.swift` or recording UI status
- docs

### Work

1. Before starting remote streaming, check `settings.captureMode`.
2. If `.microphoneAndSystem`, do not start remote streaming.
3. Continue existing chunked/local capture path.
4. Show a clear status message.
5. Keep future seam for mixed-stream support:

```swift
enum RemoteStreamingAudioPolicy {
    case singleSource(AudioSource)
    case unsupportedMixedSource
}
```

### Tests

- Capture mode `.systemAudio` starts remote streaming.
- Capture mode `.microphone` starts remote streaming.
- Capture mode `.microphoneAndSystem` does not start remote streaming and does not call `sendAudio`.

If AppViewModel tests are too heavy, test the extracted policy function.

## Phase 4 — Make HUD Actually Floating

### Files

- `Sources/CarelessWhisperApp/Views/MainContentView.swift`
- `Sources/CarelessWhisperApp/Views/LiveCaptions/HudWindowController.swift`
- `Sources/CarelessWhisperApp/Views/LiveCaptions/HudOverlayView.swift`

### Work

1. Remove inline `HudOverlayView` from main ZStack, or rename it to explicit in-window preview.
2. Use `HudWindowController.present()` / `dismiss()` as the real toggle path.
3. Ensure controller lifetime survives SwiftUI view refresh.
4. Ensure closing HUD updates `viewModel.isHudVisible` without recursion.
5. Keep the HUD non-activating and floating above other apps.

### Manual Verification

- Start app.
- Toggle captions.
- Switch to another app.
- HUD remains visible above Meet/Teams.
- Close HUD; toolbar state updates.

## Phase 5 — Update Docs and Re-Review

### Files

- `docs/REMOTE_STREAMING_ASR.md`
- `docs/MEETING_PARTICIPANT_AX.md`
- original plan if needed

### Work

1. Replace invented JSON examples with upstream CrispASR examples.
2. Remove claim that `--stream` establishes a WebSocket listener unless verified. Phrase as:
   - "CarelessWhisper expects a WebSocket endpoint compatible with CrispASR JSON streaming events. If using CrispASR CLI `--stream`, provide a bridge process that exposes stdin/stdout over WebSocket."
3. Clarify model/language configured server-side.
4. Clarify remote mixed capture unsupported in v1.

### Verification

- `swift test`
- focused parser tests
- code review the fix diff only

## Required Final Review Gates

1. Spec compliance review against this plan.
2. Code quality review.
3. Adversarial review focused on:
   - wire format mismatch
   - audio stream ordering / backpressure
   - secret handling
   - HUD lifetime bugs

## Cook Command

```bash
/ck:cook /Users/nikethai/Documents/Project/Personal/carelesswhisper/plans/260531-1710-websocket-asr-review-fixes/plan.md --auto
```
