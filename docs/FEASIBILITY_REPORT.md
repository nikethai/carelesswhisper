# CarelessWhisper — Feasibility Report

**Date**: 2026-02-26
**Objective**: Replicate MacWhisper features locally using open-source tools on Apple Silicon
**Primary Use Case**: Meeting transcription, speaker identification, auto-summarization, and forwarding to productivity tools

---

## 1. Project Overview

CarelessWhisper is a local-first macOS meeting assistant that captures audio, transcribes via local ASR engines, generates structured meeting intelligence (summary, minutes, actions, decisions), and delivers results to Obsidian, Notion, and webhooks.

### Target Languages
- English (with Asian accent support: Indian, Singlish, Malay, Vietnamese accents)
- Vietnamese
- Chinese (Simplified and Traditional)

### Target Platform
- macOS 14+ (Sonoma)
- Apple Silicon only (M1/M2/M3/M4)

---

## 2. Technology Evaluation

### 2.1 Transcription Engines

#### WhisperKit (by Argmax) — RECOMMENDED

| Attribute | Detail |
|-----------|--------|
| Repository | [argmaxinc/WhisperKit](https://github.com/argmaxinc/WhisperKit) |
| Stars | ~5,700 |
| Language | Pure Swift |
| License | MIT |
| CoreML/ANE | Native, purpose-built |
| Real-time streaming | Built-in |
| VAD | Built-in |
| Word timestamps | Supported |
| Language detection | Supported |
| Local server | OpenAI-compatible (`/v1/audio/transcriptions`) |
| Models | tiny → large-v3, distil variants |
| Min requirements | macOS 14+, Xcode 15+ |

**Why WhisperKit wins**:
- Pure Swift — no C bridging needed
- Native SPM integration
- Built-in streaming transcription with VAD
- Ships an OpenAI-compatible local server — our existing `ASRClient` already targets this exact endpoint (`/v1/audio/transcriptions`)
- Actively maintained with strong community

**Swift API example**:
```swift
import WhisperKit
let pipe = try await WhisperKit()
let transcription = try await pipe.transcribe(audioPath: "audio.wav")?.text
```

#### whisper.cpp (by ggerganov) — FALLBACK

| Attribute | Detail |
|-----------|--------|
| Repository | [ggerganov/whisper.cpp](https://github.com/ggerganov/whisper.cpp) |
| Version | v1.8.1 |
| License | MIT |
| Language | C/C++ (Swift wrapper available) |
| ANE support | Yes (via CoreML encoder build flag) |
| Metal GPU | Fully supported |

**When to use**: Only if WhisperKit lacks support for a specific model format or feature. Requires more manual work (C bridging, custom audio buffer management for streaming).

#### Comparison Matrix

| Criteria | whisper.cpp | WhisperKit |
|----------|-------------|------------|
| Language | C/C++ (Swift wrapper) | **Pure Swift** |
| API cleanliness | Moderate (C bridging) | **Excellent (native)** |
| ANE support | Yes (via CoreML) | **Yes (native CoreML)** |
| Real-time streaming | Manual implementation | **Built-in** |
| Local server | No | **Yes (OpenAI-compatible)** |
| SPM integration | Possible | **Native** |
| Model flexibility | Any GGML model | CoreML models (HuggingFace) |

---

### 2.2 NVIDIA Parakeet v2 — NOT RECOMMENDED

| Attribute | Detail |
|-----------|--------|
| Model | nvidia/parakeet-tdt-0.6b-v2 |
| Parameters | 600M |
| License | CC-BY-4.0 |
| Average WER | 6.05% (greedy, no LM) |
| Languages | English only |
| Max audio | 24 minutes single-pass |

**Apple Silicon viability**:

| Conversion Path | Feasibility |
|----------------|-------------|
| Native NeMo/PyTorch on MPS | NOT officially supported, slow |
| ONNX export | Possible but TDT decoder complicates it |
| ONNX → CoreML | Tricky — dynamic axes, attention, TDT decoder |
| Direct CoreML | No official support from NVIDIA |

**Verdict**: The engineering effort to run Parakeet on Apple Silicon does not justify the accuracy gains over Whisper large-v3 via WhisperKit. NVIDIA explicitly states their models are "designed for NVIDIA GPU-accelerated systems." **Park this — revisit only if community ONNX/CoreML conversions mature.**

**Impact on architecture**: Remove Parakeet route from `LanguageRouter.swift`. Route all English (including high-confidence realtime) through WhisperKit with large-v3.

---

### 2.3 Speaker Diarization — CHALLENGING

This is the weakest link in the open-source Apple Silicon ecosystem.

| Approach | Native Swift? | Effort | Quality | Notes |
|----------|--------------|--------|---------|-------|
| **pyannote.audio** (Python sidecar) | No | Medium | Best open-source | Runs on CPU; MPS backend unreliable |
| **WhisperX** (Whisper + pyannote) | No | Medium | Good | Combined pipeline, Python-based |
| **Apple Speech framework** | Yes | Low | Basic | Speaker change detection only, not full diarization |
| **WhisperKit Pro SDK** | Yes | Low | Good | Commercial (not open-source) |
| **Custom CoreML embeddings** | Yes | Very High | Unknown | Convert speaker embedding models to CoreML |
| **SpeechBrain** | No | Medium | Decent | PyTorch-based, similar MPS limitations |

**Recommended path**:
1. **Phase 1**: Skip diarization, focus on transcription
2. **Phase 2**: Bundle pyannote.audio as a Python subprocess/sidecar
3. **Long-term**: Pursue CoreML conversion of speaker embedding models for fully native solution

**pyannote integration pattern**:
```
Swift App → spawn Python process → pyannote diarization on CPU → return speaker labels as JSON → merge into transcript segments
```

---

### 2.4 OpenSuperWhisper — REFERENCE ONLY

| Attribute | Detail |
|-----------|--------|
| Repository | [Starmel/OpenSuperWhisper](https://github.com/Starmel/OpenSuperWhisper) |
| Stars | ~649 |
| Language | Swift |
| Status | Actively maintained |
| Type | macOS dictation app |
| Tags | `macos`, `dictation`, `whisper`, `parakeet` |

**Verdict**: Study for macOS integration patterns (hotkeys, system-wide dictation, audio capture). Our existing architecture is already more comprehensive. Use as **reference/inspiration**, not a fork base. The `parakeet` tag is worth investigating — someone may have done partial Apple Silicon integration.

---

## 3. Current Codebase Assessment

### Existing Architecture (GPT-generated MVP)

```
carelesswhisper/
├── Package.swift              # swift-tools-version 6.0, macOS 14+
├── Sources/
│   ├── Core/                  # Models, HTTP client, LanguageRouter, errors
│   ├── ASRClient/             # Whisper server client (multipart POST)
│   ├── Pipeline/              # Silence filtering, timestamp offset, segment merge
│   ├── Providers/             # LLM adapters (OpenAI-compat, Anthropic, Azure)
│   ├── MeetingIntel/          # Summary, minutes, actions, decisions generation
│   ├── Connectors/            # Webhook, Obsidian, Notion + retry/dead-letter queue
│   ├── Orchestration/         # End-to-end workflow coordinator
│   ├── CarelessWhisperCLI/    # Offline transcript processing CLI
│   └── CarelessWhisperApp/    # SwiftUI app (audio capture, settings, UI)
│       └── Audio/             # Mic capture, system audio, PCM chunking
├── Tests/
│   ├── CoreTests/             # LanguageRouter tests
│   ├── PipelineTests/         # Pipeline tests
│   ├── ConnectorsTests/       # Connector logic tests
│   └── MeetingIntelTests/     # Meeting intelligence tests
└── examples/
    └── sample-transcript.json
```

**Zero external dependencies** — pure Foundation/AVFoundation/SwiftUI.

### Strengths
- Clean modular architecture with sensible dependency graph
- Two entry points (CLI for testing, SwiftUI for production)
- Pipeline already handles silence filtering and timestamp offset
- LLM provider adapters cover all required services
- Connector fanout with retry + dead-letter queue
- Language routing logic for multi-language support

### Gaps

| Gap | Severity | Notes |
|-----|----------|-------|
| No actual ASR engine integrated | Critical | HTTP client targets a server that doesn't exist yet |
| No speaker diarization | High | Core meeting requirement |
| Parakeet v2 route not viable | Medium | LanguageRouter routes to non-existent Parakeet backend |
| No dictation mode with grammar correction | Medium | LLM post-processing not wired |
| No real-time caption overlay | Low | Nice-to-have |
| No live translation | Low | Nice-to-have |
| Missing tests for ASRClient, Orchestration | Medium | Two modules untested |

---

## 4. Requirement Coverage Matrix

| Requirement | Current Status | Solution | Priority |
|-------------|---------------|----------|----------|
| Local Whisper transcription | Scaffolded (HTTP client) | Integrate WhisperKit directly or via its local server | P0 |
| Parakeet v2 for accuracy | Routed but not viable | Drop; use Whisper large-v3 | P0 |
| Apple Silicon only | Yes (macOS 14+) | Already correct | Done |
| Speaker diarization | Not implemented | pyannote Python sidecar | P1 |
| Auto punctuation/grammar (dictation) | Not implemented | LLM post-processing via Providers | P1 |
| Obsidian integration | Implemented | Needs real-world testing | P1 |
| Notion integration | Implemented | Needs real-world testing | P1 |
| Webhook (Make/n8n/Zapier) | Implemented | Needs real-world testing | P1 |
| Real-time captions | Scaffolded (capture services) | Wire to WhisperKit streaming | P2 |
| Live translation | Not implemented | WhisperKit `/v1/audio/translations` | P3 |
| LLM providers (OpenAI/Claude/Groq/Ollama/xAI/DeepSeek/Azure) | Implemented | OpenAI-compat covers most; Anthropic + Azure separate | Done |
| Silence segment filtering | Implemented + tested | Working | Done |
| Timestamp offset | Implemented + tested | Working | Done |
| Meeting summary/minutes/actions | Implemented + tested | Working | Done |
| Asian accent English | Addressed via routing | Use Whisper large-v3 for robustness | Done |
| Vietnamese/Chinese support | Routed to Whisper large | Use large-v3 model | Done |

---

## 5. Risk Register

| Risk | Probability | Impact | Mitigation |
|------|------------|--------|------------|
| Speaker diarization quality on CPU | High | Medium | Accept slower processing; batch after meeting ends |
| System audio capture permissions | Medium | High | Use ScreenCaptureKit API; handle permission UX gracefully |
| Whisper accuracy on heavy accents | Medium | Medium | Use large-v3 model; consider fine-tuning later |
| Python dependency for diarization | Medium | Low | Bundle via embedded Python or conda environment |
| WhisperKit model download size | Low | Low | Allow model selection; default to base/small for speed |
| Memory usage with large models | Medium | Medium | Monitor and cap; offer model size guidance in UI |
