# CarelessWhisper Mini Mode — Implementation Workflow

## Summary

Strip the default experience to a Voice Memos-style minimal recorder (600×700).
The transcript fills the window, a single record button lives at the bottom,
and everything else (settings, connect, signal, session setup) is accessible
from toolbar menus. The current full layout is preserved as a secondary
"Full View" mode accessible from the hamburger menu.

## Target Layout

```
┌────────────────────────────────────┐  600×700
│ ☰  CarelessWhisper     ● REC   ⚙ │  ← 36px toolbar
├────────────────────────────────────┤
│                                    │
│  [Speaker 1] So the idea is we     │
│  could integrate the two systems   │
│  and have them communicate via...  │
│                                    │
│  [Speaker 2] Right, and that would │
│  let us avoid the manual step      │
│  entirely. I think the timeline—   │
│                                    │
│  (transcript fills remaining       │
│   space, auto-scrolls)             │
│                                    │
├────────────────────────────────────┤
│  ⏺ Start Recording    Finish | ⋯ │  ← 44px control bar
└────────────────────────────────────┘

☰ menu → Settings, Connect, Full View
⚙ → Session setup popover (model, language, capture)
⋯ → Clear, signal info
```

## Decision Log

| Decision                 | Choice                              |
|--------------------------|-------------------------------------|
| Default window size      | 600×700                             |
| Default layout mode      | Mini recorder                       |
| Tab bar                  | Removed in mini mode                |
| Hero panels              | Removed in mini mode                |
| Side rail                | Removed in mini mode                |
| Full view                | Preserved, accessible from ☰ menu  |
| Session setup            | Existing popover, wired to ⚙       |
| Settings / Connect       | Open as sheets from ☰ menu         |
| Reference app            | macOS Voice Memos                   |

---

## Phase 1: Foundation — Design Tokens & Layout Mode

> Lay the groundwork: new tokens, new layout mode case, window size change.

### Task 1.1 — Add `.mini` layout mode
**File**: `Sources/CarelessWhisperApp/Views/LayoutMode.swift`
**Work**:
- Add `case mini` to `LayoutMode` enum
- Change `LayoutModeKey.defaultValue` to `.mini`
- Update doc comments

**Acceptance**: `LayoutMode.mini` compiles, environment default is `.mini`.

### Task 1.2 — Add mini-mode design tokens
**File**: `Sources/CarelessWhisperApp/Theme/DesignTokens.swift`
**Work**:
- Add `miniToolbarHeight: CGFloat = 36`
- Add `miniControlBarHeight: CGFloat = 44`
- Add `miniPadding: CGFloat = 10`
- Add `miniDefaultWidth: CGFloat = 600`
- Add `miniDefaultHeight: CGFloat = 700`

**Acceptance**: New tokens accessible from any view.

### Task 1.3 — Update default window size
**File**: `Sources/CarelessWhisperApp/AppMain.swift`
**Work**:
- Change `.defaultSize(width: 1180, height: 880)` → `.defaultSize(width: 600, height: 700)`
- Use the new `DesignTokens.miniDefaultWidth` / `miniDefaultHeight` constants

**Acceptance**: App launches at 600×700.

---

## Phase 2: Mini Recorder View

> Build the core mini-mode experience: thin toolbar, transcript area, minimal control bar.

### Task 2.1 — Create MiniToolbar
**File**: `Sources/CarelessWhisperApp/Views/Mini/MiniToolbar.swift` (new)
**Work**:
- 36px height toolbar with:
  - Left: ☰ hamburger button (triggers menu/sheet)
  - Center: "CarelessWhisper" title (14pt, semibold)
  - Right: recording status dot (● red when recording, green when ready)
  - Right: ⚙ gear button (triggers session setup popover)
- Use `DesignTokens.miniToolbarHeight`
- Bottom 1px divider

**Acceptance**: Toolbar renders at 36px, buttons fire actions, status dot reflects recording state.

### Task 2.2 — Create MiniControlBar
**File**: `Sources/CarelessWhisperApp/Views/Mini/MiniControlBar.swift` (new)
**Work**:
- 44px height control bar with:
  - Primary: ⏺ Start/Stop Recording button (fills available width)
  - Secondary: "Finish" button (compact, secondary style)
  - Tertiary: ⋯ overflow menu button → Clear Session, signal level text
- Top 1px divider
- Use `DesignTokens.miniControlBarHeight`
- Disable Finish when recording or no segments
- Disable Clear when recording or finalizing

**Acceptance**: Controls work identically to current compact control bar, just in tighter layout.

### Task 2.3 — Create MiniRecorderView
**File**: `Sources/CarelessWhisperApp/Views/Mini/MiniRecorderView.swift` (new)
**Work**:
- VStack(spacing: 0):
  1. MiniToolbar
  2. ScrollView with transcript content (fills remaining space)
  3. MiniControlBar
