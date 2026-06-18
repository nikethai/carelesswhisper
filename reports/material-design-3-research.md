# Research Report: Material Design 3 for CarelessWhisper macOS App

**Date:** 2026-05-30  
**Objective:** Transform current "vibe code" UI into polished Google-like aesthetic using M3 guidelines

---

## Executive Summary

Your current UI uses a **Tailwind-style pastel system** (hex colors like `#f8fafc`, `#e2e8f0`) that reads as generic SaaS rather than polished native macOS. Material Design 3 (M3) offers a structured token system that, when adapted for SwiftUI, produces the clean, confident feel of Google apps (Keep, Calendar, Drive) without looking like an Android port.

**Key insight:** You don't need to adopt M3 literally — macOS has its own HIG. The goal is to borrow M3's **color role system**, **typography scale**, and **elevation philosophy** while respecting macOS conventions (window chrome, vibrancy, system controls).

---

## Current State Analysis

### What's "Vibe Code" About It

| Issue | Current | M3 Approach |
|-------|---------|-------------|
| **Color system** | Ad-hoc hex values (`#4a90e1`, `#f8fafc`) | Tonal palette from seed color with semantic roles |
| **Surface hierarchy** | Borders everywhere (`stroke(1)`) | Surface tint elevation, no visible borders |
| **Typography** | Arbitrary sizes (10, 12, 13, 14, 15, 16, 18, 27) | Structured scale: Display, Headline, Title, Body, Label |
| **Shape** | 3 radii (8, 12, 16) | 10-level scale (4, 8, 12, 16, 20, 28, 32, 48, full) |
| **Elevation** | `shadow(color: .black.opacity(0.05), radius: 8)` | Surface tint overlay, no drop shadows |
| **Buttons** | `.scaleEffect(0.97)` on press | State layer opacity change |

---

## M3 System Mapping for SwiftUI

### 1. Color Roles

M3 defines **45 color roles** organized into families. For a blue seed (`#4a90e1`), here's the mapping:

```
PRIMARY FAMILY
├── primary          → Brand action color (buttons, FABs)
├── onPrimary        → Text/icons ON primary fill (#ffffff)
├── primaryContainer → Tonal button fills, selected states
└── onPrimaryContainer → Text/icons on primaryContainer

SECONDARY FAMILY
├── secondary        → Less prominent fills
├── onSecondary      → Text/icons on secondary
├── secondaryContainer → Chips, tonal surfaces
└── onSecondaryContainer → Text/icons on secondaryContainer

TERTIARY FAMILY
├── tertiary         → Complementary accent (badges, notifications)
├── onTertiary       → Text/icons on tertiary
├── tertiaryContainer → Input field fills
└── onTertiaryContainer → Text/icons on tertiaryContainer

SURFACE FAMILY
├── surface              → Main background
├── onSurface            → Primary text
├── onSurfaceVariant     → Secondary text
├── surfaceContainerLowest  → Cards, dialogs
├── surfaceContainerLow     → Navigation
├── surfaceContainer        → Default containers
├── surfaceContainerHigh    → Elevated surfaces
└── surfaceContainerHighest → Highest elevation

OUTLINE
├── outline          → Borders (use sparingly)
└── outlineVariant   → Subtle dividers

ERROR (static)
├── error            → #B3261E
├── onError          → #ffffff
├── errorContainer   → #F9DEDC
└── onErrorContainer → #410E0B
```

### 2. Derived Color Values for Seed `#4a90e1`

Based on M3 tonal palette generation (blue seed):

```swift
enum M3Colors {
    // Primary (Blue 40)
    static let primary = Color(hex: "4a90e1")
    static let onPrimary = Color.white
    static let primaryContainer = Color(hex: "D3E3FD")  // Blue 90
    static let onPrimaryContainer = Color(hex: "041E49") // Blue 10

    // Secondary (Blue-gray 40)
    static let secondary = Color(hex: "5F6368")
    static let onSecondary = Color.white
    static let secondaryContainer = Color(hex: "E8EAED") // Blue-gray 90
    static let onSecondaryContainer = Color(hex: "1F1F1F") // Blue-gray 10

    // Tertiary (Teal 40)
    static let tertiary = Color(hex: "00796B")
    static let onTertiary = Color.white
    static let tertiaryContainer = Color(hex: "B2DFDB")
    static let onTertiaryContainer = Color(hex: "00251A")

    // Surface
    static let surface = Color(hex: "FFFBFE")
    static let onSurface = Color(hex: "1C1B1F")
    static let onSurfaceVariant = Color(hex: "49454F")
    static let surfaceContainerLowest = Color.white
    static let surfaceContainerLow = Color(hex: "F7F2FA")
    static let surfaceContainer = Color(hex: "F3EDF7")
    static let surfaceContainerHigh = Color(hex: "ECE6F0")
    static let surfaceContainerHighest = Color(hex: "E6E0E9")

    // Outline
    static let outline = Color(hex: "79747E")
    static let outlineVariant = Color(hex: "CAC4D0")
}
```

