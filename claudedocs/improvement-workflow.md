# CarelessWhisper — Improvement Workflow

## Context
Follow-up from brainstorming session (2026-03-10). Four improvements identified, prioritized by complexity/impact ratio and dependency order.

## Session Date
2026-03-10

---

## Priority Order

| # | Feature | Complexity | Impact | Status |
|---|---------|-----------|--------|--------|
| 1 | Fix Mini View Auto-Scroll | 🟢 Low | 🔴 High | ⏳ Pending |
| 2 | Better Modal Close Mechanisms | 🟢 Low | 🟡 Medium | ⏳ Pending |
| 3 | SQLite Session History | 🔴 High | 🔴 High | ⏳ Pending |
| 4 | UpNote / Folder Export | 🟡 Medium | 🟡 Medium | ⏳ Pending |

**Rationale**: Quick wins first (1, 2), then the big core feature (3), then UpNote which benefits from history existing (4).

---

## Sprint Plan

### Sprint 1: Quick Wins (Tasks 1 + 2)

#### Task 1 — Fix Mini View Auto-Scroll
**Problem**: Transcript in mini view doesn't follow/auto-scroll to the latest chunk reliably.
**Current impl**: Geometry-based tracking with 96pt threshold in `MiniRecorderView.swift`.

| Step | Description | Files | Status |
|------|-------------|-------|--------|
| 1.1 | Diagnose scroll behavior — check if 96pt threshold is too small, geometry tracking stale, or timing issue | `MiniRecorderView.swift` | ⏳ |
| 1.2 | Add "↓ Scroll to bottom" floating button that appears when user scrolls away from bottom | `MiniRecorderView.swift` | ⏳ |
| 1.3 | Auto-resume scroll-following when user scrolls back near bottom | `MiniRecorderView.swift` | ⏳ |
| 1.4 | Test with live transcription — verify smooth behavior and no jank | — | ⏳ |

#### Task 2 — Better Modal Close Mechanisms
**Problem**: Modals only close via Escape key (macOS default). No visible close affordances.
**Current impl**: Popover (session setup) + Sheets (summary, settings, connect). No custom close buttons.

| Step | Description | Files | Status |
|------|-------------|-------|--------|
| 2.1 | Audit all modals — list which lack close affordances | `MainContentView.swift`, sheet views | ⏳ |
| 2.2 | Add ✕ close button to all sheet headers | Summary sheet, settings sheet, connect sheet | ⏳ |
| 2.3 | Add background overlay tap-to-dismiss for sheets | `MainContentView.swift` | ⏳ |
| 2.4 | Add `Cmd+W` keyboard shortcut to dismiss active modal | `MainContentView.swift` | ⏳ |
| 2.5 | Ensure consistent dismiss behavior across all modal types | All modal views | ⏳ |

---

### Sprint 2: SQLite Foundation (Task 3 — Schema + DB Layer)

#### Task 3 — SQLite Session History
**Problem**: App is completely ephemeral. All transcripts, summaries, speaker names lost on quit.
**Current impl**: `AppViewModel.segments` is in-memory only. Models are `Codable` but never persisted.

**Phase A: Database Foundation**

| Step | Description | Files | Status |
|------|-------------|-------|--------|
| 3.1 | Choose persistence: **GRDB** (lightweight, SQL control) vs **SwiftData** (Apple-native, less control) | `Package.swift` | ⏳ |
| 3.2 | Design schema | New: `Database/` folder | ⏳ |
| 3.3 | Implement `DatabaseManager` service — init, migrations, CRUD | New: `DatabaseManager.swift` | ⏳ |
| 3.4 | Wire save-on-finish: persist session + segments + summary when user taps "Finish" | `AppViewModel.swift` | ⏳ |

