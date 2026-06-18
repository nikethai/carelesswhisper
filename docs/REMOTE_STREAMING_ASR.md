# Remote Streaming ASR (CrispASR) & Floating HUD Guide

This document describes the remote real-time streaming ASR integration, server setup, wire protocol, and the floating caption HUD in CarelessWhisper.

---

## 1. Overview

CarelessWhisper is **local-first** (CoreML/WhisperKit/Parakeet). Remote streaming is an **optional, default-off** path that sends captured audio to a CrispASR server over WebSocket for low-latency live captions during meetings (Google Meet, Teams, Zoom).

```
CarelessWhisper App                    CrispASR Server
┌──────────────────────┐     PCM       ┌─────────────────────┐
│ AudioStreamNormalizer├─────────────>│ parakeet / moonshine │
│                      │<─────────────┤                     │
│ HudWindowController  │  JSON-Lines  │                     │
└──────────────────────┘              └─────────────────────┘
```

### Privacy

- Remote streaming is **disabled by default** (`enableRemoteStreamingASR`).
- Audio leaves the Mac only when the user explicitly enables it.
- Auth token is in the macOS **Keychain**, never UserDefaults.
- If the WebSocket fails, the local recording and chunked transcription continue.

---

## 2. CrispASR Server Setup

CrispASR's `--stream` mode reads PCM from stdin and writes JSON-Lines to stdout. It does **not** open a WebSocket listener. Use a bridge (`websocat`, custom sidecar, or CrispASR server mode) to expose it over WebSocket.

### Minimal bridge with websocat

```bash
# Terminal 1 — CrispASR writes JSON-Lines to stdout
crispasr --stream --stream-json \
  -m parakeet-tdt-0.6b-v3.gguf \
  -l en \
  --vad \
  --stream-step 500 \
  --stream-final-on-silence-ms 800 \
  | websocat -t ws-listen:0.0.0.0:8080 -
```

CarelessWhisper then connects to `ws://<host>:8080`.

### What CarelessWhisper does NOT send

- **Model** and **language** are set at CrispASR startup (`-m`, `-l`). They are NOT sent over WebSocket.
- Only raw 16 kHz mono PCM audio frames are sent on the socket.

### Capture mode restriction (v1)

Remote WebSocket streaming supports **single-source capture** only:
- `System Audio` — remote speakers
- `Microphone` — your voice

**Not supported:** `Mic + System` mixed capture. If enabled, remote streaming is silently disabled and local chunked transcription continues. This will be lifted when a mixer or dual-stream protocol is added.

---

## 3. Audio Stream Normalization

macOS capture (AVFoundation / ScreenCaptureKit) delivers Float PCM at system sample rate (typically 48 kHz), often stereo.

`AudioStreamNormalizer.normalize(samples:sampleRate:channelCount:)` converts:

1. **Downmix** — stereo → mono (channel averaging)
2. **Resample** — source rate (e.g. 48 kHz) → 16 kHz via linear interpolation
3. **Quantize** — Float (-1.0..1.0) → Int16 LE
4. **Send** — raw binary WebSocket frame

---

## 4. Wire Protocol: CrispASR JSON-Lines

The WebSocket carries **binary PCM frames** (Mac → Server) and **JSON-Lines text frames** (Server → Mac).

### Message format (Server → Mac)

Each line is one JSON object. CrispASR v0.6.11 `--stream-json` emits:

```json
{"type":"partial","utterance_id":1,"text":"is that they can be tuned","t0":10.20,"t1":13.20}
{"type":"partial","utterance_id":1,"text":"is that they can be tuned and adjusted","t0":10.20,"t1":16.20}
{"type":"final","utterance_id":1,"text":"is that they can be tuned and adjusted for a specific hardware target.","t0":10.20,"t1":17.80}
{"type":"silence","t":18.60}
```

| Field | Type | Meaning |
|---|---|---|
| `type` | string | `partial`, `final`, or `silence` |
| `utterance_id` | int | Stable ID for the current utterance (partials and final share the same ID) |
| `text` | string | Transcribed text |
| `t0` | float | Utterance start time in seconds since stream start |
| `t1` | float | Last speech frame time in seconds (partials) or utterance end (final) |
| `t` | float | Current stream time (silence heartbeats) |

### Parser behavior

CarelessWhisper's `CrispASRStreamingParser`:

- Converts `t0`/`t1` seconds to millisecond integers: `(t0 * 1000).rounded()` → `startMs`
- Empties/whitespace-only lines are skipped silently
- Malformed JSON lines emit a `.connectionState(.failed(parserError))` event — the stream stays alive
- Fragmented JSON (split across WebSocket frames) and batched JSON (multiple lines per frame) are both handled by the line-buffer in `CrispASRStreamingClient`

### Event types emitted by the client

```swift
public enum ASRStreamingEvent: Sendable, Equatable {
    case partial(StreamingUtterance)
    case final(StreamingUtterance)
    case silence(timestampMs: Int)
    case connectionState(ASRStreamingConnectionState)
}
```

### Auth header

If `remoteASRAuthToken` is set in settings, the WebSocket handshake includes:

```
Authorization: Bearer <token>
```

The token is stored in the macOS Keychain and sent via `URLRequest` header during `connect()`.

---

## 5. Floating HUD Caption Overlay

The caption overlay runs in its own `NSPanel` window via `HudWindowController`:

- **Non-activating** — never steals focus from Meet/Teams
- **Floating** — `.level = .floating`, visible above other apps
- **Cross-space** — `.canJoinAllSpaces`, follows full-screen spaces
- **Translucent** — `NSVisualEffectView` with `.hudWindow` material, respects Light/Dark mode
- **Draggable** — `isMovableByWindowBackground = true`

Toggle via the captions button (bubble icon) in the toolbar. Closing the panel updates `viewModel.isHudVisible`.

### Display states

| State | Rendering |
|---|---|
| `partial` | Italic, reduced opacity (0.6), trailing block cursor |
| `final` | Full contrast, normal weight, pushed to scroll history |
| `silence` | No visual change (heartbeat only) |
| `connectionState` | Status bar indicator in the HUD header |

---

## 6. Verification

```bash
swift test --filter ASRClientTests
```

Tests cover: exact upstream JSON samples, fragmented/batched frames, auth header injection, normalizer downmixing, and parser error handling.

---

## 7. Configuration Reference

| Setting | Key | Storage | Notes |
|---|---|---|---|
| Enable | `enableRemoteStreamingASR` | UserDefaults | Default `false` |
| WebSocket URL | `remoteASRWebSocketURL` | UserDefaults | `ws://host:port` |
| Auth token | `remoteASRAuthToken` | Keychain | Sent as `Authorization: Bearer` header |
| (Model) | `remoteASRModel` | UserDefaults | Display-only; set on server |
| (Language) | `remoteASRLanguage` | UserDefaults | Display-only; set on server |