### 3. Typography Scale

M3 uses **Major Second** scale (×1.125) anchored at 14pt:

| Token | Size | Weight | Usage |
|-------|------|--------|-------|
| Display Large | 57pt | Regular | Hero moments |
| Display Medium | 45pt | Regular | — |
| Display Small | 36pt | Regular | — |
| Headline Large | 32pt | Regular | Page titles |
| Headline Medium | 28pt | Regular | Section titles |
| Headline Small | 24pt | Regular | Card titles |
| Title Large | 22pt | Regular | App bar title |
| Title Medium | 16pt | Medium | Card headers |
| Title Small | 14pt | Medium | Section headers |
| Body Large | 16pt | Regular | Primary body |
| Body Medium | 14pt | Regular | Default body |
| Body Small | 12pt | Regular | Captions |
| Label Large | 14pt | Medium | Buttons |
| Label Medium | 12pt | Medium | Badges, chips |
| Label Small | 11pt | Medium | Overlines |

**Mapping your current sizes:**
- `27pt` → Headline Medium (28pt)
- `18pt` → Title Large (22pt) or keep as custom
- `16pt` → Title Medium ✓
- `15pt` → Title Small (14pt) 
- `13pt` → Body Medium (14pt)
- `12pt` → Body Small ✓
- `10pt` → Label Small (11pt)

### 4. Shape Scale

M3's 10-level corner radius scale:

| Level | Radius | Your Current | M3 Usage |
|-------|--------|--------------|----------|
| None | 0dp | — | Full-bleed elements |
| Extra small | 4dp | — | Chips, small components |
| Small | 8dp | `cornerRadiusSmall` ✓ | Badges, text fields |
| Medium | 12dp | `cornerRadiusMedium` ✓ | Cards, dialogs |
| Large | 16dp | `cornerRadiusLarge` ✓ | Large cards |
| Large increased | 20dp | — | — |
| Extra large | 28dp | — | Bottom sheets, FABs |
| Extra large increased | 32dp | — | — |
| Extra extra large | 48dp | — | — |
| Full | 9999dp | `cornerRadiusFull` ✓ | Buttons, pills |

**Missing:** Extra small (4dp) for chips, Extra large (28dp) for prominent containers.

### 5. Elevation System

**Critical change:** M3 uses **surface tint overlay**, not drop shadows.

```
Level 0: No elevation (surface)
Level 1: surfaceContainerLowest + 5% primary tint
Level 2: surfaceContainerLow + 8% primary tint
Level 3: surfaceContainer + 11% primary tint
Level 4: surfaceContainerHigh + 12% primary tint
Level 5: surfaceContainerHighest + 14% primary tint
```

**Your current:** `shadow(color: .black.opacity(0.05), radius: 8)` → Remove shadows, use surface tint.

---

## Implementation Recommendations

### Phase 1: Token Migration (Low Risk)

Replace `DesignTokens` with M3-aligned tokens:

```swift
// BEFORE (current)
static let backgroundLight = Color(hex: "f8fafc")
static let surface = Color(hex: "ffffff")
static let border = Color(hex: "e2e8f0")

// AFTER (M3)
static let surface = Color(hex: "FFFBFE")
static let surfaceContainer = Color(hex: "F3EDF7")
static let outlineVariant = Color(hex: "CAC4D0") // Use sparingly
```

### Phase 2: Remove Borders, Add Surface Tint

**Before:**
```swift
.clipShape(RoundedRectangle(cornerRadius: 16))
.overlay(RoundedRectangle(cornerRadius: 16).stroke(DesignTokens.border, lineWidth: 1))
.shadow(color: .black.opacity(0.05), radius: 8, y: 2)
```

