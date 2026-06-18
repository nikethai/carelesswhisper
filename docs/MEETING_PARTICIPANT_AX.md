# Meeting Participant Accessibility (AX) Scraping Guide

This document specifies the architecture, setup requirements, and scraping algorithms for extracting meeting participant rosters from active web meetings using the macOS Accessibility (AX) API in CarelessWhisper.

---

## 1. Introduction & Purpose

CarelessWhisper uses a **3-layer speaker identification strategy** to deliver clean post-meeting transcripts with speaker names, without relying on proprietary online transcription APIs:

1. **Layer 1 (Audio Separation)**: Capture microphone input (host) and system audio (remote participants) on separate tracks.
2. **Layer 2 (Diarization & Embeddings)**: Segment the system audio track into individual speakers using a local diarization client (e.g., pyannote / TitaNet via a remote CrispASR worker).
3. **Layer 3 (Roster Discovery)**: Scrape the display names of other meeting participants from the web browser UI (Google Chrome or Safari) using the macOS Accessibility API.

The accessibility scraping engine serves as the **Roster Discovery** layer. It queries the UI element tree representing active Google Meet or Microsoft Teams browser windows, extracts candidate text values, filters out user interface controls, and aggregates a clean deduplicated participant roster.

```
                  +----------------------------------+
                  |    Google Meet / MS Teams Call   |
                  +-----------------+----------------+
                                    |
            +-----------------------+-----------------------+
            |                                               |
  +---------v----------+                          +---------v----------+
  |    Audio Capture   |                          |    macOS AX API    |
  +---------+----------+                          +---------+----------+
            |                                               |
  +---------v----------+                          +---------v----------+
  |  CrispASR Engine   |                          | ParticipantReader   |
  |  (Diarization)     |                          +---------+----------+
  +---------+----------+                                    |
            | (spk_1, spk_2)                      +---------v----------+
            |                                     |    Roster Names    |
            |                                     |  ["Alice", "Bob"]  |
            |                                     +---------+----------+
            |                                               |
            +-----------------------+-----------------------+
                                    |
                                    v
                       +------------+------------+
                       | Post-Meeting Reconciler |
                       +------------+------------+
                                    |
                                    v
                        Final Labeled Transcript
                      "Alice: Hello! Bob: Hi..."
```

---

## 2. macOS Accessibility Permissions Setup

Evaluating the macOS window tree via System Accessibility requires explicit runtime permission. 

### API Validation Check
CarelessWhisper checks for accessibility permissions at startup and pre-recording using the native Apple API:

```swift
let isTrusted = AXIsProcessTrusted()
```

If it returns `false`, CarelessWhisper does not fail silently. Instead, the UI displays a warning banner instructing the user to grant permission.

### User Authorization Workflow
To grant CarelessWhisper the necessary sandbox override permissions under macOS:

1. Open **System Settings**.
2. Navigate to **Privacy & Security** > **Accessibility**.
3. Locate **CarelessWhisper** (or your Terminal app if executing in local development mode without an app bundle) and toggle the switch to the **on/active** state.
4. If the application is not listed, click the **+** (Add) button, locate CarelessWhisper in `/Applications`, and add it manually.
5. Relaunch CarelessWhisper for the permissions to take effect.

---

## 3. Architecture & Component Map

The accessibility package is structured to separate macOS UI-bound calls (which are synchronous and must be off-thread) from the pure name parsing and filtering logic. This enables high-velocity layout unit tests without requiring a real browser or macOS Accessibility Server context.

```
       +---------------------------------------------+
       |                  macOS AX                   |
       |  (AXUIElement, AXIsProcessTrusted, AppKit)  |
       +----------------------+----------------------+
                              | (Read UI)
                              v
       +----------------------+----------------------+
       |                AXHelper                     |
       |   (Resolves browser window, snapshots)      |
       +----------------------+----------------------+
                              | (Map to Value Type)
                              v
       +----------------------+----------------------+
       |                AXElement                    |
       |  (Sendable snapshot tree, BFS queries)      |
       +----------------------+----------------------+
                              | (Parse nodes)
                              v
       +----------------------+----------------------+
       |          AXParticipantReaderImpl            |
       |   (Coordinates lookup/extractor pipeline)   |
       +-----------+---------------------+-----------+
                   |                     |
     +-------------v-------------+ +-----v---------------------+
     | GoogleMeetParticipantReader| | TeamsParticipantReader     |
     | (Extracts via Call section) | | (Extracts via People panel) |
     +-------------+-------------+ +-----+---------------------+
                   |                     |
                   +----------+----------+
                              | (Apply filters)
                              v
       +----------------------+----------------------+
       |              AXNameFilter                   |
       |  (Trims, dedups, drops non-person strings)  |
       +----------------------+----------------------+
                              |
                              v
                      [AXParticipant]
```

