# Research Report: macOS Native Design System vs Material Design 3

**Date:** 2026-05-30  
**Objective:** Compare macOS HIG native patterns against M3 to determine best fit for CarelessWhisper

---

## Executive Summary

macOS HIG defines a **native design language** built around SF Pro typography, semantic system colors, vibrancy materials, and platform conventions (window chrome, native controls). Unlike M3's bold surface tints and structured color roles, macOS prioritizes **subtlety, legibility, and system integration**.

**Key finding:** For a productivity app like CarelessWhisper (transcription, meeting notes), **macOS native patterns are the better fit**. M3's playful surface tints work for consumer apps with colorful content (Gmail labels, Calendar events), but your app is text-heavy with waveforms and timestamps. Native macOS design provides:

1. **Better text legibility** — SF Pro with semantic weights, no surface tint interference
2. **System integration** — Vibrancy materials, native controls, window chrome
3. **Less visual noise** — Subtle grays, no borders, no shadows, no color role complexity

**Recommendation:** Adopt macOS HIG patterns with selective M3 inspiration (remove borders, use semantic color roles, structured typography scale).

---

## Research Methodology

- **Sources consulted:** 3 (Apple HIG official docs)
- **Date range:** 2025-2026 (WWDC25 Liquid Glass updates)
- **Key search terms:** macOS HIG, typography, semantic colors, vibrancy, materials, native design

---

## Key Findings

### 1. Typography System

macOS uses **SF Pro** (sans-serif) with a structured text style hierarchy:

| Text Style | Size | Weight | Usage |
|------------|------|--------|-------|
| Large Title | 26pt | Regular | Hero moments (rare in macOS) |
| Title 1 | 22pt | Regular | Window/section titles |
| Title 2 | 17pt | Regular | Card/group headers |
| Title 3 | 15pt | Semibold | Subsection headers |
| Headline | 13pt | Bold | Emphasized labels |
| Body | 13pt | Regular | **Default text** |
| Callout | 12pt | Regular | Secondary info |
| Subheadline | 11pt | Regular | Metadata, timestamps |
| Footnote | 10pt | Regular | Captions, disclaimers |
| Caption 1/2 | 10pt | Regular/Medium | Smallest text |

**Key differences from M3:**

- **Smaller base size:** 13pt body (macOS) vs 14pt (M3)
- **No display scale:** macOS rarely uses 36pt+ sizes (M3 has Display Large at 57pt)
- **Weight-based hierarchy:** Bold Headline vs Regular Body creates contrast without size jumps
- **No Dynamic Type on macOS:** Unlike iOS, macOS doesn't scale text automatically

**Your current sizes mapped to macOS:**

- `27pt` → **Title 1 (22pt)** or custom (27pt is unusually large for macOS)
- `18pt` → **Title 2 (17pt)** or custom
- `16pt` → Custom (between Title 2 and Title 3)
- `15pt` → **Title 3 ✓**
- `13pt` → **Body ✓**
- `12pt` → **Callout ✓**
- `10pt` → **Footnote ✓**

### 2. Color System

macOS uses **semantic system colors** that adapt to light/dark mode automatically:

#### Label Colors (Text)

```swift
// Primary text
Color.primary // or NSColor.labelColor
// Secondary text (60% opacity of primary)
Color.secondary // or NSColor.secondaryLabelColor
// Tertiary text (30% opacity)
NSColor.tertiaryLabelColor
// Quaternary text (10% opacity, disabled states)
NSColor.quaternaryLabelColor
```

#### Fill Colors (Backgrounds)

```swift
// System background (window background)
NSColor.windowBackgroundColor
// Control backgrounds (buttons, text fields)
NSColor.controlBackgroundColor
// Alternate rows in lists
NSColor.alternatingContentBackgroundColors
// Selected content
NSColor.selectedContentBackgroundColor
```

#### Accent Colors

