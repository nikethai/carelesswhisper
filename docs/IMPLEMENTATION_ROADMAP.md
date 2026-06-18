# CarelessWhisper — Implementation Roadmap

**Date**: 2026-02-26

## Status Note
- Use `docs/IMPLEMENTATION_PLAN_V1.md` as the locked current delivery plan.
- Use `docs/IMPLEMENTATION_EXECUTION_SUMMARY.md` for implemented changes and validation results.

---

## Phase 1: Make It Real (P0 — Foundation)

**Goal**: Working end-to-end flow: record → transcribe → summarize → export

### Tasks

1. **Integrate WhisperKit as SPM dependency**
   - Add `argmaxinc/WhisperKit` to `Package.swift`
   - Create `WhisperKitEngine` wrapper in `ASRClient` module
   - Support model selection (tiny, base, small, medium, large-v3, distil-large-v3)
   - Handle first-run model download UX

2. **Update LanguageRouter**
   - Remove Parakeet v2 routes
   - Map languages to WhisperKit model sizes:
     - `vi`, `zh` → large-v3
     - `en` → large-v3 (accent robustness) or distil-large-v3 (speed)
     - Others → medium
   - Add user override capability

3. **Wire audio capture to WhisperKit**
   - Connect `MicrophoneCaptureService` to WhisperKit streaming API
   - Connect `SystemAudioCaptureService` for system audio
   - Handle audio format conversion (PCM → WhisperKit input format)

4. **End-to-end orchestration**
   - Wire `MeetingWorkflowService`: capture → transcribe → pipeline → intelligence → fanout
   - Test with real microphone input
   - Test CLI with sample audio files

5. **Add missing tests**
   - `ASRClient` tests (mock WhisperKit responses)
   - `Orchestration` tests (integration flow)

### Exit Criteria
- Can record a meeting via microphone
- Transcript appears in UI with timestamps
- Silence segments filtered
- Can export raw transcript to Obsidian vault as markdown

---

## Phase 2: Meeting Intelligence (P1 — Core Value)

**Goal**: Automated meeting summarization with delivery to productivity tools

### Tasks

1. **Wire LLM providers for real summarization**
   - Configure at least one provider (Ollama for local, or OpenAI/Claude for cloud)
   - Test `MeetingIntelligenceService` with real transcripts
   - Generate: summary, minutes, action items, decisions

2. **Dictation mode with grammar correction**
   - Add dictation capture mode (continuous transcription)
   - LLM post-processing for punctuation, grammar, spelling
   - Provider selection optimized for latency (Ollama > Groq > Cloud)

3. **Test connectors with real services**
   - Obsidian: verify markdown file creation in vault
   - Notion: test page creation via API
   - Webhook: test with Make.com / n8n / Zapier endpoint
   - Verify dead-letter queue and retry behavior

4. **Settings UI**
   - WhisperKit model selection
   - LLM provider configuration (API keys, endpoints)
   - Connector configuration (vault path, Notion token, webhook URLs)
   - Language preference

### Exit Criteria
- Meeting ends → summary + minutes + actions generated via LLM
- Results delivered to Obsidian automatically
- Dictation mode produces clean, punctuated text
- At least one webhook integration tested end-to-end

---

## Phase 3: Speaker Identification (P1 — Meeting Differentiator)

**Goal**: Identify who said what in meetings

### Tasks

1. **Set up pyannote Python sidecar**
   - Bundle pyannote diarization script
   - Define JSON protocol between Swift and Python process
   - Handle Python environment detection/setup
   - Manage HuggingFace token for gated models

2. **Integrate diarization into pipeline**
   - Post-recording: send audio to pyannote sidecar
   - Receive speaker labels with timestamps
   - Merge speaker labels into transcript segments
   - Update `Models.swift` to include speaker field

3. **Speaker-aware meeting intelligence**
   - Update LLM prompts to include speaker attribution
   - Generate speaker-attributed minutes and action items
   - "Speaker 1 agreed to..." → "Alice agreed to..." (with learned names)

4. **Speaker management UI**
   - Display detected speakers with sample audio
   - Allow user to assign names to speaker labels
   - Persist speaker profiles for recurring meetings

### Exit Criteria
- Meeting transcript shows speaker labels (Speaker 1, Speaker 2, etc.)
- User can rename speakers
- Meeting minutes attribute actions to specific speakers

---

## Phase 4: Real-Time Features (P2 — Nice-to-Have)

**Goal**: Live captions, translation, and overlay

### Tasks

1. **Real-time caption overlay window**
   - Floating always-on-top window with live transcript
   - Configurable font size, position, transparency
   - Auto-scroll with latest text

2. **Live translation**
   - Use WhisperKit translation endpoint (`/v1/audio/translations`)
   - Display translated captions alongside original
   - Support for common target languages

3. **System audio capture improvements**
   - ScreenCaptureKit integration for reliable system audio
   - Handle permission flow gracefully
   - Combined mic + system audio mode

### Exit Criteria
- Floating caption window shows live transcription during meetings
- Basic translation working for at least one language pair

---

## Phase 5: Polish and Distribution (P3 — Future)

**Goal**: Production-ready application

### Tasks

1. **App distribution**
   - Code signing and notarization
   - DMG packaging
   - Auto-update mechanism

2. **Performance optimization**
   - Memory profiling with large models
   - Audio buffer optimization
   - Startup time optimization

3. **Advanced features (if viable)**
   - Parakeet v2 backend (if ONNX/CoreML path matures)
   - Custom fine-tuned models for specific accents
   - Meeting templates and recurring meeting detection
   - Calendar integration for meeting metadata

---

## Technology Stack Summary

| Component | Technology | License |
|-----------|-----------|---------|
| App framework | SwiftUI | Apple |
| Transcription engine | WhisperKit | MIT |
| Speaker diarization | pyannote.audio (Python sidecar) | MIT |
| LLM providers | OpenAI-compatible, Anthropic, Azure | — |
| Audio capture | AVFoundation, ScreenCaptureKit | Apple |
| Local LLM | Ollama | MIT |
| Build system | Swift Package Manager | Apple |
| Min platform | macOS 14+ (Sonoma), Apple Silicon | — |
