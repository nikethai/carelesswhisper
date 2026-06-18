# CarelessWhisper — Technology Research Notes

**Date**: 2026-02-26

---

## 1. WhisperKit (Primary Engine)

**Repository**: https://github.com/argmaxinc/WhisperKit
**Stars**: ~5,700 | **License**: MIT

### Key Features
- Pure Swift, designed for Apple Silicon
- CoreML/ANE native — no bridging layers
- Built-in streaming transcription with Voice Activity Detection
- Word-level timestamps
- Language auto-detection
- OpenAI-compatible local server with SSE streaming
- Token-level log probabilities
- Model sizes: tiny, base, small, medium, large-v3, distil variants
- Installation: SPM or Homebrew (`brew install whisperkit-cli`)

### Local Server Endpoints
- `POST /v1/audio/transcriptions` — transcribe audio (our ASRClient already targets this)
- `POST /v1/audio/translations` — translate audio to English
- Response formats: json, verbose_json (with word timestamps)
- SSE streaming support for real-time results

### Integration Options

**Option A — Direct Swift API** (recommended for real-time):
```swift
import WhisperKit
let pipe = try await WhisperKit(model: "large-v3")
let result = try await pipe.transcribe(audioPath: "audio.wav")
// result.text, result.segments (with timestamps)
```

**Option B — Local Server** (works with existing ASRClient):
```bash
whisperkit-cli serve --model large-v3 --port 8080
# Our ASRClient POSTs to /v1/audio/transcriptions — already compatible
```

### Model Performance (Apple Silicon)

| Model | Size | Speed (M2) | Accuracy |
|-------|------|------------|----------|
| tiny | 39M | ~30x realtime | Low |
| base | 74M | ~20x realtime | Moderate |
| small | 244M | ~10x realtime | Good |
| medium | 769M | ~4x realtime | Better |
| large-v3 | 1.5G | ~2x realtime | Best |
| distil-large-v3 | ~750M | ~6x realtime | Near-best |

### WhisperKit Pro SDK (Commercial)
- 9x faster inference
- Higher accuracy models
- **Speaker diarization included**
- Deepgram-compatible local server
- Not open-source — relevance: may release patterns/components later

---

## 2. whisper.cpp (Fallback Engine)

**Repository**: https://github.com/ggerganov/whisper.cpp
**Version**: v1.8.1 | **License**: MIT

### Apple Silicon Support
- ARM NEON, Accelerate framework, Metal GPU
- CoreML/ANE via `-DWHISPER_COREML=1` build flag
- ANE provides ~3x speedup over CPU-only
- Zero runtime allocations
- Swift Package available (wraps C API)

### CoreML/ANE Setup
1. Build with `-DWHISPER_COREML=1`
2. Convert encoder: `python models/convert-whisper-to-coreml.py`
3. First run slow (ANE compilation), subsequent runs fast
4. Encoder on ANE, decoder on CPU/GPU

### When to Use Over WhisperKit
- Need GGML model format support
- Need maximum low-level control over inference
- WhisperKit has a specific model/feature gap

---

## 3. NVIDIA Parakeet v2

**Model**: nvidia/parakeet-tdt-0.6b-v2
**Parameters**: 600M | **License**: CC-BY-4.0

### Specifications
- Architecture: FastConformer (XL) encoder + TDT decoder
- Languages: English only
- Average WER: 6.05% (greedy, no LM)
- LS-clean WER: 1.69%, LS-other WER: 3.19%
- Max audio: 24 minutes single-pass
- Input: 16kHz mono WAV/FLAC
- Automatic punctuation and capitalization

### Apple Silicon Conversion Paths

| Path | Feasibility | Issues |
|------|-------------|--------|
| NeMo/PyTorch on MPS | Possible but unsupported | Performance significantly slower, unsupported ops |
| ONNX export | Partial | `model.export()` works but TDT decoder has custom ops |
| ONNX → CoreML | Risky | Dynamic axes, attention mechanisms may not map |
| Direct CoreML | None | No official support from NVIDIA |

### Verdict
**Not viable for Apple Silicon.** NVIDIA states models are "designed for NVIDIA GPU-accelerated systems." The conversion pipeline (NeMo → ONNX → CoreML) has operator compatibility issues at each step. Whisper large-v3 via WhisperKit is the pragmatic alternative.

---

## 4. Speaker Diarization Options

### pyannote.audio (v3.x) — RECOMMENDED APPROACH

**Repository**: https://github.com/pyannote/pyannote-audio
**License**: MIT

