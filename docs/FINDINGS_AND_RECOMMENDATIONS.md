# Findings and Recommendations

Date: 2026-02-26
Scope reviewed: `Sources/CarelessWhisperApp`, `Sources/ASRClient`, `Sources/Providers`, `Sources/Orchestration`, `Sources/Connectors`, `Tests`, `Package.swift`, `docs/*.md`

## High

### 1. ASR runtime is not local-native yet (WhisperKit missing, app depends on external HTTP server)
- Evidence:
  - `Package.swift:1` has no WhisperKit dependency.
  - `Sources/CarelessWhisperApp/AppViewModel.swift:144` instantiates `WhisperServerClient`.
  - `Sources/ASRClient/WhisperServerClient.swift:42` calls `/v1/audio/transcriptions`.
- Impact:
  - Core transcription fails unless a separate local server is started manually.
  - The current app does not satisfy the “self-contained local ASR” goal.
- Recommendation:
  - Integrate WhisperKit directly as an in-process ASR engine, or bundle/start a managed local Whisper server from the app.
  - Add startup health checks and clear UI state when ASR backend is unavailable.

### 2. System audio start failure is asynchronous and can leave UI in a false “Recording” state
- Evidence:
  - Recording is marked active immediately after `startCaptureDevices`: `Sources/CarelessWhisperApp/AppViewModel.swift:156`.
  - System capture startup happens in a detached async `Task`: `Sources/CarelessWhisperApp/AppViewModel.swift:280`.
  - On failure, only status text is changed; recording state is not rolled back: `Sources/CarelessWhisperApp/AppViewModel.swift:284`.
- Impact:
  - In `systemAudio` mode, permission/authorization failure can result in no captured audio while UI still shows recording.
  - Meeting transcripts can be unexpectedly empty.
- Recommendation:
  - Make system capture startup awaitable in start flow and set `isRecording = true` only after capture is confirmed.
  - On startup failure, abort session and return UI to idle state.

### 3. OpenAI-compatible endpoint construction breaks default presets
- Evidence:
  - `Sources/Providers/OpenAICompatibleProvider.swift:71` appends `"/v1/chat/completions"`.
  - Presets/defaults already include `/v1` in base URLs:
    - `Sources/CarelessWhisperApp/AppMain.swift:389`
    - `Sources/CarelessWhisperApp/AppMain.swift:391`
    - `Sources/CarelessWhisperApp/SettingsStore.swift:22`
- Impact:
  - Requests become malformed (`.../v1/v1/chat/completions`) for common presets.
  - Summary generation fails for OpenAI-compatible providers.
- Recommendation:
  - Normalize base URL handling (support both root and `/v1` input forms).
  - Add integration tests for OpenAI, Groq, Ollama, DeepSeek, xAI presets.

### 4. Dead-letter retry flow decodes wrong payload type and does not redeliver
- Evidence:
  - Retry code decodes `MeetingArtifacts`: `Sources/CarelessWhisperApp/AppViewModel.swift:104`.
  - Dead-letter files store `DeadLetterEvent`: `Sources/Connectors/ConnectorDeliveryQueue.swift:20`.
- Impact:
  - Retry button does not re-attempt failed deliveries.
  - Failed deliveries remain unresolved while UI implies recovery.
- Recommendation:
  - Decode `DeadLetterEvent`, reconstruct payload, and resend through connector fanout.
  - Delete dead-letter files only on successful resend.
  - Add retry-path tests.

### 5. Audio chunk loss under load due to drain-before-check logic
- Evidence:
  - `flushCurrentChunk` drains accumulator (`takeAll`) before checking active transcription task:
    - `Sources/CarelessWhisperApp/AppViewModel.swift:312`
    - `Sources/CarelessWhisperApp/AppViewModel.swift:314`
- Impact:
  - Chunks are dropped when transcription latency is slower than capture rate.
  - Transcript gaps are likely in longer meetings.
- Recommendation:
  - Check `activeTranscribeTask` before draining, or enqueue chunks in FIFO.
  - Add explicit backpressure policy and warning when queue limits are reached.

## Medium

### 6. Microphone permission flow has no explicit preflight or recovery UX
- Evidence:
  - Mic capture starts directly with AVAudioEngine and no preflight request path:
    - `Sources/CarelessWhisperApp/Audio/MicrophoneCaptureService.swift:9`
    - `Sources/CarelessWhisperApp/Audio/MicrophoneCaptureService.swift:24`
  - Caller only surfaces generic startup failure text:
    - `Sources/CarelessWhisperApp/AppViewModel.swift:159`
- Impact:
  - Permission denial handling is fragile and user guidance is inconsistent.
- Recommendation:
  - Add explicit microphone authorization preflight and tailored remediation guidance in UI.

### 7. App packaging/entitlements are not ready for reliable distribution behavior
- Evidence:
  - No checked-in app entitlements or app-bundle privacy configuration is present in source tree (`Package.swift` executable target layout only).
  - Generated debug entitlements currently include only `com.apple.security.get-task-allow`:
    - `.build/arm64-apple-macosx/debug/carelesswhisper-app-entitlement.plist:5`
