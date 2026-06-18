# CarelessWhisper V1 Implementation Plan

Date: 2026-02-26

## Objective
Ship a stable Apple Silicon local-first meeting workflow for system-audio online meetings (Google Meet/Zoom), with local transcription, robust startup/retry behavior, and post-meeting speaker attribution.

## Locked Decisions
- Scope: Stability-first.
- ASR runtime: In-process WhisperKit.
- Capture priority: System Audio for online meetings.
- Diarization timing: Post-meeting only.
- Extras out of scope: Live captions, live translation.
- Secrets: Move to Keychain now.
- ASR failure: Hard fail with setup guidance.
- Default model: `large-v3` (user-overridable in settings).

## Workstreams

### 1. ASR and Routing
- Add WhisperKit dependency.
- Add `WhisperKitLocalClient` and ASR `prepare(model:)` hook.
- Remove runtime Parakeet routing; keep Whisper-first language policy.

### 2. Startup and Permissions
- Gate recording start on ASR readiness + capture readiness.
- Add microphone permission preflight and clearer user guidance.
- Make system-audio startup awaitable and fail-fast.

### 3. Concurrency and Throughput
- Move chunk file/network work off the UI actor.
- Add buffered queue to avoid silent chunk drops.
- Emit explicit buffer pressure status warnings.

### 4. Reliability Fixes
- Fix dead-letter retry to replay `DeadLetterEvent` payloads.
- Normalize OpenAI-compatible endpoint paths to avoid duplicate `/v1`.
- Fix empty speaker rename behavior to remove blank labels.

### 5. Security and State
- Migrate provider/notion/webhook secrets from `@AppStorage` to Keychain.
- Keep non-secret preferences in `@AppStorage`.

### 6. Tests and Documentation
- Add Orchestration tests for happy/failure paths.
- Add provider URL normalization tests.
- Document implemented state vs next steps.

## Acceptance Criteria
- App transcribes locally without requiring external ASR server.
- Recording state never shows active when capture/ASR startup failed.
- Retry actually re-sends failed connector payloads.
- No `/v1/v1/...` URL regressions for OpenAI-compatible providers.
- UI remains responsive under long sessions/chunk backlog.
- Secrets are no longer persisted in plain user defaults.

## Deferred to Next Iteration
- Model-based diarization backend (pyannote/WhisperX sidecar).
- Live captions/translation overlays.
- Signed/distributed app packaging validation (entitlements/notarization).
