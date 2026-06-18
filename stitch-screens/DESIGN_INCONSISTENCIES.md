# CarelessWhisper Stitch Design — Inconsistency Audit

**Date**: 2026-03-08
**Screens Audited**: Dashboard, Active Recording, History, Integrations (all "Light Pastel" variants)

---

## 🚨 CRITICAL — Theme Mode Mismatch

| Screen | `<html>` class | Background Color | Theme |
|--------|---------------|-----------------|-------|
| Dashboard | `class="light"` | `#f8fafc` | ✅ Light |
| Active Recording | `class=""` (empty) | `#f8fafc` | ⚠️ Light (but class missing) |
| History | `class="light"` | `#f8fafc` | ✅ Light |
| **Integrations** | **`class="dark"`** | **`#0f0a14`** | **❌ DARK — should be Light Pastel** |

> The Integrations screen is fully dark-themed despite being labeled "Light Pastel". Dark background, light text, dark surface colors. This is the single biggest inconsistency.

---

## 🔴 Color Token Conflicts

### `primary-brand` (main app accent color)

| Screen | Value | Renders As |
|--------|-------|-----------|
| Dashboard | `#4a90e1` | Blue |
| Active Recording | `#4a90e1` | Blue |
| History | `#4a90e1` | Blue |
| **Integrations** | **`#6619b3`** | **Purple** |

### `pastel-*` semantic tokens (completely different meanings per screen)

| Token | Dashboard | Active Recording | History | Integrations |
|-------|-----------|-----------------|---------|-------------|
| `pastel-dark` | `#0f172a` | `#1e293b` | `#f8fafc` | `#0f0a14` |
| `pastel-pink` | `#fdf2f8` (actual pastel) | `#ec4899` (hot pink) | `#fdf2f8` | `#fbcfe8` |
| `pastel-purple` | `#f5f3ff` (actual pastel) | `#8b5cf6` (vivid purple) | `#f5f3ff` | `#e9d5ff` |
| `pastel-peach` | `#fff7ed` (actual pastel) | `#f59e0b` (amber/orange) | `#fff7ed` | `#ffedd5` |
| `pastel-blue` | `#eff6ff` (actual pastel) | `#3b82f6` (vivid blue) | `#eff6ff` | `#e0f2fe` |
| `pastel-green` | `#ecfdf5` (actual pastel) | `#10b981` (vivid green) | `#ecfdf5` | `#d1fae5` |

> Active Recording uses **saturated vivid colors** for tokens that are **soft pastels** in Dashboard/History. This means the same class name produces wildly different visual results.

### CSS Variable Conflicts (Active Recording)

Active Recording has **duplicate `:root` blocks** that override each other:
- First block (in tailwind CSS): `--bg-dark: #0f0a14` (dark purple)
- Second block (plain CSS): `--bg-dark: #f8fafc` (light gray — overrides)

This is fragile — the light theme only works because CSS cascade order happens to be correct.

---

## 🟡 Typography Inconsistencies

### Font Family

| Screen | Primary Font | Fallback | Google Fonts Loaded |
|--------|-------------|----------|-------------------|
| Dashboard | Be Vietnam Pro | sans-serif | Material Symbols only (font NOT loaded!) |
| Active Recording | Be Vietnam Pro | Inter, sans-serif | Inter + Material Symbols |
| History | Be Vietnam Pro | sans-serif | Material Symbols only (font NOT loaded!) |
| Integrations | Inter | sans-serif | Inter + Material Symbols |

> **Be Vietnam Pro is never loaded via Google Fonts** in Dashboard or History. These screens declare it in config but don't import it. Users without this font locally will see the system sans-serif fallback.
> Integrations uses Inter as primary, breaking visual consistency with the other 3 screens.

### `fontFamily` Config Shape

| Screen | Config Keys |
|--------|------------|
| Dashboard | `display` + `sans` (both set) |
| Active Recording | `display` only |
| History | `display` only |
| Integrations | `display` only |

---

## 🟡 Border Radius Token Inconsistencies

| Token | Dashboard | Active Recording | History | Integrations |
|-------|-----------|-----------------|---------|-------------|
| `DEFAULT` | `0.5rem` | `0.75rem` | `0.75rem` | `0.5rem` |
| `lg` | `0.75rem` | `1rem` | `0.75rem` | `0.75rem` |
| `xl` | `1rem` | `1.25rem` | `1rem` | `1rem` |
| `2xl` | `1.5rem` | `1.5rem` | `1.5rem` | `1.5rem` |

