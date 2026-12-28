# Choxieshoot Design System (`DESIGN.md`)

A concise reference encoding Choxieshoot's visual rules, contrast invariants, and interaction craft across both the native macOS app (`Choxieshoot/*.m`) and the local Browser Studio (`Choxieshoot/Studio/*`).

## 1. Mode Color Identity
- **Seafoam Mint** (`#20CBB3` dark / `#0B7263` light) owns **Screenshots, Photo Studio, Library, and General settings**.
- **Ember Coral** (`#FF6B4A` dark / `#BF3617` light) owns **Video recording, Recording HUD, Video Settings tab, and Video Studio**.
- **Rule:** Never introduce unrelated brand accents (e.g., purple/neon gradients). One accent per view; one primary filled CTA per surface.

## 2. Darkroom Surface Ladder
- Stage / Backdrop: `#080A0A` (dark) / `#E6ECEB` (light)
- Surface / Header: `#0D1111` (dark) / `#F2F6F5` (light)
- Panel / Window Body: `#131818` (dark) / `#FFFFFF` (light)
- Elevated Card / Popover: `#1A2020` (dark) / `#FFFFFF` (light)
- Resting Control / Pill: `#202727` (dark) / `#E8EFED` (light)
- **Specular Hairline:** subtle top inner light edge (`rgba(255,255,255,0.10)` dark, `rgba(255,255,255,0.90)` light).

## 3. Dark-HUD Appearance Invariant (`CSTheme`)
- Floating overlays (`CSOverlayBar`, `CSVideoSettingsPanel`, `RecordingControlWindow`, `CSNotice`, hover tooltips over dark HUDs) force `NSAppearanceNameDarkAqua`.
- **Mandatory rule:** ALWAYS resolve `[CSTheme accent]`, `[CSTheme videoAccent]`, `[CSTheme hudSurface]`, `[CSTheme hudBorder]`, and `[CSTheme warning]` inside `[CSTheme drawForView:view block:^{ ... }]`. Never call `performAsCurrentDrawingAppearance:` alone — it does not update `CSTheme`'s theme state.
- **Hover fill rule:** Never override translucent `[CSTheme hoverBackground]` with a high alpha (`colorWithAlphaComponent:0.65` turns white 13.5% into a solid 65% white blob). Always fill hovered pills with `[CSTheme hoverBackground]` directly and brighten the hovered label to `[CSTheme text]`.

## 4. Layout, Alignment & Concentric Radii
- **2× Negative-Space Grouping:** Inter-group spacing must be ~2× intra-group spacing (`20px` between Studio inspector sections vs `10px` between controls inside a section; `14pt` between Settings cards vs hairlines inside cards).
- **Shared Leading Edges:** `.inspector-tabs` horizontal margin (`16px`) matches `.inspector-body` padding (`16px`). Right-hand Settings controls share a single vertical alignment rail (`192pt`).
- **Concentric Radii:** Outer radius − padding = inner radius (`10px` track − `3px` padding = `7px` inner pill; `14px` card − `6px` = `8px`).
- **Unified Bar Heights:** All Studio topbar controls share `30px` height inside a `48px` bar; responsive breakpoints at `1120px` and `860px` collapse secondary text labels cleanly so `Save` stays visible with zero overlap.
- **Zero Duplicate Primary CTAs:** Keep one clear `Studio ⌘B` entry point in the native screenshot editor (`ToolbarView`).

## 5. Motion & Interaction Restraint
- **Never animate:** keyboard shortcuts, `⌘K` Command Palette open/close (`0ms`), canvas drawing, timeline scrubbing, or typing.
- **Eligible subtle motion (`transform` & `opacity` only, `<= 240ms`, `cubic-bezier(0.23, 1, 0.32, 1)`):**
  - Sliding active pill on `.mode-switch` and `.inspector-tabs` (`160ms`).
  - Quiet inspector tab settle (`140ms`, `opacity` + `4px` Y shift).
  - First-load staggered Library card entrance (`35ms` stagger, capped at 8 items).
  - Press-and-hold destructive delete fill (`850ms` linear `scaleX` progress, keyboard double-press fallback).
- Always guard transitions/animations under `@media (prefers-reduced-motion: reduce)`.

## 6. Contrast & Ergonomics Floor
- Every visible text/surface pair must meet **WCAG AA (>= 4.5:1)**; maintain visible `:focus-visible` accent rings (`2px`, `2px` offset).
- **Keyboard ergonomics:** `⌘K` Command Palette everywhere, `⌘S` saves everywhere, `⌘C` copies PNG in Photo Studio, `Space + Drag` pans canvas, `⌥ + Drag` duplicates layer, `M` drops a Video Studio chapter marker, and double-clicking any slider (or clicking its `↺` reset dot) restores its default value.