### Component Definitions

1. **`AXElement`** (`Sources/Core/AXElement.swift`):
   A lightweight, immutable, and `Sendable` representation of an accessibility node. Since the native `AXUIElement` is thread-unsafe and Main-Thread bound, CarelessWhisper captures a tree subset into `AXElement` instances, allowing thread-safe traversal and test mocking.
   * `role: String`: AX role identifier (e.g., `AXGroup`, `AXStaticText`, `AXWindow`).
   * `title: String?`: Optional title attribute.
   * `value: String?`: String contents (typically containing the text elements).
   * `children: [AXElement]`: Array of direct child nodes.
   * `firstChild(withRole:)`: Helper traversing the hierarchy via Breadth-First Search (BFS).
   * `allStaticTextValues()`: Helper recursively aggregating non-empty text strings.

2. **`AXParticipant`** (`Sources/Core/AXParticipantReader.swift`):
   Represents a detected speaker mapping.
   * `name: String`: The formatted and filtered display name.
   * `isMuted: Bool?`: Microphone condition if exposed in the node state.
   * `hasVideo: Bool?`: Camera condition if exposed in the node state.
   * `isSpeaking: Bool?`: Speaking highlights state.

3. **`AXParticipantReader`** (`Sources/Core/AXParticipantReader.swift`):
   Interface defining accessibility-driven speaker scraping routines:
   ```swift
   public protocol AXParticipantReader: Sendable {
       func readParticipants() async throws -> [AXParticipant]
   }
   ```

4. **`AXParticipantReaderImpl`** (`Sources/CarelessWhisperApp/MeetingDetection/AXParticipantReader.swift`):
   A convenience base that handles live window search and snapshot capturing, delegating the parsing from the static `AXElement` node tree to browser-specific extractor closures.

5. **`AXHelper`** (`Sources/CarelessWhisperApp/MeetingDetection/AXHelper.swift`):
   System-bound utilities that locate target web browsers (Chrome/Safari) using bundle IDs (`com.google.Chrome` and `com.apple.Safari`), search window descriptions, and capture trees up to a maximum depth limits (typically depth 10–15).

---

## 4. Scraping Strategies by Application

Because Microsoft Teams and Google Meet compile their web portals differently, CarelessWhisper executes custom extraction strategies for each target platform.

### Microsoft Teams Web Session
* **Identified By**: Checking if window titles contain `"Microsoft Teams"`.
* **Snapshot Depth**: Traverses up to `maxSnapshotDepth = 10`.
* **Primary Target Layout (Group Extraction)**:
  Teams wraps active call participant lists inside specific group elements. The parser searches for descendants with role `AXGroup` whose immediate headers or labels match headings such as:
  * `"People"`
  * `"Participants"`
  * `"Meeting participants"`
  * `"People in this call"`
  * `"In this call"`
  
  When a matching group is located, it scrapes all nested `AXStaticText` values.
* **Secondary Target Layout (Text Traversal Fallback)**:
  If no explicit participant group is matching, the reader collects all `AXStaticText` values present in the window snapshot and submits them to `AXNameFilter` to filter out browser UI labels.

### Google Meet Web Session
* **Identified By**: Checking if window titles contain `"Meet"`.
* **Snapshot Depth**: Traverses up to `maxSnapshotDepth = 12`.
* **Primary Target Layout (Section Extraction)**:
  Google Meet displays the participants inside the sidebar area. The parser checks descendants of role `AXGroup` for headers or text fields matching:
  * `"In call"`
  * `"[Number] in call"` (e.g. `"3 in call"`, parsed via `isCallHeading(_:)`).
  
  If the container is found, its descendants' static text values are aggregated.
