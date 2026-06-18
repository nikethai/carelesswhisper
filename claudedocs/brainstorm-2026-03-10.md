# CarelessWhisper — Brainstorm Notes (2026-03-10)

## Session Summary
Interactive brainstorming session exploring 4 improvement areas for the CarelessWhisper macOS transcription app.

---

## Ideas Discussed

### 1. Mini View Auto-Scroll Issue
**User concern**: Transcript in mini view not following/auto-scrolling to the latest chunk.

**Current state**:
- `MiniRecorderView.swift` has geometry-based scroll tracking
- Uses `GeometryReader` to track viewport bottom vs content bottom
- 96pt threshold — only auto-scrolls if user is within 96pt of bottom
- 0.2s easeOut animation, uses `ScrollViewReader` with hidden anchor

**Possible fixes explored**:
- Increase the 96pt threshold
- Add a floating "↓ snap to bottom" button (like chat apps)
- More aggressive always-follow mode
- Debug whether it's a threshold issue or stale geometry tracking

---

### 2. SQLite History
**User concern**: Time to implement session history. Suggested SQLite.

**Current state**:
- App is **completely ephemeral** — nothing survives quit
- `AppViewModel.segments` is in-memory `[TranscriptSegment]`
- Models are `Codable` but never written to disk
- Only `UserDefaults` (settings) and `Keychain` (secrets) are persisted

**Discussion points**:
- What to save: transcript segments, summaries, speaker names, session metadata
- Browsing: History tab (already exists as placeholder in `AppTab` enum)
- Re-export: Allow exporting old sessions to Obsidian/Notion/Webhook after the fact
- Library: GRDB (lightweight SQL control) vs SwiftData (Apple-native)
- Scale: Dozens to thousands of sessions — SQLite handles both

---

### 3. UpNote Connection
**User concern**: Can we connect to UpNote?

**Current state**:
- 3 existing connectors: Obsidian (markdown files), Notion (API), Webhook (POST)
- All follow `TranscriptConnector` protocol

**Challenge**: UpNote has **no public API**.

**Workarounds explored**:
- UpNote supports importing markdown files → write `.md` to watched folder
- UpNote can import Evernote `.enex` format
- Generic "Export to Folder" connector benefits all local-first note apps
- Could also do "copy formatted markdown to clipboard" as quick bridge

**Decision**: Build a `FolderConnector` that writes markdown to user-specified directory.

---

### 4. Modal Close Mechanisms
**User concern**: Modals need more ways to close instead of just Escape.

**Current state**:
- **Popover** (session setup): dismisses on click-outside or Escape
- **Summary sheet**: has "Done" button + Escape
- **Settings/Connect sheets**: X button + Escape
- No custom Escape handling — all macOS defaults

**Improvements discussed**:
- ✕ close button in corner (for all sheets)
- Click-outside-to-dismiss (for sheets, not just popovers)
- Cmd+W keyboard shortcut
- Consistent behavior across all modal types

---

## Outcome
→ Created implementation workflow: `claudedocs/improvement-workflow.md`
→ 4-sprint plan with 20 concrete sub-tasks
→ Saved to memory bank for cross-session persistence
