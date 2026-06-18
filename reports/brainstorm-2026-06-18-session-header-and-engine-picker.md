# Brainstorm: Session Header Revamp + Engine-Aware Model Picker

**Date:** 2026-06-18
**Status:** Approved
**Scope:** `Sources/CarelessWhisperApp/Views/MainContentView.swift`, `Sources/CarelessWhisperApp/Views/Record/RecordTabView.swift`, `Sources/CarelessWhisperApp/Views/Record/RecorderSharedContent.swift`

## Problem Statement

Two related UX defects in `carelesswhisper`:

1. **`CompactMainToolbar` is cluttered and partly redundant.** It renders: hamburger menu, hardcoded "CarelessWhisper" title, a "REC/Ready" status badge, an unlabelled HUD toggle, a Capture Mode `Menu`, a Language `Menu`, and a separate "Session" button. The hardcoded title duplicates the editable session title in the body, the "REC/Ready" badge duplicates the status pill in `sessionOverviewCard`, and the "Session" button opens a popover that re-exposes Capture + Language + Whisper Model — three affordances for the same configuration surface, with inconsistent label styles.

2. **The "Whisper Model" picker is hardcoded in two setup surfaces** — `SessionSetupPopover` (`MainContentView.swift:467`) and `sessionSetupCard` (`RecordTabView.swift:549`). Neither looks at `routerDecision().engine` from `AppViewModel`. When the user toggles `enableParakeetEnglishRoute = true` in Settings (switching the active engine to Parakeet), the UI still shows "Whisper Model" and the user reads it as the change not having stuck — classic "stale from older change" perception bug.

## Requirements

- Collapse the toolbar into a single high-signal row, eliminating redundant chrome.
- Make the model picker reflect the **actual** engine the router will use, sourced from `SettingsStore` flags the router already reads.
- Keep `SessionSetupPopover` and `RecordTabView.sessionSetupCard` consistent — they currently hold the same bug; fix both or neither.
- No new `@Published` state; engine is fully derived from existing `SettingsStore` flags (`enableExperimentalMultiEngine`, `enableParakeetEnglishRoute`, `enableQwenMultilingualRoute`).
- Toolbar height unchanged — still uses `DesignTokens.toolbarHeight`.

## Evaluated Approaches

### Toolbar revamp

| Option | Pros | Cons | Verdict |
|---|---|---|---|
| A. Unified session header (chosen) | One row, no duplicates; engine pill is the single discoverable entry to model config; minimal taps | Needs new component; "Session" popover goes away | Chosen |
| B. Keep toolbar, remove dupes | Smaller diff; less risky | Doesn't fix the "Session" button + 3 related affordances confusion; no real UX win | Rejected |
| C. Just fix the engine picker | Minimal change | Leaves the toolbar clutter unresolved | Rejected |

### Engine picker strategy

| Option | Pros | Cons | Verdict |
|---|---|---|---|
| Engine-aware labels (chosen) | Each engine gets its own picker bound to its own `settings.*Model`; no fake "Whisper" label for non-Whisper engines | Slight verbosity; three branches | Chosen |
| Single engine switcher + model list | Most explicit | Reinvents the routing logic; the engine is already decided by flags, no need to expose it as a 4th picker | Rejected |
| Show all but mark active | No state hidden | Three pickers, mostly irrelevant, more visual noise | Rejected |

### Popover scope

| Option | Pros | Cons | Verdict |
|---|---|---|---|
| Drop the popover entirely (chosen) | Zero popover friction; engine pill is the entry; capture/language live in the side-rail card | Toolbar loses quick capture/language toggles | Chosen |
| Popover = engine+model only | Mirrors toolbar scope | Still a popover, no extra value | Rejected (user wanted "drop entirely") |
| Popover keeps all fields | Consistent with side-rail card | Inconsistent with toolbar | Rejected |

### Title editability

| Option | Verdict |
|---|---|
| Inline editable in header | Rejected — focus fights with other controls, no real win |
| Read-only, edit in setup (chosen) | Chosen — title is editable in the side-rail card; toolbar shows the live value |

### Multi-engine mode in popover

Since the popover is dropped, this resolves to: how does the engine pill `Menu` render when both Parakeet and Qwen are enabled?

| Option | Verdict |
|---|---|
| Multi → link to Settings (chosen) | Chosen — keeps the engine pill `Menu` small; full multi-engine config lives in `SettingsTabView` |
| Multi → inline disclosure | Rejected — popover is gone, and an inline disclosure in a 4-row `Menu` is cramped |

## Final Recommended Solution

### A. `SessionHeader` component (replaces `CompactMainToolbar` in `MainContentView.swift`)

A single horizontal row with this layout (compact mode):

```
[☰]  [Meeting Title (read-only)]  [● REC]  [⚙ Parakeet ▾]
```

