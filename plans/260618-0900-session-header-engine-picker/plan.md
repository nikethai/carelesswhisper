---
title: Session Header and Engine-Aware Model Picker
status: completed
created: 2026-06-18
updated: 2026-06-18
blockedBy: []
blocks: []
scope:
  - Sources/CarelessWhisperApp/Views/MainContentView.swift
  - Sources/CarelessWhisperApp/Views/Record/RecordTabView.swift
  - Sources/CarelessWhisperApp/Views/Record/RecorderSharedContent.swift
---

# Session Header and Engine-Aware Model Picker Plan

## Executive Summary

Implement the approved design from `reports/brainstorm-2026-06-18-session-header-and-engine-picker.md`. Treat that brainstorm report as the source of truth.

Core design:

1. Add shared helpers that derive the active ASR model field from existing `SettingsStore` routing flags.
2. Replace the hardcoded side-rail `Whisper Model` picker with an engine-aware model picker.
3. Replace `CompactMainToolbar` with a smaller `SessionHeader` row.
4. Remove the redundant session setup popover and dead toolbar configuration controls.
5. Verify all four engine states: Whisper-only, Parakeet-only, Qwen-only, and Multi-engine.

## Existing Context

- `MainContentView.swift` currently owns `isSessionSetupPresented`, `CompactMainToolbar`, `SessionSetupPopover`, and `onOpenSessionSetup` callback plumbing.
- `CompactMainToolbar` currently repeats UI already available elsewhere: hardcoded title, REC/Ready badge, capture menu, language menu, and session setup button.
- `RecordTabView.swift` currently has a hardcoded `modelField` inside `sessionSetupCard` that always labels the picker `Whisper Model`.
- `RecorderSharedContent.swift` already contains shared recorder view helpers and is the correct place for engine/model display helpers.
- `AppViewModel` already provides `whisperModelOptions(including:)`, `parakeetModelOptions(including:)`, and `qwenModelOptions(including:)`.
- `SettingsStore` already stores `asrModel`, `parakeetModel`, `qwenModel`, and the router flags used to derive active engine state.

## Non-Goals

- No changes to `SettingsStore`.
- No changes to `AppViewModel`.
- No new `@Published` state.
- No changes to the recording, transcription, routing, or streaming pipeline.
- No changes to `SettingsTabView` engine toggles.
- No changes to `sessionOverviewCard`.
- No new files beyond this plan.
- No implementation work as part of this planning task.

## Target Architecture

```mermaid
flowchart TD
  A[SettingsStore engine flags] --> B[RecorderViewSupport.asrModelField]
  A --> C[RecorderViewSupport.shortASREngineLabel]
  B --> D[RecordTabView sessionSetupCard]
  B --> E[MainContentView SessionHeader Engine Menu]
  C --> E
  F[AppViewModel model options] --> B
  E --> G[Settings model bindings]
  D --> G
  E --> H[onOpenSettings for Multi-engine]
```

The active engine is derived from the same `SettingsStore` flags already used by routing:

- `enableExperimentalMultiEngine`
- `enableParakeetEnglishRoute`
- `enableQwenMultilingualRoute`

There is no separate engine state in the UI layer.

## Key Design Decisions

### Shared engine-aware model field

Add one shared enum and helper to keep the toolbar and side-rail model picker consistent:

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

### Header replaces toolbar and popover

`SessionHeader` replaces `CompactMainToolbar` and owns only high-signal controls:

```text
[☰]  [Meeting Title read-only]  [status pill]  [engine pill menu]  [HUD toggle]
```

The meeting title is read-only in the header. Editing remains in the side-rail session setup card.

### Engine menu is configuration entry point

The engine pill is a `Menu` using the existing toolbar menu label style with `systemImage: "cpu"` and `.menuStyle(.borderlessButton)`.

Menu content branches on `RecorderViewSupport.asrModelField(for:settings:)`:

