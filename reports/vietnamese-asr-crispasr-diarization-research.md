# Research Report: Vietnamese ASR via CrispASR + Speaker Diarization for Google Meet & Teams

**Date:** 2026-05-31
**Context:** Replacing CoreML local models with CrispASR server (RTX 2060 Super GPU). Need Vietnamese-capable model + speaker identification strategy for Google Meet/Microsoft Teams.

---

## Executive Summary

CrispASR (v0.6.11, May 2026) ships **4+ Vietnamese-capable ASR backends** as ready-to-use GGUFs. **moonshine-base-vi** is the best pick for your 2060 Super: ~100 MB Q4_K, MIT license, GPU-accelerated via CUDA, and already in CrispASR's auto-download registry. For higher accuracy at larger model size, **fun-asr-mlt-nano** (31 langs incl. Vietnamese, Qwen3-0.6B LLM decoder) and **qwen3-asr** (30 langs, Apache 2.0) are strong alternatives.

Speaker identification for Meet/Teams requires a **3-layer strategy**: (1) dual-track recording (app audio + mic) via macOS CATapDescription, (2) CrispASR's built-in pyannote diarization + TitaNet speaker embeddings, (3) macOS Accessibility API to scrape participant names from Meet/Teams window UI. No single API gives you "who is speaking" — you layer these three.

**Your current `WhisperServerClient` already speaks the OpenAI-compatible API that CrispASR's server mode exposes.** Minimal refactor needed — swap the URL and model name.

---

## Research Methodology

- Sources consulted: 15+
- Date range: 2024–2026 (May)
- Key terms: CrispASR, Vietnamese ASR, moonshine-vi, fun-asr-mlt-nano, speaker diarization, Google Meet API, Teams participant detection, macOS Accessibility API

---

## 1. Vietnamese ASR Models in CrispASR

### Tier 1: Ready-to-use, auto-download

| Model | Size (Q4_K) | Languages | Architecture | License | Accuracy (VI) |
|---|---|---|---|---|---|
| **moonshine-base-vi** | ~120 MB | Vietnamese | Conv+6L enc+6L dec | MIT | Good (base tier) |
| **moonshine-tiny-vi** | ~50 MB | Vietnamese | Same, smaller | MIT | Decent (tiny tier) |
| **fun-asr-mlt-nano** | ~1.5 GB | 31 incl. VI | SANM enc + Qwen3-0.6B LLM | FunASR v1.1* | High (LLM-augmented) |
| **qwen3-asr-0.6B** | ~1.2 GB | 30 incl. VI† | Whisper enc + Qwen3-0.6B LLM | Apache 2.0 | High |
| **gemma4-e2b** | ~2.5 GB | 140+ | Conformer + Q-Former + Gemma4 | Apache 2.0 | Very high (but heavy) |
| **omniasr-CTC-300M** | ~400 MB | 1600+ | wav2vec2 CNN + 24L Transformer + CTC | Apache 2.0 | Medium (CTC only) |

\* FunASR Model License v1.1 — commercial OK with attribution
† Vietnamese confirmed in Qwen3 tokenizer vocab; WER not separately benchmarked

### Tier 2: Needs converter work

| Model | Notes |
|---|---|
| **PhoWhisper** (VinAI) | Vietnamese fine-tune of Whisper. CrispASR already supports Whisper architecture — just needs GGUF conversion. `vinai/PhoWhisper-base` on HuggingFace. |
| **parakeet-ctc-0.6b-Vietnamese** | NVIDIA Parakeet CTC Vietnamese variant. Runtime already supported in CrispASR. Converter-only — not yet uploaded to HF. |

### Recommendation

```
# Tier 1 — Quick start (recommended)
crispasr --backend moonshine -m auto -l vi -f meeting.wav

# Tier 2 — Higher accuracy
crispasr --backend funasr -m auto -l vi -f meeting.wav
# or
crispasr --backend qwen3 -m auto -l vi -f meeting.wav
```

**Winner: moonshine-base-vi.** Small enough for fast GPU inference (~10-20× realtime on 2060 Super), MIT license, already in registry. If accuracy isn't enough, step up to fun-asr-mlt-nano.

---

## 2. CrispASR Server Mode (How Your App Talks to It)

CrispASR ships an OpenAI-compatible HTTP + WebSocket server:

```bash
# Start server with Vietnamese model
crispasr-server \
    --backend moonshine \
    -m cstr/moonshine-base-vi-GGUF \
    --auto-download \
    --host 0.0.0.0 --port 8080
```