* **Secondary Target Layout (Fallback)**:
  If the sidebar panel is closed or cannot be matched, it falls back to parsing all window texts and filtering them aggressively.
* **No Extension Requirement**:
  CarelessWhisper parses native browser DOM layout representations mapped by accessibility bridges, meaning **no custom browser extension is required** for Google Meet. However, users must keep the "People/Participants" panel opened in Google Meet to guarantee complete roster scraping.

---

## 5. Name Normalization & Filtering Rules (`AXNameFilter`)

To prevent interface labels (such as "Chat", "Mute", and "End Call") from polluting the speaker directory, CarelessWhisper applies strict rules via `AXNameFilter.isLikelyPersonName(_:)`:

1. **Sanitize Whitespace**: The candidate string is trimmed of leading and trailing spaces.
2. **Remove Multi-line Elements**: Any candidate string containing newline (`\n`), carriage return (`\r`), or tab (`\t`) characters is rejected (prevents swallowing full blocks of text).
3. **Pliaubility Range**: Max characters are capped at `maxNameLength = 120`. Length 0 indicates rejection.
4. **URL Rejection**: Rejects any candidate containing `://`, `www.`, or path forward slashes (`/`).
5. **Digit & Punctuation Filter**: To prevent mathematical values or interface numbers from slipping through, the string must contain at least 50% alphabet letters:
   $$\text{letterCount} \times 2 \geq \text{candidate.count}$$
6. **Exclusion List**: The label is rejected case-insensitively if it matches any known buttons or indicators:
   ```swift
   "Chat", "Chat with everyone", "Choose a layout", "End call", "Hang up", 
   "Leave", "Leave call", "Meeting chat", "More options", "People", 
   "Raise hand", "Reactions", "Share Screen", "Share content", "Show participants", 
   "Start recording", "Stop sharing", "Together Mode", "Toggle mute", 
   "Turn off camera", "Turn on camera", "View participants", "You", "Your name",
   "Activities", "Breakout rooms", "Captions", "Host controls", 
   "In call messages", "Meeting details", "Meeting tools", "Notifications", "Whiteboard"
   ```
7. **Deduplication**: Filters duplicate names case-insensitively, preserving the casing of the first encountered participant.

---

## 6. Speaker Attribution and Post-Meeting Reconciliation

To avoid false identifications or race conditions under live streaming, CarelessWhisper distinguishes between **provisional live labels** and **reconciled names**:

### Live Streaming Mode
Live ASR captions generated during meeting recording use structural audio source metadata rather than speculative AX order positioning:
* **Microphone channel (your system)**: Labeled as `You` (or configured Host Name).
* **System audio channel**: Segmented via remote speaker turns and labeled as `Speaker 1`, `Speaker 2`, etc.
* **AX Roster State**: The list of scraped participants is displayed in a side roster panel as "Active Meeting Participants" but is **not** assigned automatically to active voice segments during tracking.

### Post-Meeting Mode
Once the session is ended and the full audio is compiled:
1. CarelessWhisper performs a backend diarization sequence on the system audio capture.
2. Distinct speaker clusters are mapped to stable vocal embeddings.
3. The user can view the list of vocal clusters alongside the AX-scraped name list and perform an explicit reconciliation mapping (e.g. mapping `Speaker 1` to `Alice Johnson`).
4. These mappings are stored in the local SQLite speaker history, ensuring future meetings automatically recognize participants based on voice profile matches.

---

## 7. Verification & Testing

The AX scraping subsystem is fully test-validated without depending on live macOS security settings.

### Run Unit Tests
To run the participant scraping test assertions, run:
```bash
swift test --filter CoreTests
```

### Coverage Scope
* `AXParticipantReaderTests.swift`: Validates the filtering boundaries of `AXNameFilter` including URL blocks, multi-line blocks, digit proportions, exclusion tags, and diacritic handling.
* `TeamsParticipantReaderTests.swift`: Validates group parser rules against mocked snapshot structures simulating active Microsoft Teams sessions (including toolbar filters and title fallbacks).
* `GoogleMeetParticipantReaderTests.swift`: Validates the Meet layout scraper against simulated snapshots containing call headings (e.g., `"3 in call"`) and standard layout containers.