- Hamburger — `HamburgerMenu`, unchanged
- Session title — `Text(settings.meetingTitle)`, truncates, no focus
- Status pill — `StatusBadge` driven by `viewModel.isRecording` / `isFinalizing` / `status`
- Engine pill — tappable `Menu`; label is `RecorderViewSupport.shortASREngineLabel(for: settings)`, content is engine-aware (see below)
- HUD toggle — unchanged from current toolbar

### B. Engine pill `Menu` content

Driven by the new `asrModelField(for:settings:)` helper:

| Active engine | Menu items |
|---|---|
| `.whisper` | List of whisper models; selection writes to `settings.asrModel` |
| `.parakeetV2` | List of parakeet models; selection writes to `settings.parakeetModel` |
| `.qwen3` | List of qwen models; selection writes to `settings.qwenModel` |
| Multi (Parakeet + Qwen both on) | Single disabled item "Multi-engine"; sub-item "Manage in Settings →" that calls the existing `onOpenSettings` callback |

The engine pill `Menu` reuses the existing `toolbarMenuLabel(title:systemImage:)` helper with `systemImage: "cpu"` and `menuStyle(.borderlessButton)`.

### C. New helpers in `RecorderViewSupport.swift`

```swift
enum ASRModelField: Equatable {
    case whisper(options: [String], current: String)
    case parakeet(options: [String], current: String)
    case qwen(options: [String], current: String)
    case multiEngine
}

static func asrModelField(
    for viewModel: AppViewModel,
    settings: SettingsStore
) -> ASRModelField {
    let parakeetOn = settings.enableExperimentalMultiEngine && settings.enableParakeetEnglishRoute
    let qwenOn = settings.enableExperimentalMultiEngine && settings.enableQwenMultilingualRoute

    if parakeetOn && qwenOn { return .multiEngine }
    if qwenOn {
        return .qwen(
            options: viewModel.qwenModelOptions(including: settings.qwenModel),
            current: settings.qwenModel
        )
    }
    if parakeetOn {
        return .parakeet(
            options: viewModel.parakeetModelOptions(including: settings.parakeetModel),
            current: settings.parakeetModel
        )
    }
    return .whisper(
        options: viewModel.whisperModelOptions(including: settings.asrModel),
        current: settings.asrModel
    )
}

static func shortASREngineLabel(for settings: SettingsStore) -> String {
    let parakeetOn = settings.enableExperimentalMultiEngine && settings.enableParakeetEnglishRoute
    let qwenOn = settings.enableExperimentalMultiEngine && settings.enableQwenMultilingualRoute
    if parakeetOn && qwenOn { return "Multi-engine" }
    if qwenOn { return "Qwen 3" }
    if parakeetOn { return "Parakeet" }
    return "Whisper"
}
```

`shortEngineStatus(for:)` is kept (back-compat) but `SessionHeader` uses `shortASREngineLabel` so the pill shows "Parakeet" / "Qwen 3" / "Multi-engine" / "Whisper" — clearer than the existing "Hybrid local" / "Whisper" strings.

### D. `SessionSetupCard` in `RecordTabView.swift` (the side-rail card)

Replace the hardcoded `modelField` (line 549) with a switch on `RecorderViewSupport.asrModelField(for: viewModel, settings: settings)`:

- `.whisper` → existing `FormFieldGroup(label: "Whisper Model")` with `Picker` bound to `$settings.asrModel`
- `.parakeet` → `FormFieldGroup(label: "Parakeet Model")` with `Picker` bound to `$settings.parakeetModel` using `viewModel.parakeetModelOptions(...)`
- `.qwen` → `FormFieldGroup(label: "Qwen Model")` with `Picker` bound to `$settings.qwenModel` using `viewModel.qwenModelOptions(...)`
- `.multiEngine` → "ASR Engine" group with a `StatusBadge` ("Multi-engine") and a `Button("Manage in Settings →")` that calls `onOpenSettings?()`

### E. Removed code

- `SessionSetupPopover` struct (`MainContentView.swift:405-495`) — deleted
- `onOpenSessionSetup` callback and `isSessionSetupPresented` state in `MainContentView` — deleted
- Hardcoded `"CarelessWhisper"` `Text` in toolbar — deleted
- Standalone `"REC"/"Ready"` `StatusBadge` in toolbar — deleted
- `Capture` and `Language` `Menu`s in toolbar — deleted (still configurable in `sessionSetupCard`)
- Standalone `Session` button in toolbar — deleted (engine pill is the entry)

## File Touch List

| File | Change |
|---|---|
| `Sources/CarelessWhisperApp/Views/MainContentView.swift` | Replace `CompactMainToolbar` with `SessionHeader`; delete `SessionSetupPopover`; remove `onOpenSessionSetup`/`isSessionSetupPresented` plumbing |
| `Sources/CarelessWhisperApp/Views/Record/RecordTabView.swift` | Replace `modelField` (line 549) with engine-aware switch |
| `Sources/CarelessWhisperApp/Views/Record/RecorderSharedContent.swift` | Add `ASRModelField` enum, `asrModelField(for:settings:)`, `shortASREngineLabel(for:)` |