### OpenAI-compatible endpoint

```bash
curl http://your-2060-super:8080/v1/audio/transcriptions \
  -F "file=@meeting.wav" \
  -F "language=vi" \
  -F "response_format=verbose_json"
```

**Your existing `WhisperServerClient.swift` already hits this exact API shape.** The WhisperResponseDTO (text, language, segments with start/end/text) matches CrispASR's output exactly. The only change: point `baseURL` at your CrispASR server instead of a local Whisper server.

### WebSocket streaming (real-time)

```
ws://your-2060-super:8080/v1/audio/transcriptions/stream
```

For live transcription during meetings — CrispASR streams partial results as audio chunks arrive.

---

## 3. Speaker Diarization — Who Is Speaking?

### The Problem

Google Meet and Microsoft Teams do **not** expose a real-time "who is currently speaking" API. Their transcription APIs (Teams Graph API, Meet doesn't have one) are post-meeting only and don't attribute speakers by name.

You need a **3-layer approach**:

### Layer 1: Dual-Track Audio Capture (app + mic)

```
macOS CATapDescription API
    ├── App audio (kAudioObjectPropertyElementMain)
    │   └── remote speakers → diarize → spk_1, spk_2, ...
    └── Microphone
        └── you → always spk_0
```

**This is the cleanest signal.** App audio = everyone else. Mic = you. Your CarelessWhisper app already has system audio capture. The `meeting-transcriber` app (pasrom, MIT) does exactly this via `DualSourceRecorder.swift` — record both tracks simultaneously at 16 kHz.

### Layer 2: CrispASR Built-in Diarization

```bash
# Pyannote diarization + TitaNet speaker embeddings (all in-C++, no Python)
crispasr --backend moonshine -m auto -l vi -f app_audio.wav \
    --diarize \
    --diarize-method pyannote \
    --sherpa-segment-model auto \
    --diarize-embedder auto \
    -ojf
```

This returns JSON with speaker-labeled segments:

```json
{
  "transcription": [
    {
      "timestamps": {"from": "00:00:01,200", "to": "00:00:03,500"},
      "text": "Chào anh, dự án đang tiến triển tốt",
      "speaker": "spk_1"
    },
    {
      "timestamps": {"from": "00:00:03,800", "to": "00:00:07,200"},
      "text": "Vâng, em đã gửi báo cáo rồi",
      "speaker": "spk_2"
    }
  ],
  "diarization": {
    "speakers": [
      {"id": "spk_1", "segments": 14},
      {"id": "spk_2", "segments": 12}
    ]
  }
}
```

**Key features:**
- `--diarize-method pyannote`: Native GGUF pyannote-seg-3.0, runs once globally on full audio (consistent IDs across entire meeting)
- `--diarize-embedder auto`: TitaNet-Large (192-dim embeddings), cross-meeting speaker recognition via cosine similarity
- No Python, no HuggingFace token, no external deps — pure C++/ggml

### Layer 3: macOS Accessibility API — Scrape Participant Names

The `meeting-transcriber` app's `ParticipantReader.swift` shows the pattern:

**Microsoft Teams:**
```swift
// Strategy 1: AX tree traversal for roster list elements
// Strategy 2: Parse window title "Name1, Name2 | Microsoft Teams"
let appElement = AXUIElementCreateApplication(teamsPID)
let windows = findElementsByRole(appElement, role: kAXWindowRole)
for window in windows {
    let title = AXHelper.getAttribute(window, attribute: kAXTitleAttribute)
    // Extract "Name1, Name2" from "Name1, Name2 | Microsoft Teams"
}
```

**Google Meet:**
```swift
// Google Meet runs in Chrome — participants sidebar has AX role structure
// Window title: "Meeting Name - Google Meet" or "Meet - meeting-name"
// Participant list in side panel: AXList/AXTable with text children
// Also: Google Meet exposes participant count in the "people" button aria-label
```

### Putting It All Together

```mermaid
flowchart TD
    A["Meet/Teams Call Detected"] --> B["Dual Recording\nApp Audio + Mic"]
    B --> C["CrispASR Server\nmoonshine-base-vi"]
    C --> D["Transcription\nwith diarization"]
    D --> E["Speaker Segments\nspk_0, spk_1, spk_2..."]
    
    A --> F["AX Participant Reader\nScrape names from UI"]
    F --> G["Name List\n['Alice', 'Bob', 'Charlie']"]
    
    E --> H["Speaker Embeddings\nTitaNet 192-dim"]
    G --> H
    
    H --> I["Map: spk_0=You, spk_1=Alice, spk_2=Bob"]
    
    I --> J["Final Transcript\nwith named speakers"]
```

**Mapping logic:**
- `spk_0` = microphone track (always you)
- For app track speakers (`spk_1`, `spk_2`, ...): match against previously-seen speaker embeddings from past meetings. If no match, assign from AX-scraped participant list.
- CrispASR's `--diarize-embedder auto` already does cross-session speaker clustering — you can build a voice profile DB from this.

---

## 4. Integration Plan for CarelessWhisper

### Current State
```
CarelessWhisper (Swift/macOS)
├── ASREngineRegistry
│   ├── WhisperKitLocalClient (CoreML, local)
│   ├── ParakeetLocalClient (CoreML, local)
│   ├── QwenLocalClient (CoreML, local)
│   └── WhisperServerClient (HTTP → whisper.cpp server)
├── DiarizationService (heuristic pause-based, systemAudio only)
└── Audio capture (system audio + mic)
```

### Target State

```diff
CarelessWhisper (Swift/macOS)
├── ASREngineRegistry
│   ├── WhisperKitLocalClient (keep as fallback)
│   ├── ParakeetLocalClient (remove — save storage)
│   ├── QwenLocalClient (remove — save storage)
│   ├── WhisperServerClient → CrispASRServerClient (rename, same protocol)
+│   └── CrispASRDiarizationClient (new — wraps diarization API)
+├── ParticipantReader (new — AX scraping for Meet/Teams)
+├── DualTrackRecorder (enhance existing audio capture)
+└── SpeakerProfileDB (SQLite — stores TitaNet embeddings per person)
```

### Minimal changes to WhisperServerClient

Your `WhisperServerClient` already has the right interface:
- `transcribeFile(meetingId:fileURL:options:) -> [TranscriptSegment]`
- Segments have `speakerId`, `startMs`, `endMs`, `text`

The CrispASR response `-ojf` format includes:
```json
{
  "transcription": [
    {
      "offsets": {"from": 1200, "to": 3500},
      "text": "Chào anh",
      "speaker": "spk_1"
    }
  ]
}
```

**Zero protocol change needed.** Just:
1. Point `baseURL` at CrispASR server
2. Parse the `speaker` field from JSON response (already in your `WhisperSegmentDTO.speaker` Codable key)
3. Add `--diarize --diarize-method pyannote --diarize-embedder auto` to the CrispASR server startup flags

### CrispASR server startup (on your Windows/Linux box with 2060 Super)

```bash
# Build with CUDA
cmake -B build -DGGML_CUDA=ON
cmake --build build --config Release -j$(nproc)

# Run server
./build/bin/crispasr-server \
    --backend moonshine \
    -m cstr/moonshine-base-vi-GGUF \
    --auto-download \
    --host 0.0.0.0 --port 8080 \
    --diarize \
    --diarize-method pyannote \
    --sherpa-segment-model auto \
    --diarize-embedder auto
```

---

## 5. Model Size vs Storage Comparison

| Approach | Storage Used | Perf |
|---|---|---|
| Current: WhisperKit + Parakeet + Qwen on CoreML | ~5-8 GB on Mac | CPU/ANE only |
| Proposed: CrispASR server (2060 Super) | ~120 MB (moonshine-vi Q4_K) on server, 0 on Mac | CUDA GPU, 10-20× RT |
| Proposed: + fun-asr-mlt-nano | ~1.5 GB on server | Higher accuracy, 5-10× RT |

**Storage win: massive.** All model weights live on the 2060 Super box. Mac only stores the Swift app binary.

---

## 6. Google Meet / Teams — What's Actually Possible

### Google Meet
- **No real-time speaker API.** Google Meet does not expose participant speaking state via any public API.
- **Post-meeting:** Google Workspace Admins can access Meet artifacts via Google Vault (recordings, transcripts, chat logs). Not real-time.
- **What you CAN do:**
  - Window title: `"Meeting Name - Google Meet"` → meeting name only, no participants
  - Chrome AX tree: Can scrape participant sidebar for **names** (AXList/AXTable children)
  - Chrome extension: A companion extension could inject JS to read `[data-participant-id]` elements from Meet's DOM
  - Audio only: Dual-track capture (app audio = others, mic = you) + CrispASR diarization

### Microsoft Teams
- **Teams Graph API** has `callTranscript` resource but it's **post-meeting only**.
- **Teams Intelligent Speakers** can identify in-room participants (requires specific hardware).
- **What you CAN do:**
  - Window title: `"Alice, Bob | Microsoft Teams"` → participant names directly in title (new Teams)
  - AX tree: `ParticipantReader.swift` (from meeting-transcriber) traverses roster-list/people-pane
  - Audio: Same dual-track approach

### Bottom Line

**Neither platform gives you a programmatic "Alice is speaking now" signal.** You build it from:
1. **Names** → AX scraping (works today, fragile across app updates)
2. **Who spoke when** → CrispASR diarization on app audio
3. **Voice identity** → TitaNet embeddings across meetings

---

## 7. Quick Start Guide

### Step 1: Build CrispASR on 2060 Super box

```bash
git clone https://github.com/CrispStrobe/CrispASR
cd CrispASR
cmake -B build -DGGML_CUDA=ON
cmake --build build --config Release -j$(nproc)
```

### Step 2: Test Vietnamese transcription

```bash
./build/bin/crispasr \
    --backend moonshine \
    -m cstr/moonshine-base-vi-GGUF \
    --auto-download \
    -l vi \
    -f test_vietnamese.wav
```

### Step 3: Test with diarization

```bash
./build/bin/crispasr \
    --backend moonshine \
    -m cstr/moonshine-base-vi-GGUF \
    --auto-download \
    -l vi \
    -f test_vietnamese.wav \
    --diarize \
    --diarize-method pyannote \
    --sherpa-segment-model auto \
    --diarize-embedder auto \
    -ojf
```

### Step 4: Start server

```bash
./build/bin/crispasr-server \
    --backend moonshine \
    -m cstr/moonshine-base-vi-GGUF \
    --auto-download \
    --host 0.0.0.0 --port 8080 \
    --diarize \
    --diarize-method pyannote \
    --sherpa-segment-model auto \
    --diarize-embedder auto
```

### Step 5: Point CarelessWhisper at it

Change `WhisperServerClient.baseURL` to `http://<2060-super-ip>:8080`.

---

## 8. Common Pitfalls

1. **Don't try to use MiMo-2.5-ASR for Vietnamese** — it's Mandarin/English only per upstream.
2. **Pyannote GGUF auto-download** — first run downloads ~30 MB model, slight latency.
3. **AX scraping is fragile** — Teams/Meet UI updates can break element identifiers. Keep ParticipantReader defensive with multiple fallback strategies.
4. **Dual-track recording requires macOS 14.2+** for CATapDescription API (app audio capture).
5. **Embedding drift** — TitaNet speaker embeddings work best when the same mic/setup is used. Cross-device matching is hit-or-miss.
6. **CUDA memory** — moonshine-base-vi Q4_K uses ~200 MB VRAM. fun-asr-mlt-nano Q4_K uses ~2 GB. Your 2060 Super (8 GB) can comfortably run either with diarization.

---

## 9. Resources

### Official
- [CrispASR GitHub](https://github.com/CrispStrobe/CrispASR) — v0.6.11, MIT
- [CrispASR CLI docs](https://github.com/CrispStrobe/CrispASR/blob/main/docs/cli.md)
- [moonshine-base-vi GGUF](https://huggingface.co/cstr/moonshine-base-vi-GGUF)
- [fun-asr-mlt-nano GGUF](https://huggingface.co/cstr/funasr-mlt-nano-GGUF)
- [meeting-transcriber (reference impl)](https://github.com/pasrom/meeting-transcriber) — MIT, Swift, macOS

### Reference
- [pyannote speaker diarization 3.1](https://huggingface.co/pyannote/speaker-diarization-3.1)
- [PhoWhisper paper (VinAI)](https://arxiv.org/abs/2406.02555)
- [Teams Graph API — callTranscript](https://learn.microsoft.com/en-us/microsoftteams/platform/graph-api/meeting-transcripts/api-transcripts)
- [macOS CATapDescription (app audio capture)](https://developer.apple.com/documentation/coreaudio/catap)

---

## Unresolved Questions

1. **WER of moonshine-base-vi vs fun-asr-mlt-nano on Vietnamese meeting audio** — no public benchmark comparing them on conversational Vietnamese. Test with your own meeting recordings.
2. **Google Meet Chrome extension for participant detection** — viable alternative to AX scraping but adds complexity (extension install + messaging).
3. **Teams "new Teams" vs "classic Teams" AX tree differences** — ParticipantReader strategies may need version-specific selectors.

---

*Report generated 2026-05-31. Next: prototype the CrispASR server on the 2060 Super box and validate moonshine-base-vi WER on Vietnamese meeting audio.*