**Proposed Schema:**
```sql
sessions
├── id (UUID, PK)
├── title (TEXT)
├── date (DATETIME)
├── duration (REAL, seconds)
├── asr_model (TEXT)
├── language (TEXT)
├── created_at (DATETIME)

segments
├── id (UUID, PK)
├── session_id (UUID, FK → sessions)
├── speaker (TEXT, nullable)
├── text (TEXT)
├── start_time (REAL)
├── end_time (REAL)
├── order_index (INT)

summaries
├── id (UUID, PK)
├── session_id (UUID, FK → sessions)
├── content (TEXT)
├── format (TEXT — "markdown" | "plain")
├── created_at (DATETIME)
```

---

### Sprint 3: History UI (Task 3 cont.)

**Phase B: History Tab UI**

| Step | Description | Files | Status |
|------|-------------|-------|--------|
| 3.5 | Build History tab — list of past sessions, sorted by date, shows title + duration + date | New: `HistoryTabView.swift` | ⏳ |
| 3.6 | Build session detail view — full transcript + summary, read-only | New: `SessionDetailView.swift` | ⏳ |
| 3.7 | Add re-export from history — reuse existing Obsidian/Notion/Webhook connectors | `SessionDetailView.swift`, connectors | ⏳ |
| 3.8 | Add search across past transcripts (full-text search) | `HistoryTabView.swift`, `DatabaseManager.swift` | ⏳ |
| 3.9 | Add delete session + swipe-to-delete in list | `HistoryTabView.swift` | ⏳ |

---

### Sprint 4: UpNote / Folder Export (Task 4)

#### Task 4 — UpNote Connection via Folder Export
**Problem**: UpNote has no public API. Workaround: export markdown to a watched folder.
**Approach**: Generic "Export to Folder" connector that writes `.md` files. UpNote can import these.

| Step | Description | Files | Status |
|------|-------------|-------|--------|
| 4.1 | Research UpNote markdown import capabilities and formatting expectations | — | ⏳ |
| 4.2 | Implement `FolderConnector` — writes formatted `.md` to user-specified directory | New: `FolderConnector.swift` | ⏳ |
| 4.3 | Format markdown with front-matter (title, date, tags) for UpNote compatibility | `FolderConnector.swift` | ⏳ |
| 4.4 | Add Folder Export toggle + path picker to Connect tab | `ConnectTabView.swift`, `SettingsStore.swift` | ⏳ |
| 4.5 | Enable re-export from history to folder (depends on Sprint 3) | `SessionDetailView.swift` | ⏳ |

---

## Dependencies

```
Task 1 (auto-scroll) ──→ independent
Task 2 (modal close) ──→ independent
Task 3 (SQLite) ────────→ independent (but biggest)
Task 4 (UpNote) ────────→ depends on Task 3 for re-export from history
                         └─ basic connector is independent
```

---

## Open Questions (To Resolve During Implementation)

1. **SQLite library**: GRDB vs SwiftData? (Lean GRDB for control + lightweight)
2. **Audio storage**: Should we save raw audio alongside transcripts? (Storage concern)
3. **UpNote format**: Does UpNote prefer specific markdown frontmatter or folder structure?
4. **Auto-scroll**: Is the bug a threshold issue or a geometry tracking timing issue?
5. **Modal close**: Should Cmd+W close the modal or the entire window?

---

## Key Files Reference

```
Sources/CarelessWhisperApp/
├── Views/Mini/MiniRecorderView.swift     → Task 1 (auto-scroll)
├── Views/MainContentView.swift           → Task 2 (modals)
├── Views/Record/RecorderSharedContent.swift → Task 1 (transcript display)
├── AppViewModel.swift                    → Task 3 (save-on-finish)
├── SettingsStore.swift                   → Task 4 (export settings)
└── Theme/DesignTokens.swift              → All tasks (styling)

Sources/Connectors/
├── TranscriptConnector.swift             → Task 4 (protocol)
├── ObsidianConnector.swift               → Task 4 (reference)
└── (new) FolderConnector.swift           → Task 4

Sources/Core/Models.swift                 → Task 3 (Codable models)

(new) Sources/Database/
├── DatabaseManager.swift                 → Task 3
├── SessionRecord.swift                   → Task 3
└── Migrations.swift                      → Task 3
```
