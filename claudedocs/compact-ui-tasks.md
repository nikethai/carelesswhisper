# CarelessWhisper Compact UI - Superseded

## Overview
This compact-shell plan has been superseded by the mini-recorder workflow in `claudedocs/mini-mode-workflow.md`.
The app now defaults to a 600x700 Voice Memos-style mini recorder, while the previous compact/full workspace remains available as the secondary "Full View" mode.

## Current Compact Contract

```
┌─────────────────────────────────────┐
│ ≡ CarelessWhisper [REC] [Mic] [EN] │  <- 50pt toolbar
├─────────────────────────────────────┤
│                                     │
│         Live Transcript             │  <- primary workspace
│                                     │
├─────────────────────────────────────┤
│  Summary / speaker labels           │  <- collapsible
├─────────────────────────────────────┤
│ Record  History  Connect  Settings  │  <- 56pt bottom bar
└─────────────────────────────────────┘
```

## Completed Work
- The legacy compact shell remains implemented for `Full View`.
- `CompactTabBar`, `RecordTabView`, `SettingsTabView`, and `ConnectTabView` still back the full workspace.
- Shared transcript and summary rendering now supports both the legacy workspace and mini recorder.

## Remaining Tasks

### Task 1: Treat this document as archival
**Status**: Completed
**Description**: Use `claudedocs/mini-mode-workflow.md` as the active implementation plan for recorder-shell changes.

### Task 2: Verify Full View regression surface
**Status**: Pending
**Description**: Manually validate that switching from mini mode back into the legacy full workspace still preserves the compact/full record surfaces, sheets, and tab bar behavior.

### Task 3: Implement session history
**Status**: Deferred
**Description**: Replace the `History` placeholder only after persisted sessions and retrieval UX are defined.

## Files In Scope

| File | Role |
|------|------|
| `claudedocs/mini-mode-workflow.md` | Active workflow for the new default mini recorder |
| `Sources/CarelessWhisperApp/Theme/DesignTokens.swift` | Shared sizing for mini and full shells |
| `Sources/CarelessWhisperApp/Views/MainContentView.swift` | Mini/full mode switching, sheet routing, deferred History messaging |
| `Sources/CarelessWhisperApp/Views/Record/RecordTabView.swift` | Legacy full workspace and shared recorder content |
| `Sources/CarelessWhisperApp/Views/TabBar/AppTab.swift` | Compact destination availability |
| `Sources/CarelessWhisperApp/Views/TabBar/CompactTabBar.swift` | Full View bottom navigation behavior |

## Verification Checklist
- `swift test` passes.
- Mini mode launches at 600x700 and remains the default shell.
- Full View still renders correctly after switching modes.
- Recording controls remain usable while transcript updates stream in.
- `Connect` and `Settings` sheets present and dismiss without breaking the recorder state.
- `History` is visibly deferred rather than implied to be fully implemented.