- Transcript area:
  - Reuse existing `transcriptContent()` logic from RecordTabView
  - Auto-scroll to bottom on new content
  - Full bleed — no card wrapper, just text on `backgroundLight`
  - Light padding (10px horizontal, 8px vertical)
- Empty state when no transcript (centered icon + "Start recording to begin")
- Wire `viewModel` and `settings` through

**Acceptance**: Mini recorder shows transcript filling the window between toolbar and control bar. Recording works.

### Task 2.4 — Extract shared transcript/summary helpers
**File**: `Sources/CarelessWhisperApp/Views/Record/RecordTabView.swift`
**Work**:
- Move `transcriptContent(minHeight:)` and `summaryContent(minHeight:)` to a shared location
  (either a file-private extension or a new `TranscriptHelpers.swift`)
- Both MiniRecorderView and RecordTabView should reference the same code
- Move `signalLevel`, `signalValueText`, `shortStatus`, helper computed properties if needed

**Acceptance**: No duplicated transcript rendering logic between mini and full views.

---

## Phase 3: Navigation — Hamburger Menu & Sheet Routing

> Replace the tab bar with a hamburger menu in mini mode.

### Task 3.1 — Create HamburgerMenu
**File**: `Sources/CarelessWhisperApp/Views/Mini/HamburgerMenu.swift` (new)
**Work**:
- Menu or popover triggered by ☰ button in MiniToolbar
- Items:
  - "Settings" (gearshape icon) → opens Settings sheet
  - "Connect" (link icon) → opens Connect sheet
  - Divider
  - "Full View" (rectangle.expand.vertical icon) → switches to full layout
- Each item fires a callback/action

**Acceptance**: Menu items present corresponding sheets. "Full View" switches layout.

### Task 3.2 — Wire MainContentView for mini/full switching
**File**: `Sources/CarelessWhisperApp/Views/MainContentView.swift`
**Work**:
- Add `@State private var appViewMode: AppViewMode = .mini` (or `@AppStorage` to persist preference)
- Add `enum AppViewMode { case mini, full }` (can live in LayoutMode.swift)
- When `.mini`: show `MiniRecorderView` (no tab bar, no hero panels)
- When `.full`: show current VStack layout (toolbar + RecordTabView + CompactTabBar)
- "Full View" from hamburger menu sets `appViewMode = .full` and resizes window
- Add a way to return to mini mode from full view (toolbar button or menu item)
- Sheet presentation for Settings/Connect reuses existing `sheetContent(for:)` logic

**Acceptance**: User can toggle between mini and full views. State persists across launches if using @AppStorage.

### Task 3.3 — Hide CompactTabBar in mini mode
**File**: `Sources/CarelessWhisperApp/Views/MainContentView.swift`
**Work**:
- CompactTabBar only renders when `appViewMode == .full`
- No other changes to CompactTabBar itself — it stays intact for full view

**Acceptance**: Tab bar invisible in mini mode, visible in full view.

---

## Phase 4: Window Management

> Handle window resizing between mini and full modes.

### Task 4.1 — Programmatic window resize on mode switch
**File**: `Sources/CarelessWhisperApp/Views/MainContentView.swift` (or a helper)
**Work**:
- When switching to `.full`: resize window to 1180×880 (or let it expand)
- When switching to `.mini`: resize window to 600×700
- Use `NSWindow` API on macOS:
  ```swift
  if let window = NSApplication.shared.keyWindow {
      let newSize = NSSize(width: 600, height: 700)
      window.setContentSize(newSize)
  }
  ```
- Consider animating the transition
- Set appropriate `minSize` for each mode

**Acceptance**: Window smoothly resizes when switching modes. Minimum size prevents broken layouts.

---

## Phase 5: Polish & Refinements

> Small UX details that make the mini mode feel native.