> Active Recording has larger default radii than the other screens, making its cards and inputs visibly rounder.

---

## 🔴 Bottom Navigation Bar — Major Inconsistencies

### Tab Count & Labels

| Screen | Tab 1 | Tab 2 | Tab 3 | Tab 4 |
|--------|-------|-------|-------|-------|
| Dashboard | Record (mic) | History (history) | Connect (hub) | Settings (settings) |
| Active Recording | *(no bottom nav — recording controls instead)* | | | |
| History | Record (mic) | History (history) | *(missing)* | Settings (settings) |
| Integrations | Record (mic) | **Meetings** (format_list_bulleted) | Connect (link) | Settings (settings) |

**Issues found**:
- History screen has **3 tabs** — missing "Connect/Integrations"
- Integrations screen calls Tab 2 **"Meetings"** instead of "History"
- Integrations uses `format_list_bulleted` icon vs `history` icon for the same concept
- Integrations uses `link` icon for Connect, Dashboard uses `hub` icon
- Active selected state indicator differs: History has a **top bar indicator**, others use just color change

### Nav Structure/Layout

| Screen | Container | Height | Home Indicator |
|--------|-----------|--------|---------------|
| Dashboard | `<div>` fixed bottom | `py-4` | ✅ pill bar |
| History | `<nav>` fixed bottom | `h-20` | ✅ pill bar |
| Integrations | `<div>` fixed bottom | `pb-8 pt-2` | ❌ missing pill bar |

> Different HTML elements (`<div>` vs `<nav>`), different padding strategies, inconsistent home indicator presence.

---

## 🟡 Header Pattern Inconsistencies

| Screen | Layout | Brand Name Position | Right Actions |
|--------|--------|-------------------|---------------|
| Dashboard | Hamburger — Center title — Settings | Above title ("CARELESSWHISPER") | Settings button |
| Active Recording | Hamburger — Center title + timer — Share+Settings | *(no brand name)* | Share + Settings |
| History | Left-aligned title + brand below — Filter | Below title ("CARELESSWHISPER") | Filter (tune) button |
| Integrations | Center title only — No actions | *(no brand name)* | *(none)* |

> 4 completely different header patterns. No consistency in where "CarelessWhisper" brand appears or header action buttons.

---

## 🟡 Material Symbols Loading

| Screen | Google Fonts Link Params |
|--------|------------------------|
| Dashboard | `wght,FILL@100..700,0..1` |
| Active Recording | `opsz,wght,FILL,GRAD@20..48,100..700,0..1,-25..0` (full axis range) |
| History | `wght,FILL@100..700,0..1` |
| Integrations | `wght,FILL@100..700,0..1` |

> Active Recording loads more icon axes (opsz, GRAD). This can cause subtle visual differences in icon rendering.

---

## 🟢 Minor Issues

1. **Active Recording has duplicate transcript content** — Sarah's first message at 10:02 AM and 10:04 AM are identical text
2. **Integrations Dead Letter Queue items** have no padding (`p-4` is on the container class but items inside have no inner padding applied in the rendered layout)
3. **Dashboard** uses `style="background-color: #f8fafc;"` inline AND CSS variable AND Tailwind config — triple redundancy
4. **History dates** use "Oct" dates (Oct 16-24) which don't match the current date context

---

## Summary: Priority Fix List

| Priority | Issue | Impact |
|----------|-------|--------|
| 🚨 P0 | Integrations is dark theme, should be light pastel | Entire screen looks wrong |
| 🔴 P1 | `primary-brand` color differs (blue vs purple) | Brand identity broken |
| 🔴 P1 | Bottom nav tabs/labels/icons differ across screens | Navigation confusion |
| 🔴 P1 | `pastel-*` color tokens mean different things per screen | Design system broken |
| 🟡 P2 | Be Vietnam Pro font never imported in Dashboard/History | Typography fallback |
| 🟡 P2 | Header layout pattern differs on every screen | Visual inconsistency |
| 🟡 P2 | Border radius tokens inconsistent | Subtle shape differences |
| 🟡 P2 | Active Recording has duplicate CSS variable blocks | Fragile override |
| 🟢 P3 | Material Symbols axis loading differs | Minor icon rendering |
| 🟢 P3 | Duplicate transcript text in Active Recording | Content error |
