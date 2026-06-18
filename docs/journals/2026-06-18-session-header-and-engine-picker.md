# Journal — 2026-06-18

## Session Header Revamp + Engine-Aware Model Picker

### Trigger
User reported two UX issues in `carelesswhisper`:
1. The top toolbar (`CompactMainToolbar` in `MainContentView.swift`) felt cluttered and had redundant affordances.
2. The "Whisper Model" picker kept showing in `SessionSetupPopover` and the side-rail `sessionSetupCard` even after the user selected Parakeet — read as "stuck from older change."

### Root cause
- `CompactMainToolbar` rendered 7 elements (hamburger, hardcoded title, status badge, HUD toggle, Capture menu, Language menu, Session button). The "Session" button opened a popover that re-exposed the same Capture + Language + Whisper Model, creating three affordances for the same configuration surface.
- The model pickers in `SessionSetupPopover` (`MainContentView.swift:467`) and `RecordTabView.swift:549` were hardcoded to `Picker("Whisper Model", selection: $settings.asrModel)`. They never read `routerDecision().engine`, so toggling `enableParakeetEnglishRoute` in Settings flipped the active engine silently while the UI kept showing "Whisper Model."

### Decision
- **Unified session header**: replace `CompactMainToolbar` with a `SessionHeader` row of (hamburger, read-only title, status pill, engine pill Menu, HUD toggle).
- **Engine-aware picker**: add a single `RecorderViewSupport.asrModelField(for:settings:)` helper returning `.whisper` / `.parakeet` / `.qwen` / `.multiEngine`, derived from the same `SettingsStore` flags the router reads. Both the toolbar engine pill `Menu` and the side-rail model field `switch` on it.
- **Drop the popover entirely** — engine pill is the entry; multi-engine mode exposes "Manage in Settings →" rather than an inline disclosure.
- **No new `@Published` state**, no `SettingsStore` or `AppViewModel` changes. `parakeetModel` / `qwenModel` already exist on `SettingsStore`; `parakeetModelOptions` / `qwenModelOptions` already exist on `AppViewModel`.

### Impact
- Toolbar height unchanged (still `DesignTokens.toolbarHeight`).
- Engine state is fully derived — guarantees the UI label and the router decision agree.
- Side-rail card and toolbar stay in lockstep via the shared helper.
- Surfaces the bug class: any view rendering an engine-specific field must derive it from the router, not hardcode it.

### Artifacts
- `reports/brainstorm-2026-06-18-session-header-and-engine-picker.md` — approved design (14020 bytes)
- `plans/260618-0900-session-header-engine-picker/plan.md` — 5-phase implementation plan (323 lines), status `planned`

### Lessons
- When a config flag flips engine routing, every UI surface that mentions the engine must re-derive from the same source. Hardcoded "Whisper" labels in views that don't read `routerDecision()` will silently desync.
- Toolbar redundancy is a UX smell: when the body shows the same status pill, the toolbar probably shouldn't repeat it. Consolidate.
