# Current State

Date: 2026-02-26

## Implemented in code
- In-process Whisper transcription path via `WhisperKitLocalClient`.
- Whisper-only language routing (Parakeet runtime route removed).
- Recording startup now gates on ASR preparation + capture startup readiness.
- Dead-letter retry now replays `DeadLetterEvent` payloads.
- OpenAI-compatible URL normalization to avoid duplicated `/v1`.
- Secret migration from user defaults to Keychain for provider/webhook/notion tokens.
- Added orchestration and provider endpoint tests.

## Known limitations / next iteration
- Post-meeting speaker diarization currently uses a heuristic turn splitter for `System Audio` mode.
- Real-time captions and live translation are still out of scope for this release.
- Distribution packaging (signed app entitlements/notarization) is not finalized in this package-only setup.