```swift
// User's system accent color (blue by default, customizable in System Settings)
NSColor.controlAccentColor
// Use for primary actions, selected states, focus rings
```

**Key differences from M3:**

- **No tonal palettes:** macOS doesn't generate 13 tones from a seed color
- **User-controlled accent:** People choose their accent color system-wide (blue, purple, pink, red, orange, yellow, green, graphite)
- **Semantic naming:** `labelColor` vs M3's `onSurface`
- **Automatic vibrancy:** Colors adjust when placed on materials (see Materials section)

**Your current colors mapped to macOS:**

- `backgroundLight (#f8fafc)` → `NSColor.windowBackgroundColor` (adapts to light/dark)
- `surface (#ffffff)` → `NSColor.controlBackgroundColor`
- `textPrimary (#1e293b)` → `NSColor.labelColor`
- `textSecondary (#64748b)` → `NSColor.secondaryLabelColor`
- `border (#e2e8f0)` → **Remove borders** or use `NSColor.separatorColor` (very subtle)
- `accentBlue (#4a90e1)` → `NSColor.controlAccentColor` (respects user preference)

### 3. Materials & Vibrancy

macOS uses **vibrancy materials** to create depth without shadows or borders. Materials blur and tint background content, making foreground elements (text, icons) stand out.

#### Liquid Glass (New in 2025)

**Liquid Glass** is a dynamic material for navigation/controls (tab bars, sidebars, toolbars) that floats above content. It blurs and adjusts luminosity to maintain legibility while letting content peek through.

**Two variants:**

1. **Regular:** Blurs + adjusts luminosity for legibility (most system components)
2. **Clear:** Highly translucent for media-rich backgrounds (photos, videos)

**Usage rules:**

- ✅ Use for navigation layer (sidebars, toolbars, tab bars)
- ❌ Don't use in content layer (use standard materials instead)
- ✅ Use sparingly in custom controls (sliders, toggles when active)

#### Standard Materials (Content Layer)

For content layer elements (cards, panels, overlays):

| Material | Opacity | Usage |
|----------|---------|-------|
| `ultraThin` | Most translucent | Light overlays, popovers |
| `thin` | Translucent | Overlays, sheets |
| `regular` | Default | Cards, panels, sidebars |
| `thick` | Most opaque | High-contrast overlays |

**Vibrancy levels for text on materials:**

```swift
// Primary text (highest contrast)
NSColor.labelColor // with vibrancy
// Secondary text
NSColor.secondaryLabelColor // with vibrancy
// Tertiary text
NSColor.tertiaryLabelColor // with vibrancy
// Quaternary text (lowest contrast, disabled)
NSColor.quaternaryLabelColor // with vibrancy
```

**Key differences from M3:**

- **No surface tint:** macOS uses blur + vibrancy, not color overlay
- **No elevation scale:** No Level 0-5 with increasing tint percentages
- **No drop shadows:** Depth comes from material translucency, not shadows
- **Automatic vibrancy:** System colors become vibrant when placed on materials

**Your current approach vs macOS:**

```swift
// BEFORE (current)
.background(Color.white)
.overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(hex: "e2e8f0"), lineWidth: 1))
.shadow(color: .black.opacity(0.05), radius: 8, y: 2)

// AFTER (macOS native)
.background(.regularMaterial) // or .thinMaterial
// No border, no shadow — depth from material translucency
```

### 4. Shape & Corner Radius

macOS doesn't define a strict shape scale like M3. Instead, use **contextual radii**:

