# carelesswhisper

Local-first meeting assistant foundation for Apple Silicon (Swift package).

## Implemented modules

- `Core`: shared models, routing decisions, HTTP abstraction
- `ASRClient`: in-process local clients (`WhisperKitLocalClient`, `ParakeetLocalClient`, `QwenLocalClient`)
- `Pipeline`: silence filtering, timestamp offset, adjacent segment merging
- `Providers`: OpenAI-compatible, Anthropic, Azure OpenAI adapters
- `MeetingIntel`: structured summary/minutes/actions/decisions generation
- `Connectors`: webhook, Notion, Obsidian, retry + dead-letter queue
- `Orchestration`: end-to-end workflow service
- `CarelessWhisperCLI`: transcript-driven local simulation CLI
- `CarelessWhisperApp`: macOS SwiftUI app with live capture/transcription, summary generation, and connector fanout

## Language routing policy

- `en` -> Parakeet route (FluidAudio-backed local engine)
- `vi`, `zh`, `zh-cn`, `zh-tw` -> Qwen route (currently disabled by default; falls back to Whisper)
- others -> Distil-Large-v3.5 fallback route
- hard safety fallback -> Whisper medium

Note: In stable mode (experimental multi-engine disabled), the app uses Whisper models only.

## Quick start

```bash
swift test
swift run carelesswhisper --transcript examples/sample-transcript.json --title "Weekly Sync" --offset-ms 1000
```

## Run the macOS app

```bash
swift run carelesswhisper-app
```

### App flow

1. Select capture mode (`Microphone`, `System Audio`, `Mic + System`).
2. (Optional) Enable experimental multi-engine and choose Parakeet/Qwen models.
3. Start recording and wait for chunked live transcript updates.
4. Stop recording.
5. Choose summary provider and click `Finish Meeting`.
6. Optional connector delivery to Obsidian/Notion/webhooks.

### In-app summary providers

- `Local Heuristic`
- `OpenAI Compatible` (OpenAI, Groq, Ollama, xAI, DeepSeek, custom compatible endpoints)
- `Anthropic`
- `Azure OpenAI`

### In-app integrations

- Obsidian markdown export
- Notion page creation
- Webhook delivery (Make/n8n/Zapier/custom)
- Retry with dead-letter queue under `~/Library/Application Support/carelesswhisper/dead-letter`

## ASR runtime

All primary ASR routes run in-process on device through local Swift clients.
There is no Parakeet/Qwen URL sidecar configuration in app settings.

Current runtime status:
- Parakeet route uses FluidAudio-backed local ASR.
- Qwen route wiring exists, but local Qwen runtime is not integrated yet; keep the Qwen route toggle disabled for Whisper fallback behavior.

## Connector notes

- `WebhookConnector` uses schema version `1.0`
- `ObsidianConnector` writes markdown into `<vault>/<folder>/`
- `NotionConnector` creates pages through `https://api.notion.com/v1/pages`
- `ConnectorDeliveryQueue` retries failed sends and writes dead-letter JSON files
