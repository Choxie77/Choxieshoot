# Changelog

## 3.2

### New
- **Click-through Mac Installer (`Choxieshoot.pkg`)** — double-click wizard installs straight into `/Applications` (like `.exe` on Windows), alongside the `.dmg`, `.zip`, Homebrew cask, and one-line `install.sh`
- **Instant `⌘K` Command Palette** across Library Home, Photo Studio, and Video Studio (`0ms` open/close, fuzzy search, keyboard navigation)
- **Precision Canvas & Timeline Ergonomics:** Figma-style smart center snap guides, floating layer quick-bar (`Edit · Duplicate · Bring forward · Delete`), `⌥ + Drag` layer duplicate, `Space + Drag` canvas pan, slider non-default reset dots (`↺`), timeline timestamp ruler ticks (`0:00`, `0:01`…), hover scrubber hairline, `M` chapter marker shortcut, and 1-click **Reset cuts**
- **Temporary Public Watch Page** — shareable `#v1` links open in a clean hosted player (`https://choxie77.github.io/Choxieshoot/watch/`) so friends can watch right in the browser without downloading
- **Simple / Advanced Studio Mode** — defaults to a calm, focused `Simple` layout with a top-bar toggle for full pro controls

### UI & Craft Overhaul
- **Grouped Settings Cards** with aligned `192pt` control rails and Ember Coral theming on the Video tab
- **Redesigned Command Deck Launcher** with clear Seafoam/Coral mode cards and full-width Studio Library bar
- **Contrast & Polish Fixes:** fixed top overlay segment hover contrast, dark-HUD accent consistency in macOS Light Mode (`CSOverlayBar`, `CSVideoSettingsPanel`, `RecordingControlWindow`, tooltips), compact `ToolbarView` overlap, single-CTA Editor header, hairline tool cluster dividers, and custom `CSToggle` popovers
- **Design System Spec (`DESIGN.md`)** encoding Choxieshoot's color split, surface ladder, dark-HUD invariants, radii, and motion restraint rules

### Fixed
- Fixed Photo Studio **Text (`T`) & Callout (`C`)** inline editor auto-dismissing on click, plus added double-click inline re-editing
- Fixed small-crop Vision OCR reliability (2×/3× upscaling with neutral margin for tight single-line selections) and enabled window-click OCR in Text mode
- Fixed Video recording A-V sync drift/packet drops, `volume > 1.0` MP4 export failures, and `⌘S` saving in both Photo and Video Studio
- Fixed narrow-viewport (`680px`) Studio topbar alignment, Photo Studio tool-rail stacking, and container-relative caption scaling (`cqw`)

## 3.1

### New
- **Face Cam bubble** for screen recordings: floating circle, rounded, or wide camera preview with hover controls, free dragging, and a corner drag-to-resize handle
- **Video & Devices panel** on the recording bar to switch camera, microphone, and audio output devices without leaving the capture overlay
- **Browser Studio (`⌘B`)** — opens a full local editor in your browser on demand while keeping the menu bar app lightweight:
  - **Photo Studio:** layers with selection and arrow-key nudging, inline canvas text editing, adjustments, straighten slider, filters, backgrounds and frames, blur, eyedropper with HEX/RGB readout, scroll-to-zoom, top-bar Copy button, and `?` shortcuts modal
  - **Video Studio:** on-device Apple Speech transcription, editable captions, automatic silence removal, zoom keyframes, speed and volume boost (0–200%), loop toggle, J/K/L shuttle controls, timeline hover timestamps, kept-duration readout, and export
- **Share links:** generate a LAN watch link (`/view/...`) while Studio is open, or explicitly upload an opt-in public share link from Browser Studio
- **Volume adjuster (0–200%)** in the native video editor, Browser Video Studio, and watch page — applied directly on MP4/MOV export

### Fixed & Faster
- Faster on-device OCR and Text mode shortcut activation (skips redundant CPU barcode detection when Vision succeeds and shows a quick reading indicator)
- Screenshot editor floats above other windows and spaces instead of opening behind apps
- Video mode area drag-selection is now reliable across displays and with menus open
- Added `Choxieshoot` packaging improvements: one-line `install.sh` with SHA-256 verification and quarantine removal, Homebrew cask (`Casks/choxieshoot.rb`), DMG Quick Start guide, `SHA256SUMS.txt`, and automated GitHub Releases

## 3.0

### New
- Click a window to capture it
- Copy text straight off the screen
- Choose what happens after a capture: edit, copy, save, or both with no window
- ⌘V, ⌃V or ↩ in the editor copies the picture and closes it
- Thumbnail in the corner after copying or saving. Click it to edit, drag it into another app
- Shortcuts for full screen, video, copy text and last area
- Record your Mac's sound, count down before recording, record smaller HEVC files
- Open at login, hide the Dock icon, save as JPEG, pick a save folder, save without being asked
- New look in Choxie green, with coral for video, in dark and light
- Intel Macs are supported

### Video editor
- New timeline with a filmstrip. Split anywhere, then remove or restore any piece
- The preview shows the crop and rotation as you will get them
- Undo and redo for every edit

### Fixed
- Dragging a trim handle or crop corner moved the whole window
- Cropping exported the wrong part of the picture (top and bottom were swapped)
- Rotating clockwise turned the video counter-clockwise
- Saving over the original file deleted the recording
- Exports that took longer than 60 seconds were cancelled
- ⌘Z in the video editor threw away every edit at once
- Microphone sound started late compared to the picture
- Recording a second display captured the wrong area
- Recording a screen that did not change gave a broken or shortened file
- Longer GIFs played too fast
- A new capture pushed earlier screenshots behind all other windows
- The selection screen only covered one display
- Closing an unsaved recording discarded it without asking
- Pixelate could leave small text as blank space instead of a mosaic

### Smaller
- The tests are no longer part of the app