**After (M3):**
```swift
.clipShape(RoundedRectangle(cornerRadius: 16))
.background(DesignTokens.surfaceContainerLowest)
// No border, no shadow — elevation via surface color difference
```

### Phase 3: Typography Alignment

```swift
// BEFORE
.font(.system(size: 18, weight: .semibold, design: .rounded))

// AFTER (M3 token)
.font(M3Typography.headlineSmall) // 24pt, medium
// or
.font(M3Typography.titleLarge) // 22pt, regular
```

### Phase 4: Button Styles

**M3 Filled Button (Primary):**
```swift
struct M3FilledButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium)) // Label Large
            .foregroundStyle(M3Colors.onPrimary)
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .background(M3Colors.primary)
            .clipShape(RoundedRectangle(cornerRadius: 20)) // Full rounded
            .opacity(configuration.isPressed ? 0.85 : 1.0) // State layer
            // NO scaleEffect, NO shadow
    }
}
```

**M3 Tonal Button (Secondary):**
```swift
struct M3TonalButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(M3Colors.onSecondaryContainer)
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .background(M3Colors.secondaryContainer)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .opacity(configuration.isPressed ? 0.85 : 1.0)
    }
}
```

---

## macOS-Specific Considerations

### Don't Go Full Material

macOS apps should respect platform conventions:

1. **Window chrome:** Use native `NSWindow` titlebar, not custom
2. **Vibrancy:** Use `.background(.ultraThinMaterial)` for sidebars
3. **Controls:** Prefer native `Picker`, `Stepper`, `Toggle` over custom
4. **Menu bar:** Use standard `NSMenu`, not hamburger menus
5. **Typography:** Use SF Pro, not Roboto

### Hybrid Approach (Recommended)

```
M3 Colors + SF Pro + macOS Controls = Google-like but native feel
```

**Example: Google Keep on Mac** uses M3 colors but SF Pro and native window chrome.

---

## Component-Specific Guidance

### Cards (SectionCard)

**Before:** White background + border + shadow  
**After:** Surface container background, no border, no shadow

```swift
struct M3Card<Content: View>: View {
    let content: Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            content
        }
        .padding(16)
        .background(DesignTokens.surfaceContainerLowest) // Slightly elevated
        .clipShape(RoundedRectangle(cornerRadius: 12))    // Medium shape
        // NO border, NO shadow
    }
}
```

### Navigation Rail (Sidebar)

Use `surfaceContainerLow` for sidebar background, `primary` for selected indicator.

### Badges

**Before:** Capsule with border  
**After:** Capsule without border, use `primaryContainer` fill

```swift
struct M3Badge: View {
    let text: String
    
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium)) // Label Small
            .foregroundStyle(M3Colors.onPrimaryContainer)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(M3Colors.primaryContainer)
            .clipShape(RoundedRectangle(cornerRadius: 4)) // Extra small
            // NO border
    }
}
```

---

## Quick Wins (Immediate Impact)

1. **Remove all `.stroke()` borders** from cards and containers
2. **Remove all `.shadow()` modifiers** from cards
3. **Change surface colors** from Tailwind pastels to M3 tonal grays
4. **Use `surfaceContainerLowest`** for cards instead of pure white
5. **Use `surfaceContainer`** for page background instead of `#f8fafc`
6. **Increase button corner radius** from 12 to 20 (full rounded)
7. **Remove `.scaleEffect()`** from button press states
8. **Use state layer opacity** (0.85) for pressed states instead

---

## References

- [M3 Color Roles](https://m3.material.io/styles/color/roles)
- [M3 Typography Scale](https://m3.material.io/styles/typography/type-scale-tokens)
- [M3 Shape Scale](https://m3.material.io/styles/shape/corner-radius-scale)
- [M3 Elevation](https://m3.material.io/styles/elevation/overview)
- [Apple HIG - Typography](https://developer.apple.com/design/human-interface-guidelines/typography)
- [Apple HIG - Color](https://developer.apple.com/design/human-interface-guidelines/color)

---

## Unresolved Questions

1. **Seed color:** Should we keep `#4a90e1` or generate a new tonal palette?
2. **Dark mode:** M3 has complete dark theme mapping — implement now or later?
3. **System fonts:** Use SF Pro (native) or adopt Roboto for Google authenticity?
4. **Navigation:** Replace bottom tab bar with sidebar navigation rail?

---

*Report generated: 2026-05-30*
