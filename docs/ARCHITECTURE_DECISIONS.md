# CarelessWhisper — Architecture Decision Records

**Date**: 2026-02-26

---

## ADR-001: Use WhisperKit as Primary Transcription Engine

**Status**: Accepted

**Context**: Need a local ASR engine that runs natively on Apple Silicon with real-time streaming support. Options evaluated: WhisperKit, whisper.cpp, Parakeet v2.

**Decision**: Use WhisperKit as the primary transcription engine.

**Rationale**:
- Pure Swift with native SPM integration (no C bridging)
- Built-in streaming transcription, VAD, word timestamps
- Ships OpenAI-compatible local server — our ASRClient already targets `/v1/audio/transcriptions`
- Native CoreML/ANE support for maximum Apple Silicon performance
- MIT license, actively maintained (~5.7k stars)
- Models from tiny → large-v3 with distil variants

**Alternatives rejected**:
- **whisper.cpp**: More mature but requires C bridging and manual streaming implementation. Keep as fallback.
- **Parakeet v2**: Superior accuracy (6.05% WER) but requires CUDA. No viable Apple Silicon path exists (NeMo → ONNX → CoreML conversion is unreliable). Engineering effort not justified.

**Consequences**:
- Add WhisperKit as SPM dependency
- Can use WhisperKit directly as Swift API OR via its local server (existing ASRClient works)
- Remove Parakeet route from LanguageRouter
- Model downloads required on first run (user selects model size)

---

## ADR-002: Drop Parakeet v2 from Language Router

**Status**: Accepted

**Context**: Original LanguageRouter routes high-confidence English to Parakeet v2 for speed. Parakeet is NVIDIA CUDA-only with no official Apple Silicon support.

**Decision**: Remove Parakeet routing. Route all languages through WhisperKit with appropriate model sizes.

**New routing policy**:
```
vi, zh, zh-cn, zh-tw  →  WhisperKit large-v3 (accuracy)
en (any confidence)    →  WhisperKit large-v3 (accent robustness)
en (realtime/dictation)→  WhisperKit distil-large-v3 (speed)
others                 →  WhisperKit medium (balanced)
```

**Rationale**:
- Parakeet requires NeMo → ONNX → CoreML conversion with potential operator issues
- Whisper large-v3 is close enough in accuracy for our use case
- Simplifies architecture (single engine, multiple model sizes)

**Consequences**:
- Update `LanguageRouter.swift` to remove Parakeet references
- Add model size selection to routing logic
- User can override model in settings

---

## ADR-003: Python Sidecar for Speaker Diarization

**Status**: Proposed

**Context**: Speaker diarization is a core meeting requirement. No production-ready native Swift solution exists for open-source diarization on Apple Silicon.

**Decision**: Use pyannote.audio as a Python subprocess for speaker diarization.

**Integration pattern**:
```
Swift App
  → Write audio chunk to temp file
  → Spawn Python process with pyannote script
  → pyannote processes on CPU
  → Returns speaker labels as JSON to stdout
  → Swift parses and merges into transcript segments
```

**Rationale**:
- pyannote.audio is the best open-source diarization solution
- Runs on macOS CPU (MPS backend unreliable)
- WhisperX (Whisper + pyannote) validates this combination works
- Adding Python as a dependency is acceptable for meeting use case (not real-time critical)

**Alternatives considered**:
- **Apple Speech framework**: Only basic speaker change detection, not full diarization
- **WhisperKit Pro SDK**: Good but commercial (defeats open-source goal)
- **Custom CoreML embeddings**: Very high effort, unproven

**Consequences**:
- Python 3.10+ required (bundled or user-installed)
- pyannote models need HuggingFace token (gated models)
- Diarization runs post-recording (not real-time)
- Can run in parallel with LLM summarization

**Future migration**: If a native Swift diarization solution emerges or CoreML conversion of speaker embedding models becomes viable, migrate away from Python dependency.

---

## ADR-004: OpenSuperWhisper as Reference, Not Base

**Status**: Accepted

**Context**: OpenSuperWhisper is a Swift macOS dictation app (~649 stars) that could serve as a fork base or library.

**Decision**: Use as architectural reference only. Do not fork or depend on it.

**Rationale**:
- Our existing architecture is more comprehensive (modular targets, meeting intelligence, connectors)
- OpenSuperWhisper is a dictation tool, not a meeting assistant
- Smaller community/codebase — risk of abandonment
- Our clean-room approach gives full control over architecture

**What to study from it**:
- macOS system-wide dictation integration patterns
- Audio capture implementation details
- Hotkey registration approach
- Any Parakeet integration attempts (tagged with `parakeet`)

---

## ADR-005: LLM Post-Processing for Grammar/Punctuation

**Status**: Proposed

**Context**: Dictation mode requires automatic spelling, punctuation, and grammar improvement.

**Decision**: Use existing LLM provider infrastructure for post-processing dictation output.

**Pattern**:
```
Raw transcript → LLM prompt ("Fix grammar, punctuation, spelling. Preserve meaning.") → Cleaned text
```

**Provider priority for dictation** (latency-sensitive):
1. Local Ollama (fastest, no network)
2. Groq (fast cloud inference)
3. OpenAI / Anthropic (reliable, higher latency)

**Rationale**:
- Already have OpenAI-compatible, Anthropic, and Azure providers implemented
- Small prompt with fast response — acceptable latency for dictation
- No additional dependencies needed
- User can choose provider based on their privacy/speed preferences

---

## ADR-006: Connector Architecture with Dead-Letter Queue

**Status**: Accepted (already implemented)

**Context**: Meeting results need reliable delivery to Obsidian, Notion, and webhooks.

**Decision**: Fan-out delivery with retry logic and dead-letter queue.

**Already implemented**:
- `ConnectorFanout` delivers to all configured connectors in parallel
- `ConnectorDeliveryQueue` handles retries
- Dead-letter queue at `~/Library/Application Support/carelesswhisper/dead-letter/`
- Webhook connector covers Make.com, n8n, Zapier, and custom endpoints

**No changes needed** — this is well-designed in the current scaffold.