- Impact:
  - Permission behavior can vary between terminal-run/dev builds and signed app distribution.
  - Screen/mic capture reliability at distribution time is at risk.
- Recommendation:
  - Add explicit app-bundle packaging plan (Info.plist/privacy strings + entitlements strategy + signing/notarization).
  - Validate permissions in a signed build, not only `swift run`.

### 8. Strict-concurrency risk areas are not audited despite Swift 6 mode
- Evidence:
  - UI model is `@MainActor`: `Sources/CarelessWhisperApp/AppViewModel.swift:20`.
  - Heavy work is launched from actor-isolated context using `Task {}` (not `Task.detached`), so work can inherit MainActor execution context:
    - `Sources/CarelessWhisperApp/AppViewModel.swift:335`
  - Inside that task, synchronous file I/O runs before the first suspension point:
    - `Sources/CarelessWhisperApp/AppViewModel.swift:341` (`PCMChunkWriter.writeMonoWAV`)
  - ASR client also performs synchronous disk I/O before awaiting network:
    - `Sources/ASRClient/WhisperServerClient.swift:43` (`Data(contentsOf:)`)
  - `@preconcurrency` imports are used in capture services:
    - `Sources/CarelessWhisperApp/Audio/MicrophoneCaptureService.swift:1`
    - `Sources/CarelessWhisperApp/Audio/SystemAudioCaptureService.swift:4`
- Impact:
  - In long sessions or with larger chunks, synchronous pre-`await` I/O may execute on MainActor and cause UI jank/freezes.
  - This is both a responsiveness risk and a sendability/isolation audit gap in hot-path code.
- Recommendation:
  - Move chunk encoding + file/network I/O into a non-MainActor worker (dedicated actor or `Task.detached` boundary).
  - Keep only state mutations on `MainActor.run`.
  - Add stress tests (long meeting + slow ASR backend) and verify UI remains responsive.

### 9. Orchestration module has no direct test coverage
- Evidence:
  - `Sources/Orchestration/MeetingWorkflowService.swift` has no corresponding test target/files.
  - Existing tests cover only `Core`, `Pipeline`, `Connectors`, `MeetingIntel`:
    - `Tests/CoreTests/LanguageRouterTests.swift`
    - `Tests/PipelineTests/TranscriptPipelineTests.swift`
    - `Tests/ConnectorsTests/ConnectorsTests.swift`
    - `Tests/MeetingIntelTests/MeetingIntelligenceServiceTests.swift`
- Impact:
  - End-to-end workflow regressions (routing -> ASR -> pipeline -> summary -> fanout) can pass unnoticed.
- Recommendation:
  - Add `OrchestrationTests` with mocked dependencies and failure-path assertions.

### 10. Clearing speaker name can produce blank speaker labels
- Evidence:
  - Empty-name path removes mapping, then re-adds empty name:
    - `Sources/CarelessWhisperApp/AppMain.swift:369`
    - `Sources/CarelessWhisperApp/AppMain.swift:370`
  - `renameSpeaker` always writes provided name:
    - `Sources/CarelessWhisperApp/AppViewModel.swift:67`
- Impact:
  - Transcript can show blank speaker names instead of fallback speaker IDs.
- Recommendation:
  - Treat empty name as delete operation and set `speakerName = nil` for affected segments.

### 11. Documentation drift/conflict with implementation
- Evidence:
  - Docs state WhisperKit-first and Parakeet removal:
    - `docs/ARCHITECTURE_DECISIONS.md:9`
    - `docs/ARCHITECTURE_DECISIONS.md:40`
  - Code still routes English realtime to Parakeet path:
    - `Sources/Core/LanguageRouter.swift:77`
- Impact:
  - Contributors can implement against contradictory assumptions.
- Recommendation:
  - Add `docs/CURRENT_STATE.md` capturing what is implemented now vs planned.
  - Align router code and ADRs in the same PR when making engine changes.

### 12. API keys are stored in plain user defaults
- Evidence:
  - Sensitive values persisted via `@AppStorage`:
    - `Sources/CarelessWhisperApp/SettingsStore.swift:23`
    - `Sources/CarelessWhisperApp/SettingsStore.swift:42`
    - `Sources/CarelessWhisperApp/SettingsStore.swift:49`
- Impact:
  - Local secret exposure risk from preference storage.
- Recommendation:
  - Move secrets to Keychain and keep only non-sensitive settings in `@AppStorage`.

## Validation Snapshot
- `swift build --product carelesswhisper-app`: pass
- `swift test`: pass (14 tests)

## Priority Fix Order
1. Integrate real local ASR runtime (WhisperKit in-process or bundled managed server).
2. Fix capture startup/permission flow so recording state matches actual capture readiness.
3. Fix dead-letter retry to resend `DeadLetterEvent` payloads.
4. Fix OpenAI-compatible URL normalization.
5. Fix chunk-dropping/backpressure path.
6. Add `OrchestrationTests` and ASR integration tests.
7. Perform focused Swift concurrency audit for capture/transcribe pipeline.
8. Align docs with implementation direction.
9. Move secrets to Keychain.