- `.whisper` binds a picker to `settings.asrModel`.
- `.parakeet` binds a picker to `settings.parakeetModel`.
- `.qwen` binds a picker to `settings.qwenModel`.
- `.multiEngine` shows a disabled `Multi-engine` item and a `Manage in Settings →` button that calls existing `onOpenSettings`.

### Remove duplicate setup surfaces

Delete `SessionSetupPopover`, `isSessionSetupPresented`, and `onOpenSessionSetup`. Capture mode and language remain configurable in `RecordTabView.sessionSetupCard`.

## Phase 1 — Helpers

### Files

- Modify `Sources/CarelessWhisperApp/Views/Record/RecorderSharedContent.swift`

### Work

1. Add `ASRModelField: Equatable` near the existing recorder support types.
2. Add `RecorderViewSupport.asrModelField(for:settings:)` using the exact active-engine derivation from the brainstorm report:
   ```swift
   let parakeetOn = settings.enableExperimentalMultiEngine && settings.enableParakeetEnglishRoute
   let qwenOn = settings.enableExperimentalMultiEngine && settings.enableQwenMultilingualRoute
   ```
3. Return `.multiEngine` when both Parakeet and Qwen routes are enabled.
4. Return `.qwen`, `.parakeet`, or `.whisper` with options from the matching `AppViewModel` option helper and current value from the matching `SettingsStore` property.
5. Add `RecorderViewSupport.shortASREngineLabel(for:)` returning `Multi-engine`, `Qwen 3`, `Parakeet`, or `Whisper`.
6. Keep existing helpers such as `shortEngineStatus(for:)` unless they are proven unused by this change.

### Acceptance Criteria

- `RecorderSharedContent.swift` defines `ASRModelField` with cases for `whisper`, `parakeet`, `qwen`, and `multiEngine`.
- `asrModelField(for:settings:)` reads only existing `SettingsStore` flags and existing model option helpers.
- `shortASREngineLabel(for:)` returns the four labels specified in the brainstorm report.
- No new `SettingsStore` or `AppViewModel` properties are introduced.

## Phase 2 — Side-Rail Card

### Files

- Modify `Sources/CarelessWhisperApp/Views/Record/RecordTabView.swift`

### Work

1. Replace the existing hardcoded `modelField` inside `sessionSetupCard` with a `switch` over `RecorderViewSupport.asrModelField(for: viewModel, settings: settings)`.
2. For `.whisper(let options, _)`, render the existing `FormFieldGroup(label: "Whisper Model")` and bind the `Picker` to `$settings.asrModel`.
3. For `.parakeet(let options, _)`, render `FormFieldGroup(label: "Parakeet Model")` and bind the `Picker` to `$settings.parakeetModel`.
4. For `.qwen(let options, _)`, render `FormFieldGroup(label: "Qwen Model")` and bind the `Picker` to `$settings.qwenModel`.
5. For `.multiEngine`, render `FormFieldGroup(label: "ASR Engine")` with a `StatusBadge` labeled `Multi-engine` and a `Button("Manage in Settings →")` that calls `onOpenSettings?()`.
6. Preserve the existing capture and language fields in `sessionSetupCard`.

### Acceptance Criteria

- The side-rail card shows `Whisper Model` only in the `.whisper` branch.
- Parakeet mode writes to `settings.parakeetModel`, not `settings.asrModel`.
- Qwen mode writes to `settings.qwenModel`, not `settings.asrModel`.
- Multi-engine mode shows no single-engine model picker and exposes `Manage in Settings →`.
- Existing capture and language setup controls remain available in the side-rail card.

## Phase 3 — Toolbar Revamp

### Files

- Modify `Sources/CarelessWhisperApp/Views/MainContentView.swift`

### Work

1. Add a new `SessionHeader` SwiftUI component to replace `CompactMainToolbar`.
2. Give `SessionHeader` the dependencies needed by the approved design:
   - `@ObservedObject var viewModel: AppViewModel`
   - `@ObservedObject var settings: SettingsStore`
   - current status inputs already used by the toolbar/status badge
   - HUD toggle binding/callbacks already used by the current toolbar
   - existing `onOpenSettings: () -> Void` callback