- **Buttons:** 6-8pt (small), 10-12pt (medium), full-rounded for pills
- **Cards/panels:** 10-12pt
- **Popovers/sheets:** 12-16pt
- **Windows:** System-defined (don't customize)

**Your current radii:**

- `cornerRadiusSmall (8pt)` ✓
- `cornerRadiusMedium (12pt)` ✓
- `cornerRadiusLarge (16pt)` ✓
- `cornerRadiusFull` ✓

**Recommendation:** Keep your current radii — they align with macOS conventions.

### 5. Elevation & Depth

**macOS approach:** Depth through **material translucency + vibrancy**, not shadows.

**Rules:**

- ❌ No drop shadows (except for floating windows, which are system-managed)
- ✅ Use material thickness to indicate hierarchy (thin = closer to background, thick = further)
- ✅ Use vibrancy to make foreground elements pop
- ✅ Use subtle separators (`NSColor.separatorColor`) instead of borders

**Your current shadows:**

```swift
// REMOVE THIS
.shadow(color: .black.opacity(0.05), radius: 8, y: 2)
```

### 6. Native Controls

macOS provides native controls that automatically adopt system appearance:

- **Buttons:** `Button` with `.buttonStyle(.bordered)` or `.borderedProminent`
- **Text fields:** `TextField` with native styling
- **Pickers:** `Picker` with menu/segmented styles
- **Toggles:** `Toggle` with switch style
- **Sliders:** `Slider` with native thumb
- **Lists:** `List` with sidebar/inset styles

**Recommendation:** Use native controls wherever possible. Only create custom controls when native ones don't fit your use case.

---

## Comparative Analysis: macOS HIG vs M3

| Aspect | macOS HIG | Material Design 3 | Winner for CarelessWhisper |
|--------|-----------|-------------------|----------------------------|
| **Typography** | SF Pro, 13pt body, weight-based hierarchy | Roboto, 14pt body, size-based hierarchy | **macOS** (SF Pro is native, better legibility) |
| **Color system** | Semantic system colors, user accent | 45 color roles, tonal palettes | **macOS** (simpler, respects user preference) |
| **Elevation** | Material translucency + vibrancy | Surface tint overlay (5-14% primary) | **macOS** (subtle, no color interference) |
| **Borders** | Rare, use separators | Rare, use outline/outlineVariant | **Tie** (both avoid borders) |
| **Shadows** | None (except system windows) | None (M3 removed shadows) | **Tie** |
| **Shape** | Contextual radii (6-16pt) | 10-level scale (4-48pt) | **macOS** (simpler, sufficient) |
| **Controls** | Native system controls | Custom Material components | **macOS** (native integration) |
| **Dark mode** | Automatic with semantic colors | Manual light/dark pairs | **macOS** (zero effort) |
| **Complexity** | Low (semantic colors, materials) | High (45 color roles, tonal math) | **macOS** (easier to maintain) |

---

## Implementation Recommendations

### Phase 1: Adopt Semantic Colors (Low Risk)

Replace hex colors with semantic system colors:

```swift
// BEFORE
static let backgroundLight = Color(hex: "f8fafc")
static let surface = Color(hex: "ffffff")
static let textPrimary = Color(hex: "1e293b")
static let textSecondary = Color(hex: "64748b")
static let border = Color(hex: "e2e8f0")

// AFTER (macOS native)
extension Color {
    static let appBackground = Color(nsColor: .windowBackgroundColor)
    static let appSurface = Color(nsColor: .controlBackgroundColor)
    static let appTextPrimary = Color(nsColor: .labelColor)
    static let appTextSecondary = Color(nsColor: .secondaryLabelColor)
    static let appSeparator = Color(nsColor: .separatorColor)
    static let appAccent = Color(nsColor: .controlAccentColor)
}
```

**Benefits:**

- Automatic light/dark mode support
- Respects user's accent color preference
- Automatic vibrancy when placed on materials

### Phase 2: Remove Borders & Shadows

```swift
// BEFORE
.background(Color.white)
.clipShape(RoundedRectangle(cornerRadius: 12))
.overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "e2e8f0"), lineWidth: 1))
.shadow(color: .black.opacity(0.05), radius: 8, y: 2)

// AFTER
.background(.regularMaterial) // or .thinMaterial
.clipShape(RoundedRectangle(cornerRadius: 12))
// No border, no shadow
```

**Benefits:**

- Cleaner, more native look
- Depth from material translucency, not artificial shadows
- Matches Notes, Reminders, Voice Memos

### Phase 3: Align Typography to macOS Scale

```swift
// BEFORE
.font(.system(size: 18, weight: .semibold, design: .rounded))

// AFTER (macOS text styles)
extension Font {
    static let appTitle1 = Font.system(size: 22, weight: .regular) // Large sections
    static let appTitle2 = Font.system(size: 17, weight: .regular) // Card headers
    static let appTitle3 = Font.system(size: 15, weight: .semibold) // Subsections
    static let appHeadline = Font.system(size: 13, weight: .bold) // Emphasized
    static let appBody = Font.system(size: 13, weight: .regular) // Default
    static let appCallout = Font.system(size: 12, weight: .regular) // Secondary
    static let appSubheadline = Font.system(size: 11, weight: .regular) // Metadata
    static let appFootnote = Font.system(size: 10, weight: .regular) // Captions
}
```

**Benefits:**

- Consistent with macOS system apps
- Better readability at native sizes
- Clearer hierarchy through weight, not just size

### Phase 4: Use Native Button Styles

```swift
// BEFORE (custom button)
Button("Record") {
    // action
}
.font(.system(size: 14, weight: .medium))
.foregroundColor(.white)
.padding(.horizontal, 24)
.padding(.vertical, 10)
.background(Color(hex: "4a90e1"))
.clipShape(RoundedRectangle(cornerRadius: 20))
.scaleEffect(isPressed ? 0.97 : 1.0)

// AFTER (native macOS button)
Button("Record") {
    // action
}
.buttonStyle(.borderedProminent) // Uses system accent color
.controlSize(.large)
```

**Benefits:**

- Automatic accent color (respects user preference)
- Native hover/press states
- Accessibility support built-in
- Less code to maintain

### Phase 5: Apply Materials to Cards

```swift
// BEFORE
struct SectionCard<Content: View>: View {
    let content: Content
    
    var body: some View {
        content
            .padding()
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(hex: "e2e8f0"), lineWidth: 1))
            .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
    }
}

// AFTER (macOS native)
struct SectionCard<Content: View>: View {
    let content: Content
    
    var body: some View {
        content
            .padding()
            .background(.regularMaterial) // Vibrancy + blur
            .clipShape(RoundedRectangle(cornerRadius: 16))
            // No border, no shadow
    }
}
```

---

## macOS-Specific Considerations

### Window Chrome

**Use native window chrome** — don't create custom title bars or traffic lights.

```swift
// ✅ Good: Native window
WindowGroup {
    ContentView()
}
.windowStyle(.automatic) // System-managed title bar

// ❌ Bad: Custom title bar
WindowGroup {
    ContentView()
}
.windowStyle(.hiddenTitleBar) // Loses native feel
```

### Sidebar

**Use native sidebar style** with Liquid Glass material:

```swift
NavigationSplitView {
    List(selection: $selectedTab) {
        Label("Dashboard", systemImage: "chart.bar")
        Label("History", systemImage: "clock")
        Label("Settings", systemImage: "gear")
    }
    .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 300)
} detail: {
    // Detail view
}
```

**Benefits:**

- Automatic Liquid Glass material
- Native collapse/expand behavior
- Respects system sidebar width preferences

### Toolbar

**Use native toolbar** instead of custom top bars:

```swift
.toolbar {
    ToolbarItem(placement: .primaryAction) {
        Button("Record") {
            // action
        }
        .buttonStyle(.borderedProminent)
    }
    
    ToolbarItem(placement: .automatic) {
        Button(action: {}) {
            Label("Settings", systemImage: "gear")
        }
    }
}
```

### Menu Bar

**Use native menu bar** — don't create hamburger menus or custom dropdowns.

```swift
.commands {
    CommandGroup(replacing: .newItem) {
        Button("New Recording") {
            // action
        }
        .keyboardShortcut("n", modifiers: .command)
    }
}
```

---

## Component-Specific Guidance

### Cards (SectionCard)

**Before:** White background + border + shadow  
**After:** Regular material, no border, no shadow

```swift
struct MacOSCard<Content: View>: View {
    let content: Content
    
    var body: some View {
        content
            .padding(16)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
```

### Badges (StatusBadge, MetricBadge)

**Before:** Colored background + border  
**After:** Thin material + vibrant text

```swift
struct MacOSBadge: View {
    let text: String
    let color: Color
    
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(color) // Vibrant color
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.thinMaterial)
            .clipShape(Capsule())
    }
}
```

### Buttons

**Before:** Custom background + scale effect  
**After:** Native button styles

```swift
// Primary action
Button("Record") { }
    .buttonStyle(.borderedProminent)
    .controlSize(.large)

// Secondary action
Button("Cancel") { }
    .buttonStyle(.bordered)

// Tertiary action (text only)
Button("Learn More") { }
    .buttonStyle(.plain)
```

### Lists

**Before:** Custom rows with borders  
**After:** Native List with inset style

```swift
List(recordings) { recording in
    RecordingRow(recording: recording)
}
.listStyle(.inset) // macOS native style
```

---

## Quick Wins (Immediate Impact)

1. **Replace all hex colors with semantic system colors** → Instant light/dark mode support
2. **Remove all borders** → Cleaner, more native look
3. **Remove all shadows** → Matches macOS conventions
4. **Use `.regularMaterial` for cards** → Depth without shadows
5. **Use `.borderedProminent` for primary buttons** → Native accent color

---

## Resources & References

### Official Documentation

- [macOS Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos)
- [Typography - Apple HIG](https://developer.apple.com/design/human-interface-guidelines/typography)
- [Materials - Apple HIG](https://developer.apple.com/design/human-interface-guidelines/materials)
- [Color - Apple HIG](https://developer.apple.com/design/human-interface-guidelines/color)

### Developer Guidance

- [NSColor - AppKit](https://developer.apple.com/documentation/AppKit/NSColor)
- [Material - SwiftUI](https://developer.apple.com/documentation/SwiftUI/Material)
- [Adopting Liquid Glass](https://developer.apple.com/documentation/TechnologyOverviews/adopting-liquid-glass)

### WWDC Sessions

- [Build a SwiftUI app with the new design - WWDC25](https://developer.apple.com/videos/play/wwdc2025/323/)
- [Build an AppKit app with the new design - WWDC25](https://developer.apple.com/videos/play/wwdc2025/310/)

---

## Unresolved Questions

1. **Should we use Liquid Glass for the sidebar?** → Yes, but only if using `NavigationSplitView` (automatic). For custom sidebar, use `.regularMaterial`.

2. **What about the waveform visualization?** → Keep custom rendering, but use semantic colors (`NSColor.labelColor` for waveform, `NSColor.secondaryLabelColor` for grid).

3. **Should we support user accent color for all primary actions?** → Yes, use `NSColor.controlAccentColor` for primary buttons, selected states, focus indicators.

4. **Dark mode testing?** → Semantic colors handle this automatically, but test all screens in both modes to verify contrast.

5. **Typography: Keep 27pt title or reduce to 22pt?** → Test both. 27pt is large for macOS but might work for the main recording screen. Use 22pt elsewhere.

---

## Next Steps

1. **Prototype one screen** (RecordTabView) with macOS native patterns
2. **Screenshot before/after** to compare visual impact
3. **Test dark mode** to verify semantic colors work correctly
4. **Measure text legibility** at 13pt body size (macOS default)
5. **Get user feedback** on native vs current design

**Estimated effort:** 2-3 days for full migration (all screens + components)

---

**Conclusion:** macOS native design is the right choice for CarelessWhisper. It provides better system integration, simpler maintenance, and a more polished native feel than M3 would. Borrow M3's philosophy (remove borders, semantic color roles, structured typography) but implement using macOS HIG patterns.