### Task 5.1 — Auto-scroll transcript
**File**: `Sources/CarelessWhisperApp/Views/Mini/MiniRecorderView.swift`
**Work**:
- Use `ScrollViewReader` + `.onChange(of: viewModel.segments.count)` to scroll to bottom
- Add an anchor ID at the bottom of transcript content
- Only auto-scroll if user is already near the bottom (don't override manual scroll position)

**Acceptance**: New transcript segments scroll into view automatically during recording.

### Task 5.2 — Recording status polish
**File**: `Sources/CarelessWhisperApp/Views/Mini/MiniToolbar.swift`
**Work**:
- Animated pulsing red dot when recording
- Subtle color tint on toolbar background when recording (very faint red)
- Status text changes: "Ready" → "REC 0:42" (with elapsed time)

**Acceptance**: Recording state is immediately obvious at a glance.

### Task 5.3 — Keyboard shortcuts
**File**: `Sources/CarelessWhisperApp/Views/Mini/MiniRecorderView.swift`
**Work**:
- `Cmd+R` → toggle recording
- `Cmd+Shift+F` → finish meeting
- `Cmd+,` → open settings (macOS standard)
- `Cmd+Shift+V` → switch to full view
- Use `.keyboardShortcut()` modifier

**Acceptance**: All shortcuts work and don't conflict with system shortcuts.

### Task 5.4 — Inline signal indicator (optional)
**File**: `Sources/CarelessWhisperApp/Views/Mini/MiniToolbar.swift`
**Work**:
- Thin 2px bar under the toolbar divider showing signal level
- Only visible when recording
- Color: green (good signal) → yellow → red (clipping)
- Uses existing `signalLevel` computed property

**Acceptance**: Users can glance at signal health without opening any menu.

---

## Phase 6: Cleanup & Verification

> Remove dead paths, verify both modes, update docs.

### Task 6.1 — Audit unused code
**Files**: All view files
**Work**:
- Verify `regularBody` in RecordTabView is still reachable (it is — used in full view)
- Remove any dead imports or unused properties
- Ensure no orphaned layout branches

**Acceptance**: No compiler warnings, no dead code.

### Task 6.2 — Update task documentation
**File**: `claudedocs/compact-ui-tasks.md`
**Work**:
- Mark previous compact tasks as superseded by mini-mode
- Cross-reference this workflow document

**Acceptance**: Documentation reflects current state.

### Task 6.3 — Verification checklist
**Manual testing**:
- [ ] App launches at 600×700 in mini mode
- [ ] Transcript fills space between toolbar and control bar
- [ ] Start/Stop recording works from mini control bar
- [ ] Finish meeting generates summary (shown where? — in a sheet or popover)
- [ ] ☰ menu opens with Settings, Connect, Full View options
- [ ] Settings opens as sheet from ☰ menu
- [ ] Connect opens as sheet from ☰ menu
- [ ] "Full View" switches to 1180×880 with current full layout
- [ ] Can return from full view to mini mode
- [ ] ⚙ opens session setup popover
- [ ] ⋯ overflow menu shows Clear and signal info
- [ ] Auto-scroll works during live recording
- [ ] Keyboard shortcuts work
- [ ] `swift build` succeeds
- [ ] `swift test` passes
- [ ] No visual glitches at 600×700 minimum size

---

## File Map

| File | Action | Phase |
|------|--------|-------|
| `Views/LayoutMode.swift` | Edit — add `.mini` case | 1 |
| `Theme/DesignTokens.swift` | Edit — add mini tokens | 1 |
| `AppMain.swift` | Edit — default 600×700 | 1 |
| `Views/Mini/MiniToolbar.swift` | **New** | 2 |
| `Views/Mini/MiniControlBar.swift` | **New** | 2 |
| `Views/Mini/MiniRecorderView.swift` | **New** | 2 |
| `Views/Record/RecordTabView.swift` | Edit — extract shared helpers | 2 |
| `Views/Mini/HamburgerMenu.swift` | **New** | 3 |
| `Views/MainContentView.swift` | Edit — mode switching, hide tabs | 3 |
| `Views/TabBar/CompactTabBar.swift` | Unchanged (hidden in mini) | 3 |

## Dependency Graph

```
Phase 1 (Foundation)
  ├─ 1.1 LayoutMode
  ├─ 1.2 DesignTokens
  └─ 1.3 Window size
        │
Phase 2 (Mini Recorder)  ← depends on Phase 1
  ├─ 2.1 MiniToolbar
  ├─ 2.2 MiniControlBar
  ├─ 2.3 MiniRecorderView  ← depends on 2.1, 2.2
  └─ 2.4 Extract helpers   ← parallel with 2.1-2.2
        │
Phase 3 (Navigation)  ← depends on Phase 2
  ├─ 3.1 HamburgerMenu
  ├─ 3.2 MainContentView wiring  ← depends on 3.1
  └─ 3.3 Hide tab bar  ← depends on 3.2
        │
Phase 4 (Window Mgmt)  ← parallel with Phase 3
  └─ 4.1 Programmatic resize
        │
Phase 5 (Polish)  ← depends on Phase 2
  ├─ 5.1 Auto-scroll
  ├─ 5.2 Recording status
  ├─ 5.3 Keyboard shortcuts
  └─ 5.4 Signal indicator
        │
Phase 6 (Cleanup)  ← depends on everything
  ├─ 6.1 Audit
  ├─ 6.2 Docs
  └─ 6.3 Verification
```

## Estimated Scope

- **New files**: 4 (MiniToolbar, MiniControlBar, MiniRecorderView, HamburgerMenu)
- **Edited files**: 4 (LayoutMode, DesignTokens, AppMain, MainContentView, RecordTabView)
- **Deleted files**: 0 (everything preserved for full view)
- **Risk**: Low — additive change, existing code preserved behind mode switch