3. Build the compact row in this order: `HamburgerMenu`, read-only `Text(settings.meetingTitle)`, status pill, engine pill `Menu`, HUD toggle.
4. Keep the wrapper height and spacing discipline from the existing toolbar, including `DesignTokens.toolbarHeight` and the existing compact vertical/horizontal padding pattern.
5. Implement the engine pill `Menu` label with `RecorderViewSupport.shortASREngineLabel(for: settings)`, `systemImage: "cpu"`, and the existing `toolbarMenuLabel(title:systemImage:)` helper.
6. Branch menu content on `RecorderViewSupport.asrModelField(for: viewModel, settings: settings)`.
7. For `.whisper`, `.parakeet`, and `.qwen`, render inline pickers bound to the matching settings property.
8. For `.multiEngine`, render a disabled `Button("Multi-engine")` plus `Button("Manage in Settings →") { onOpenSettings() }`.
9. Replace the `CompactMainToolbar` call site with `SessionHeader`.

### Acceptance Criteria

- `MainContentView.swift` renders `SessionHeader` instead of `CompactMainToolbar`.
- Header layout order is hamburger, read-only title, status pill, engine pill menu, HUD toggle.
- Header title uses `settings.meetingTitle`, truncates if needed, and is not editable in the toolbar.
- Engine pill label changes between `Whisper`, `Parakeet`, `Qwen 3`, and `Multi-engine` based on settings flags.
- Multi-engine menu has a disabled `Multi-engine` item and a `Manage in Settings →` action that calls `onOpenSettings`.
- Toolbar height remains based on `DesignTokens.toolbarHeight`.

## Phase 4 — Cleanup

### Files

- Modify `Sources/CarelessWhisperApp/Views/MainContentView.swift`

### Work

1. Delete the `SessionSetupPopover` struct.
2. Delete the `isSessionSetupPresented` state property.
3. Delete `onOpenSessionSetup` callback plumbing.
4. Delete the hardcoded `Text("CarelessWhisper")` toolbar title.
5. Delete the standalone `REC`/`Ready` toolbar badge from the old toolbar.
6. Delete separate `Capture` and `Language` menus from the toolbar.
7. Delete the standalone `Session` toolbar button.
8. Remove any now-unused private helpers or parameters that existed only for `CompactMainToolbar` or `SessionSetupPopover`.

### Acceptance Criteria

- `SessionSetupPopover` no longer exists in `MainContentView.swift`.
- `isSessionSetupPresented` no longer exists in `MainContentView.swift`.
- `onOpenSessionSetup` no longer exists in `MainContentView.swift`.
- The toolbar no longer contains hardcoded `CarelessWhisper`, standalone `REC`/`Ready`, `Capture`, `Language`, or `Session` controls.
- The app still exposes capture and language configuration through `RecordTabView.sessionSetupCard`.

## Phase 5 — Verification

### Files

- Verify `Sources/CarelessWhisperApp/Views/MainContentView.swift`
- Verify `Sources/CarelessWhisperApp/Views/Record/RecordTabView.swift`
- Verify `Sources/CarelessWhisperApp/Views/Record/RecorderSharedContent.swift`

### Work

1. Build the app with the repository's normal Swift build command.
2. Smoke test Whisper-only state:
   - `enableExperimentalMultiEngine = false`, or both routes disabled.
   - Header pill shows `Whisper`.
   - Side-rail model field shows `Whisper Model`.
   - Picker writes to `settings.asrModel`.
3. Smoke test Parakeet-only state:
   - `enableExperimentalMultiEngine = true`.
   - `enableParakeetEnglishRoute = true`.
   - `enableQwenMultilingualRoute = false`.
   - Header pill shows `Parakeet`.
   - Side-rail model field shows `Parakeet Model`.
   - Picker writes to `settings.parakeetModel`.
