<div align="center">
  <img src="docs/icon.png" width="104" height="104" alt="Choxieshoot app icon">
  <h1>Choxieshoot</h1>
  <p><b>Screenshots, 60 fps screen recording, Face Cam, on-device OCR, and a local Browser Studio for Mac.</b><br>
  Native Objective-C · ~1.2 MB · ~10 MB idle RAM · Zero accounts, zero telemetry.</p>

  <p>
    <a href="https://github.com/Choxie77/Choxieshoot/releases/latest"><img src="https://img.shields.io/github/v/release/Choxie77/Choxieshoot?style=flat-square&color=20CBB3&label=release" alt="Latest release"></a>
    <a href="https://github.com/Choxie77/Choxieshoot/releases/latest"><img src="https://img.shields.io/github/downloads/Choxie77/Choxieshoot/total?style=flat-square&color=20CBB3&label=downloads" alt="Downloads"></a>
    <a href="#install"><img src="https://img.shields.io/badge/macOS-11%2B%20Universal-20CBB3?style=flat-square" alt="macOS 11+ Universal"></a>
    <a href="https://github.com/Choxie77/Choxieshoot/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/Choxie77/Choxieshoot/ci.yml?style=flat-square&color=20CBB3&label=CI" alt="CI status"></a>
    <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-FF6B4A?style=flat-square" alt="MIT license"></a>
  </p>

  <p>
    <a href="https://github.com/Choxie77/Choxieshoot/releases/latest/download/Choxieshoot.pkg"><b>⬇ Download Mac Installer (.pkg)</b></a>
    &nbsp;&middot;&nbsp;
    <a href="https://github.com/Choxie77/Choxieshoot/releases/latest/download/Choxieshoot.dmg">Download Disk Image (.dmg)</a>
    &nbsp;&middot;&nbsp;
    <a href="https://choxie77.github.io/Choxieshoot/">Website</a>
    &nbsp;&middot;&nbsp;
    <a href="#install">One-line Install</a>
  </p>

  <br>
  <img src="docs/demo.gif" width="860" alt="Choxieshoot v3.2 tour — Command Deck, Native Editor, Browser Photo Studio, and Video Studio">
</div>

<br>

| Installer size | Idle memory | Privacy | Architecture | Dependencies |
| :---: | :---: | :---: | :---: | :---: |
| **~1.2 MB** | **~10 MB** | **0 telemetry · 0 accounts** | **Apple silicon + Intel** | **Zero third-party libs** |

---

## Install

### Option 1 — Mac Installer (`.pkg`) · Easiest GUI
Works like an `.exe` setup wizard on Windows — double-click, press **Continue**, and it installs straight into **Applications**:

1. Download **[Choxieshoot.pkg](https://github.com/Choxie77/Choxieshoot/releases/latest/download/Choxieshoot.pkg)** and double-click it.
2. Because Choxieshoot is not signed with a paid Apple Developer ID, macOS may ask before opening an unsigned installer: **right-click → Open → Open**, or allow it in **System Settings → Privacy & Security → Open Anyway**.
3. Open **Choxieshoot** from Applications and allow **Screen Recording** when prompted.

### Option 2 — One-line Terminal install (zero Gatekeeper popups)
Downloads the latest release, verifies the SHA-256 checksum, strips macOS quarantine, installs to `/Applications`, and launches:

```bash
curl -fsSL https://raw.githubusercontent.com/Choxie77/Choxieshoot/main/install.sh | bash
```

### Option 3 — Disk Image (`.dmg`) or Homebrew Cask
- **DMG:** Download **[Choxieshoot.dmg](https://github.com/Choxie77/Choxieshoot/releases/latest/download/Choxieshoot.dmg)** and drag `Choxieshoot.app` into **Applications**.
- **Homebrew:**
  ```bash
  brew tap choxie77/choxieshoot https://github.com/Choxie77/Choxieshoot
  brew install --cask --no-quarantine choxieshoot
  ```

### Option 4 — Build from source
Requires only the Xcode Command Line Tools (`xcode-select --install`):

```bash
git clone --depth 1 https://github.com/Choxie77/Choxieshoot.git
cd Choxieshoot
./build.sh --install
```

<details>
<summary><b>Troubleshooting &amp; Uninstall</b></summary>

- After an update, macOS may ask for **Screen Recording** access again. If the toggle is already on and captures fail, click **"It is already on"** in the start window to reset it.
- To uninstall completely:
  ```bash
  curl -fsSL https://raw.githubusercontent.com/Choxie77/Choxieshoot/main/install.sh | bash -s -- --uninstall
  ```
</details>

---

## Features

### Instant Capture &amp; Native Editor
Press <kbd>⇧⌘2</kbd> anywhere. The screen freezes instantly so open menus and tooltips stay intact — drag an area, click a window, or copy text right off the screen using on-device **Apple Vision OCR**.

<p align="center">
  <img src="docs/editor.png" width="840" alt="Choxieshoot native screenshot editor with arrow, note, circle, and pixelated email">
</p>

- **Command Deck launcher** for instant access to Screenshots, Video, Full screen, Timed shot, Copy text (OCR), Edit video, and Studio Library
- Arrows, shapes, highlighter, text, numbered steps, spotlight, magnifier, pixelate, blur, and crop
- Eyedropper color picker with one-click HEX, RGB, HSB, and HSL copy
- Small-crop Vision OCR upscaling + QR/barcode reading straight from any region
- Press <kbd>⌘V</kbd> or <kbd>↩</kbd> to copy and close in one keystroke

<p align="center">
  <img src="docs/launcher.png" width="520" alt="Choxieshoot Command Deck launcher">
</p>

---

### 60 fps Screen Recording, Face Cam &amp; Timeline Trimmer
Record any display, window, or region at 60 fps with microphone, Mac sound, or both — plus a Loom-style **Face Cam bubble** you can switch between circle, rounded, and wide shapes, drag anywhere, and resize live from its corner handle.

<p align="center">
  <img src="docs/cut.gif" width="760" alt="Splitting a video twice on the timeline and removing the middle clip">
</p>

- **Video &amp; Devices panel** on the recording bar to switch camera, mic, and audio output on the fly
- Tight **A–V sync** engine with warm-started mic capture and sample-rate drift protection
- Split anywhere, remove or restore any segment, drag to crop (`16:9`, `9:16`, `1:1`, `4:5`, `4:3`), rotate, speed adjust, **volume boost (0–200%)**, and export as MP4 or animated GIF

---

### Local Browser Studio (`⌘B`)
Press <kbd>⌘B</kbd> in either editor to launch a full editing studio in your browser — on demand, on `127.0.0.1`, keeping the menu bar app tiny when idle. Starts in a calm **Simple** mode with a top-bar **Simple | Advanced** toggle for power users.

<table>
  <tr>
    <td width="50%" align="center">
      <img src="docs/studio-photo.png" alt="Choxieshoot Browser Photo Studio with Seafoam Mesh backdrop and 5-point tone curve"><br>
      <sub><b>Photo Studio</b> — layers, mockups, color looks, 5-point tone curve, smart snap guides, floating quick bar &amp; inline text editing</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/studio-video.png" alt="Choxieshoot Browser Video Studio with captions, ruler ticks, and filmstrip timeline"><br>
      <sub><b>Video Studio</b> — Apple Speech captions, silence removal, motion-blur zooms, timeline ruler ticks, hover scrubber &amp; watch links</sub>
    </td>
  </tr>
</table>

- **Instant `⌘K` Command Palette** across Library, Photo Studio, and Video Studio (`0 ms` open/close)
- **Precision ergonomics:** smart center snap guides, `⌥ + Drag` layer duplicate, `Space + Drag` canvas pan, `↺` non-default slider reset dots, `M` chapter marker pin, and **Reset cuts**
- **Share links:** copy a local Wi-Fi link (`/view/...`) while Studio is open, or explicitly click **Create public link** for a temporary hosted watch page at [`choxie77.github.io/Choxieshoot/watch/`](https://choxie77.github.io/Choxieshoot/watch/)

---

### Built to Feel Native
Two clear mode identities across the entire app — **Seafoam** for Screenshots and **Ember Coral** for Video — with grouped Settings cards, dark &amp; light themes, custom global hotkeys, and zero visual clutter.

<p align="center">
  <img src="docs/settings.png" width="840" alt="Choxieshoot grouped Settings cards for Screenshots (Seafoam) and Video (Ember Coral)">
</p>

---

<details>
<summary><b>Keyboard Shortcuts</b></summary>

| While selecting | |
|---|---|
| <kbd>Tab</kbd> / <kbd>1</kbd> <kbd>2</kbd> <kbd>3</kbd> | Switch between Screenshot, Video, and Text |
| <kbd>↩</kbd> or <kbd>F</kbd> | Full screen |
| <kbd>R</kbd> | Repeat last area |
| <kbd>C</kbd> <kbd>M</kbd> <kbd>A</kbd> | Toggle Face Cam, Microphone, Mac sound (video) |
| <kbd>,</kbd> | Open Video &amp; Devices panel (video) |

| In the native screenshot editor | |
|---|---|
| <kbd>⌘V</kbd> or <kbd>↩</kbd> | Copy and close |
| <kbd>⌘C</kbd> / <kbd>⌘S</kbd> | Copy / Save |
| <kbd>⇧⌘C</kbd> | Copy text with Vision OCR |
| <kbd>⌘B</kbd> | Open in Browser Photo Studio |
| <kbd>A</kbd> <kbd>R</kbd> <kbd>E</kbd> <kbd>T</kbd> <kbd>H</kbd> <kbd>B</kbd> <kbd>K</kbd> | Arrow, rectangle, ellipse, text, highlighter, redact, crop |
| <kbd>[</kbd> <kbd>]</kbd> | Stroke thinner / thicker |

| In the native video editor | |
|---|---|
| <kbd>Space</kbd> <kbd>←</kbd> <kbd>→</kbd> | Play / Pause, step one frame |
| <kbd>S</kbd> / <kbd>⌫</kbd> | Split at playhead / Remove or restore |
| <kbd>⇧</kbd> + drag on timeline | Remove that stretch |
| <kbd>I</kbd> <kbd>O</kbd> | Trim start or end to playhead |
| <kbd>C</kbd> <kbd>R</kbd> <kbd>M</kbd> | Crop, rotate, mute |
| <kbd>⌘B</kbd> | Open in Browser Video Studio |

| In Browser Studio | |
|---|---|
| <kbd>⌘K</kbd> | Open Command Palette |
| <kbd>⌘S</kbd> / <kbd>⌘C</kbd> | Save / Copy PNG (Photo Studio) |
| <kbd>Space</kbd> + drag | Pan canvas (Photo Studio) |
| <kbd>⌥</kbd> + drag | Duplicate layer (Photo Studio) |
| <kbd>M</kbd> / <kbd>J</kbd> <kbd>K</kbd> <kbd>L</kbd> | Add chapter / shuttle controls (Video Studio) |
| <kbd>?</kbd> | Full shortcut sheet |

</details>

## Privacy &amp; Architecture

- **100% local by default:** No accounts, no analytics, no telemetry, and no background network calls.
- **On-device AI:** Text recognition uses Apple Vision; Video Studio transcription uses Apple Speech.
- **On-demand server:** Browser Studio binds strictly to `127.0.0.1` only when opened. Nothing leaves your Mac unless you explicitly click **Create public link**.
- **Auditable codebase:** Plain Objective-C + vanilla HTML/CSS/JS with zero third-party dependencies. See [DESIGN.md](DESIGN.md) for the UI system and [CONTRIBUTING.md](CONTRIBUTING.md) for build/test instructions.

## License

MIT © [Choxie77](https://github.com/Choxie77/Choxieshoot) — if Choxieshoot saves you time, a ⭐ helps others discover it.
