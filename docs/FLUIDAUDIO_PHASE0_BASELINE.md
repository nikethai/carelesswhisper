# FluidAudio Phase 0 Baseline

This document captures Phase 0 (audit + scaffolding) for the FluidAudio upgrade plan.

## Current baseline (repo state)

- ASR routing is stable with Whisper fallback.
- Parakeet path uses FluidAudio in batch/chunk mode.
- Qwen runtime remains intentionally unimplemented.
- Parakeet model naming now aligns to FluidAudio 0.6b model IDs.

## Confirmed FluidAudio APIs in pinned revision

From `.build/checkouts/FluidAudio` in this workspace:

- Streaming manager: `StreamingAsrManager`
  - `start(source:)`
  - `start(models:source:)`
  - `streamAudio(_:)`
  - `transcriptionUpdates`
  - `finish()`
- VAD manager: `VadManager`
  - `makeStreamState()`
  - `processStreamingChunk(_:state:config:returnSeconds:timeResolution:)`

## Phase 0 scaffolding added

- Engine capability model:
  - `Sources/Core/ASREngineCapabilities.swift`
- Model download config model:
  - `Sources/Core/ModelDownloadConfig.swift`
- Streaming protocol surface:
  - `Sources/ASRClient/StreamingASRClient.swift`
- VAD client protocol surface:
  - `Sources/ASRClient/VADClient.swift`
- Settings keys for future rollout flags and network config:
  - `enableFluidAudioStreaming`
  - `enableFluidAudioVAD`
  - `enableFluidAudioAdvancedDiarization`
  - `modelRegistryURL`
  - `registryURL`
  - `httpsProxy`

These are intentionally non-invasive and do not alter runtime routing behavior.

## Metrics to collect before Phase 1 (streaming implementation)

- First transcript latency (speech to visible text).
- Per-chunk processing delay.
- CPU and memory over 10/30-minute sessions.
- Fallback activation rate under forced Parakeet failures.

## Go/No-Go checklist for Phase 1

- [ ] Baseline metrics captured and documented.
- [ ] Existing tests green.
- [ ] Streaming API assumptions verified against pinned FluidAudio revision.
- [ ] Feature flag gates in place (`enableFluidAudioStreaming`).