4. Smoke test Qwen-only state:
   - `enableExperimentalMultiEngine = true`.
   - `enableParakeetEnglishRoute = false`.
   - `enableQwenMultilingualRoute = true`.
   - Header pill shows `Qwen 3`.
   - Side-rail model field shows `Qwen Model`.
   - Picker writes to `settings.qwenModel`.
5. Smoke test Multi-engine state:
   - `enableExperimentalMultiEngine = true`.
   - `enableParakeetEnglishRoute = true`.
   - `enableQwenMultilingualRoute = true`.
   - Header pill shows `Multi-engine`.
   - Header menu shows disabled `Multi-engine` and `Manage in Settings →`.
   - Side-rail card shows `ASR Engine`, `Multi-engine`, and `Manage in Settings →`.
6. Run the negative grep required by the approved design:
   ```bash
   grep -r "SessionSetupPopover\|isSessionSetupPresented\|onOpenSessionSetup" Sources/
   ```
7. Run the second negative grep required by the approved design:
   ```bash
   grep -r "Whisper Model" Sources/CarelessWhisperApp/Views/
   ```
8. Confirm any `Whisper Model` match is inside the `.whisper` branch only.

### Acceptance Criteria

- The project builds successfully.
- All four engine states show the expected header pill and side-rail model UI.
- `grep -r "SessionSetupPopover\|isSessionSetupPresented\|onOpenSessionSetup" Sources/` returns no matches.
- `grep -r "Whisper Model" Sources/CarelessWhisperApp/Views/` returns no matches outside the `.whisper` branch.
- No implementation added new state to `SettingsStore` or `AppViewModel`.

## Risks and Mitigations

| Risk | Mitigation |
|---|---|
| Header menu and side-rail picker drift apart | Both use `RecorderViewSupport.asrModelField(for:settings:)`. |
| Multi-engine users expect an inline model picker | Show `Manage in Settings →` because full multi-engine configuration remains in Settings. |
| Toolbar becomes too wide on compact screens | Keep the title truncating and preserve existing toolbar height/padding. |
| `Whisper Model` string remains in stale popover code | Delete `SessionSetupPopover` before final negative grep. |
| Helper disagrees with router | Use the same `SettingsStore` flags documented in the approved brainstorm report. |

## Success Metrics and Validation

- The toolbar is reduced to one high-signal session header row.
- The engine label and model picker reflect the active engine without app restart.
- The side-rail card and header menu agree for Whisper-only, Parakeet-only, Qwen-only, and Multi-engine states.
- Removed popover identifiers have no remaining source matches.
- The plan remains faithful to `reports/brainstorm-2026-06-18-session-header-and-engine-picker.md` and introduces no new product requirements.

# Implementation Notes

- **Files changed:**
  - `Sources/CarelessWhisperApp/Views/Record/RecorderSharedContent.swift` — Added `ASRModelField` enum, `asrModelField(for:settings:)`, and `shortASREngineLabel(for:)` helpers.
  - `Sources/CarelessWhisperApp/Views/Record/RecordTabView.swift` — Replaced hardcoded `modelField` with a `switch` over `asrModelField`, binding each branch to the correct settings property.
  - `Sources/CarelessWhisperApp/Views/MainContentView.swift` — Added `SessionHeader`, deleted `CompactMainToolbar`, `SessionSetupPopover`, `isSessionSetupPresented`, and `onOpenSessionSetup` plumbing.
  - `Sources/CarelessWhisperApp/Views/Record/MiniRecorderView.swift` — Removed `onOpenSessionSetup` callback (popover is gone, gear button was the only caller).
  - `Sources/CarelessWhisperApp/Views/Record/MiniToolbar.swift` — Removed `onOpenSessionSetup` callback (same reason).
- **Build:** `swift build` succeeded with no errors.
- **Tests:** 18/18 passed.
- **Negative greps clean:** No remaining matches for `SessionSetupPopover`, `isSessionSetupPresented`, or `onOpenSessionSetup`; `Whisper Model` only appears inside the `.whisper` branch.
- **Import ordering in RecorderSharedContent:** `import Cocoa` then `import SwiftUI` — no functional impact.
