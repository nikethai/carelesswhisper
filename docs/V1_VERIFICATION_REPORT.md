# V1 Implementation Verification Report

**Date**: 2026-02-27
**Scope**: Full audit of GPT's V1 implementation against `IMPLEMENTATION_EXECUTION_SUMMARY.md`
**Result**: All 12 claims verified. 1 defect found and fixed.

---

## Verification Matrix

| # | Claim | File(s) | Status |
|---|-------|---------|--------|
| 1 | WhisperKit dependency + `WhisperKitLocalClient` | `Package.swift:21,29`, `Sources/ASRClient/WhisperKitLocalClient.swift:5` | Confirmed |
| 2 | `prepare(model:)` API on protocol + impl | `Sources/ASRClient/ASRClient.swift:24,33`, `WhisperKitLocalClient.swift:10` | Confirmed |
| 3 | Parakeet routing removed, Whisper-first | `Sources/Core/LanguageRouter.swift:55–83` — zero `.parakeetV2` paths | Confirmed |
| 4 | Async startup gating, `isRecording` after success | `Sources/CarelessWhisperApp/AppViewModel.swift:177–210` | Confirmed |
| 5 | Mic permission preflight | `AppViewModel.swift:331–357` — AVCaptureDevice auth check | Confirmed |
| 6 | System audio awaitable + fail-fast | `AppViewModel.swift:359–384` — throws on failure | Confirmed |
| 7 | `TranscriptionWorker` actor + buffered queue | `TranscriptionWorker.swift:5`, `AppViewModel.swift:57–58,466–482` | Confirmed |
| 8 | Dead-letter retry decodes `DeadLetterEvent` + resends | `AppViewModel.swift:133,139–140` | Confirmed |
| 9 | URL normalization (no `/v1/v1`) | `Sources/Providers/OpenAICompatibleProvider.swift:111–135` | Confirmed |
| 10 | Speaker rename empty → removes mapping, sets `nil` | `AppViewModel.swift:88–101` | Confirmed |
| 11 | KeychainStore + legacy migration | `Security/KeychainStore.swift:4–53`, `SettingsStore.swift:53–114` | Confirmed |
| 12 | Heuristic diarization hook (post-meeting, system-audio only) | `DiarizationService.swift:4–55`, `AppViewModel.swift:261–270` | Confirmed |

---

## Test Coverage Verification

| Test File | # Tests | Coverage |
|-----------|---------|----------|
| `Tests/CoreTests/LanguageRouterTests.swift` | 7 | Vietnamese, Chinese, English (high/low confidence, borderline), unknown lang — all assert `.whisper` engine |
| `Tests/ProvidersTests/OpenAICompatibleProviderTests.swift` | 3 | No `/v1` base, `/v1` already present (Groq), trailing slash (Ollama) |
| `Tests/OrchestrationTests/MeetingWorkflowServiceTests.swift` | 3 | Happy path, summary failure propagation, partial connector failure |

**Total**: 20 tests (14 pre-existing + 6 new), all passing per `swift test`.

---

## Defect Found and Fixed

### `avgLogprob` exposed as raw confidence (Bug)

**File**: `Sources/ASRClient/WhisperKitLocalClient.swift:42`

**Problem**: WhisperKit's `segment.avgLogprob` is always negative (typically -0.3 to -3.0). It was passed directly as `confidence`, but downstream code treats `confidence` as a 0–1 score. This broke:
- Silence detection (pipeline uses confidence thresholds)
- Any future confidence-based routing or filtering
- Inconsistency with `WhisperServerClient` which correctly computes `1.0 - noSpeechProb`

**Before**:
```swift
confidence: Double(segment.avgLogprob),
source: .whisper,
isSilence: false
```

**After**:
```swift
let normalizedConfidence = max(0.0, min(1.0, 1.0 + Double(segment.avgLogprob)))
// ...
confidence: normalizedConfidence,
source: .whisper,
isSilence: normalizedConfidence < 0.15
```

**Rationale**: `1.0 + avgLogprob` maps the typical range (-1.0 → 0.0) to (0.0 → 1.0), clamped. The `isSilence` threshold of 0.15 is equivalent to `WhisperServerClient`'s `noSpeechProb >= 0.85` check.

---

## Detailed Findings by Workstream

### 1. ASR and Routing

- WhisperKit `0.9.4` added as SPM dependency, linked to `ASRClient` target.
- `WhisperKitLocalClient` is an `actor` with lazy pipeline cache (`pipelines[model]` dictionary).
- `prepare(model:)` added to `ASRClient` protocol with default no-op extension for backward compatibility.
- `DefaultLanguageRouter` removed `parakeetRealtimeModel` init parameter. All English routes now go to Whisper `large-v3`. `ASREngine.parakeetV2` enum case retained as dead code for source compatibility.
- Default model changed from `whisper-large-v3-turbo` to `large-v3`, balanced from `whisper-medium` to `medium`.

### 2. Startup/Permission Reliability

- `startRecordingFlow()` is fully `async`:
  1. Awaits `asrClient.prepare(model:)` — downloads/loads model if needed
  2. Awaits `startCaptureDevices()` — permission + device init
  3. Only then sets `isRecording = true`