No new files. No changes to `SettingsStore` (per-engine model fields `parakeetModel`, `qwenModel` already exist). No changes to `AppViewModel` (`parakeetModelOptions`/`qwenModelOptions` already exist on lines 371/375).

## Implementation Considerations

- **Toolbar height**: keep using `DesignTokens.toolbarHeight` and the existing `padding(.horizontal, 12)` / `padding(.vertical, layoutMode == .compact ? 8 : 10)` wrapper.
- **Menu vs. picker**: on macOS, `Menu` with `menuStyle(.borderlessButton)` matches the existing toolbar look. The engine pill is a single `Menu` whose label is computed once per render — no nested state.
- **Multi-engine `Menu`**: the menu items are `Button`s; for the disabled "Multi-engine" indicator, use `.disabled(true)`. The "Manage in Settings →" item is a `Button` that calls `onOpenSettings`. Both are passed through `SessionHeader`'s initializer.
- **`onOpenSettings` plumbing**: `SessionHeader` takes `onOpenSettings: () -> Void` (the existing callback is already on `MainContentView`). `RecordTabView` already exposes `onOpenSettings: (() -> Void)?` on its initializer; the new multi-engine button reuses it.
- **`@ObservedObject` discipline**: `SessionHeader` keeps `@ObservedObject var viewModel: AppViewModel` and `@ObservedObject var settings: SettingsStore` so the engine pill re-renders when the flags flip.
- **No new `@Published` properties** on `AppViewModel` — engine state stays derived from `SettingsStore` flags.
- **Back-compat**: `shortEngineStatus(for:)` and `SessionSetupPopover`-related callbacks are removed; if any call sites outside `MainContentView` and `RecordTabView` reference them (search confirms: only those two files), they need a stub or removal in lockstep.

## Risks & Mitigations

| Risk | Mitigation |
|---|---|
| Multi-engine users see "Manage in Settings" instead of a model picker | Tooltip on the link explains where to configure; full multi-engine UI is one click away |
| The Menu's selected item doesn't visually highlight the active model | Use `Picker` inside the Menu, not `Button`s, so the active model gets the checkmark. Picker style is `.inline` inside the Menu (macOS-friendly). |
| Inline Menu in a compact toolbar can be tight on 13" screens | Limit to 4 items max per engine; collapse to single "Engine: X" entry when options are large |
| Removal of `SessionSetupPopover` breaks external callers | grep confirms only `MainContentView` references it; safe to remove |
| `RouterDecision` is private; helper doesn't call it | The helper re-reads the same `SettingsStore` flags the router uses (`enableExperimentalMultiEngine`, `enableParakeetEnglishRoute`, `enableQwenMultilingualRoute`) — guaranteed agreement because the router also reads from the same `SettingsStore` instance |
| Model field label changes from "Whisper Model" to "Parakeet Model" — could surprise muscle memory users | Acceptable; the new label is accurate, and the bug being fixed is exactly "I switched engine and the label didn't follow" |

## Success Metrics & Validation

- Toggling `enableParakeetEnglishRoute = true` in Settings flips the toolbar engine pill from "Whisper" to "Parakeet" on next view render.
- The `sessionSetupCard` model field shows "Parakeet Model" with parakeet options, bound to `parakeetModel` — not `asrModel`.
- Toolbar height unchanged (still uses `DesignTokens.toolbarHeight`).
- Negative test: `grep -r "SessionSetupPopover\|isSessionSetupPresented\|onOpenSessionSetup" Sources/` returns no matches.
- Negative test: `grep -r "Whisper Model" Sources/CarelessWhisperApp/Views/` returns no matches outside the `case .whisper` branch.
- Manual smoke test: cycle through all four engine states (Whisper-only, Parakeet-only, Qwen-only, Multi) and confirm the toolbar pill and side-rail card both reflect the active engine without restart.

## Next Steps

1. Hand off to `/ck:plan` for an implementation plan that turns this design into ordered tasks.
2. Plan should order work as: (a) add helpers in `RecorderSharedContent.swift`, (b) wire engine-aware `modelField` in `RecordTabView.swift`, (c) build `SessionHeader` and replace toolbar in `MainContentView.swift`, (d) delete `SessionSetupPopover` and dead state, (e) build & smoke test.
3. After plan completion, run project-wide build and a manual smoke test on all four engine states.

## Out of Scope (Explicit Non-Goals)

- No changes to `sessionOverviewCard` (hero card).
- No changes to `SettingsTabView` (engine toggles remain there).
- No changes to recording/streaming pipeline.
- No changes to `AppViewModel.engineStatus` string (still used by Settings tab for verbose mode descriptions).
- No new `@AppStorage` keys.
- No changes to `SettingsStore`.