- PyTorch-based, mature and well-tested
- Models gated on HuggingFace (requires token + agreement)
- macOS: runs on CPU (MPS backend has unsupported ops)
- Integration: Python subprocess from Swift app

**Challenges**:
- MPS backend unreliable — fall back to `device="cpu"`
- Some ONNX/torchaudio deps may need conda-forge builds
- Adds Python runtime dependency

### WhisperX

**Repository**: https://github.com/m-bain/whisperX

- Combines Whisper + pyannote in single pipeline
- Popular validated combination
- Python-based, similar macOS constraints

### Other Options Evaluated

| Option | Notes |
|--------|-------|
| NVIDIA NeMo diarization | CUDA-optimized, not Mac-friendly |
| SpeechBrain | Has recipes, PyTorch, similar MPS limits |
| Apple Speech framework | Basic speaker change detection only |
| WhisperKit Pro SDK | Has diarization but commercial |

### Diarization Integration Architecture

```
┌─────────────────┐     ┌──────────────────────┐
│   Swift App     │     │   Python Sidecar      │
│                 │     │                        │
│  Audio file ────┼────>│  pyannote.audio        │
│                 │     │  - Load pipeline       │
│                 │     │  - Process audio       │
│  JSON response <┼─────│  - Output speaker      │
│  (speaker       │     │    segments as JSON    │
│   segments)     │     │                        │
└─────────────────┘     └──────────────────────┘

JSON Protocol:
{
  "speakers": [
    {"speaker": "SPEAKER_00", "start": 0.5, "end": 3.2},
    {"speaker": "SPEAKER_01", "start": 3.5, "end": 7.1}
  ]
}
```

---

## 5. OpenSuperWhisper

**Repository**: https://github.com/Starmel/OpenSuperWhisper
**Stars**: ~649 | **Language**: Swift

### What It Is
- macOS dictation app using Whisper (and possibly Parakeet)
- System-wide voice-to-text input
- Runs locally on-device
- Actively maintained

### Useful Patterns to Study
- macOS system-wide dictation integration
- Audio capture pipeline implementation
- Hotkey registration for global shortcuts
- Parakeet integration attempts (tagged `parakeet`)

### Why Not Fork It
- Our architecture is more comprehensive
- It's a dictation tool, not a meeting assistant
- Smaller community — sustainability risk
- Clean-room approach gives full architectural control

---

## 6. Real-Time Transcription State of the Art

| Solution | Streaming Support | Quality |
|----------|------------------|---------|
| WhisperKit | Built-in, production-ready | Best for Swift |
| whisper.cpp `stream` | Manual buffer management | Good with effort |
| OpenSuperWhisper | Real-time dictation | Reference quality |

**How WhisperKit streaming works**:
- Overlapping sliding windows over 30-second Whisper chunks
- VAD manages audio chunking automatically
- Partial results via SSE for live display
- `WhisperAX` example app demonstrates the full pipeline

---

## 7. Language Support Research

### English with Asian Accents

Whisper large-v3 handles accented English well, especially:
- Indian English: Good performance
- Singaporean English (Singlish): Moderate — code-switching may confuse
- Malay-accented English: Moderate
- Vietnamese-accented English: Moderate

**Recommendation**: Use large-v3 (not smaller models) for accent robustness. Consider fine-tuning on accent-specific datasets if accuracy is insufficient.

### Vietnamese
- Whisper large-v3 supports Vietnamese natively
- Tonal language — larger models perform significantly better
- Route to large-v3 in LanguageRouter

### Chinese (Simplified/Traditional)
- Whisper large-v3 supports Chinese natively
- Route to large-v3 in LanguageRouter
- May need post-processing for simplified/traditional character selection

### Model Size → Language Quality

| Language | Minimum Model | Recommended |
|----------|---------------|-------------|
| English (native) | small | medium or large-v3 |
| English (accented) | medium | large-v3 |
| Vietnamese | medium | large-v3 |
| Chinese | medium | large-v3 |

---

## 8. External References

- [WhisperKit Documentation](https://github.com/argmaxinc/WhisperKit)
- [whisper.cpp README](https://github.com/ggerganov/whisper.cpp)
- [Parakeet v2 Model Card](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v2)
- [pyannote.audio Documentation](https://github.com/pyannote/pyannote-audio)
- [WhisperX](https://github.com/m-bain/whisperX)
- [OpenSuperWhisper](https://github.com/Starmel/OpenSuperWhisper)
- [ScreenCaptureKit (Apple)](https://developer.apple.com/documentation/screencapturekit)