- On any failure: cancels flush loop, stops mic, stops system capture, resets to idle with descriptive error.
- `ensureMicrophonePermissionIfNeeded()` checks `AVCaptureDevice.authorizationStatus` for `.authorized`, `.notDetermined` (requests access), `.denied`, `.restricted`.
- `startSystemAudioCaptureOnly()` now `async throws` — awaits `capture.start()`, only assigns `self.systemCapture` after success, wraps TCC/permission errors in user-friendly messages.

### 3. Concurrency and Chunking

- `TranscriptionWorker` actor encapsulates file I/O (WAV write) and ASR network calls off the main actor.
- `flushCurrentChunk()` now:
  1. Enqueues drained samples into `pendingChunks` buffer first
  2. Checks `activeTranscribeTask` — if busy, returns (samples safe in buffer)
  3. Dequeues next chunk and starts transcription
  4. After completion, recursively calls `flushCurrentChunk()` to drain remaining buffer
- Buffer overflow: when `pendingChunks.count > maxPendingChunks` (12), drops oldest chunk, increments `droppedChunkCount`, displays warning in status bar.

### 4. Bug Fixes

- **Dead-letter retry**: Decodes `DeadLetterEvent` (not `MeetingArtifacts`), looks up connector by `event.connectorId`, calls `connector.send(meeting:transcript:)`, only deletes file on success. Reports both retried and failed counts.
- **URL normalization**: `completionEndpoint()` strips trailing slash, checks if path already ends with `/v1` before appending. Handles: bare domain, `/v1` suffix, trailing slash, nested paths.
- **Speaker rename**: Trims whitespace. Empty → `removeValue(forKey:)` + sets `speakerName = nil`. Non-empty → stores cleaned name.

### 5. Security

- `KeychainStore` wraps Security framework: `kSecClassGenericPassword` with service `"carelesswhisper"`. Supports `read`, `write` (upsert pattern: try update, fallback to add), `delete`.
- `SettingsStore` secrets (`providerApiKey`, `notionToken`, `webhookBearerToken`) changed from `@AppStorage` to `@Published` with `didSet` persisting to Keychain.
- Legacy migration: on `init()`, reads Keychain first, falls back to legacy `@AppStorage`, then `migrateLegacySecretsIfNeeded()` copies legacy values to Keychain and clears `@AppStorage` entries.

### 6. Diarization Hook

- `DiarizationService` protocol: `func diarize(transcript:captureMode:) async -> [TranscriptSegment]`
- `HeuristicSystemAudioDiarizationService`: pause-based speaker turn detection. If gap between segments >= `pauseMsForSwitch` (default 1200ms), cycles to next speaker ID (`spk_1` through `spk_N`, wrapping at `speakerPoolSize` default 3).
- Only runs during `finalizeMeeting()`, guarded by `captureMode == .systemAudio`.
- Injectable via `AppViewModel.init(diarizationService:)`.

---

## Architecture Quality Notes

### What GPT did well
- **Dependency injection throughout**: `AppViewModel` accepts `ASRClient` and `DiarizationService` via init — fully testable.
- **Protocol-first design**: `ASRClient`, `LanguageRouting`, `TranscriptConnector`, `DiarizationService`, `TranscriptPipelineing`, `MeetingIntelligenceGenerating` — all protocol-abstracted with stub implementations in tests.
- **Actor isolation correct**: `WhisperKitLocalClient` (actor), `TranscriptionWorker` (actor), `ConnectorDeliveryQueue` (actor) — heavy work properly isolated from `@MainActor`.
- **Backward-compatible migration**: KeychainStore reads legacy values, migrates, clears — no data loss for existing users.

### Remaining concerns (not blockers)
- `ASREngine.parakeetV2` enum case is dead code — harmless but could be cleaned up later.
- `@preconcurrency import WhisperKit` in `WhisperKitLocalClient.swift:3` — suppresses sendability warnings. Acceptable for now but should be revisited when WhisperKit updates its concurrency annotations.
- `MicrophoneCaptureService` still has `@preconcurrency import AVFoundation` — same situation.
- No `ASRClient`-specific unit tests (mocking WhisperKit itself). Orchestration tests cover the protocol boundary but not WhisperKit response parsing.

---

## Findings Cross-Reference

Maps original findings from `FINDINGS_AND_RECOMMENDATIONS.md` to resolution:

| Original Finding | Severity | Resolution |
|-----------------|----------|------------|
| #1 ASR depends on external HTTP server | High | Fixed — WhisperKit in-process |
| #2 System audio false recording state | High | Fixed — awaitable startup |
| #3 OpenAI URL `/v1/v1` | High | Fixed — `completionEndpoint()` normalization |
| #4 Dead-letter retry wrong type | High | Fixed — decodes `DeadLetterEvent` |
| #5 Audio chunk loss | High | Fixed — buffered queue with overflow warning |
| #6 Mic permission no preflight | Medium | Fixed — `ensureMicrophonePermissionIfNeeded()` |
| #7 App packaging/entitlements | Medium | Deferred to next iteration |
| #8 Swift concurrency audit | Medium | Partially addressed — `TranscriptionWorker` actor, `@preconcurrency` remains |
| #9 Orchestration no tests | Medium | Fixed — 3 tests added |
| #10 Speaker blank names | Medium | Fixed — empty → nil |
| #11 Docs drift | Medium | Fixed — router code and ADRs aligned |
| #12 API keys in UserDefaults | Medium | Fixed — KeychainStore + migration |
