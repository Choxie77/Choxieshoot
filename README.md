# Choxieshoot

Screenshots, screen recording, face cam, and a local browser studio for Mac. The DMG is about 1.1 MB (850 KB ZIP), it uses roughly 10 MB of memory while waiting in the menu bar, and it runs locally on your computer with zero accounts or telemetry.

[![Release](https://img.shields.io/github/v/release/Choxie77/Choxieshoot?color=28A291&label=release)](https://github.com/Choxie77/Choxieshoot/releases/latest)
[![CI](https://github.com/Choxie77/Choxieshoot/actions/workflows/ci.yml/badge.svg)](https://github.com/Choxie77/Choxieshoot/actions/workflows/ci.yml)
[![macOS 11+](https://img.shields.io/badge/macOS-11%2B-28A291)](#install)
[![MIT](https://img.shields.io/badge/license-MIT-28A291)](LICENSE)

**[Download Choxieshoot.dmg](https://github.com/Choxie77/Choxieshoot/releases/latest/download/Choxieshoot.dmg)** (Apple silicon and Intel, macOS 11 or later)

![A screenshot open in the editor, with an arrow, a note, a circled time and a pixelated email address](docs/editor.png)

## Install

### Option 1 — One-line install (easiest)

Skips the macOS Gatekeeper warning, verifies the SHA-256 checksum, installs to `/Applications`, and opens the app:

```bash
curl -fsSL https://raw.githubusercontent.com/Choxie77/Choxieshoot/main/install.sh | bash
```

### Option 2 — Download the DMG

1. Download **[Choxieshoot.dmg](https://github.com/Choxie77/Choxieshoot/releases/latest/download/Choxieshoot.dmg)** (or pick a release from [Releases](https://github.com/Choxie77/Choxieshoot/releases/latest)) and drag `Choxieshoot.app` into **Applications**.
2. Open it. Because Choxieshoot is not signed with a paid Apple Developer ID, macOS may say it cannot check the app. Go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.
3. Allow **Screen Recording** when asked, then click **Restart** in the app.

### Option 3 — Homebrew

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

After an update, macOS may ask for Screen Recording permission again. If the toggle is already on and captures still fail, click **"It is already on"** in the start window to reset it.

**Uninstall:**

```bash
curl -fsSL https://raw.githubusercontent.com/Choxie77/Choxieshoot/main/install.sh | bash -s -- --uninstall
```

## Take a screenshot

Press <kbd>⇧⌘2</kbd> anywhere. Drag an area, or click a window to capture exactly that window. The screen freezes first, so open menus and tooltips stay in the picture.

- Hold <kbd>Space</kbd> while dragging to move the selection, <kbd>⇧</kbd> to keep it square
- The editor floats above other windows and spaces so your capture never gets lost behind apps
- Arrows, shapes, highlighter, text, numbered steps, spotlight, magnifier, pixelate, blur, crop
- Pick a colour off the screen and copy it as HEX, RGB, HSB or HSL
- Copy text straight off the screen — including from images and videos — plus QR codes, using fast on-device Vision OCR

Press <kbd>⌘V</kbd> or <kbd>↩</kbd> to copy the picture and close the editor in one go.

## Record the screen with Face Cam

![Splitting a recording twice and removing the piece in the middle](docs/cut.gif)

Record any area at 60 fps with your microphone, your Mac's sound, or both — plus a Loom-style **Face Cam bubble**:

- Toggle the floating camera bubble from the video bar and switch between circle, rounded, and wide shapes
- Drag the bubble anywhere on screen and drag its corner handle to resize it live
- Open the **Video & Devices** panel on the capture bar to pick your camera, microphone, and audio output device

When you stop, the video opens in the native editor:

- Split anywhere and remove any piece, including from the middle. Removed pieces can be restored
- Drag a crop box, or pick 16:9, 9:16, 1:1, 4:5 or 4:3
- Rotate, change speed, adjust **volume (0–200%)**, mute, or copy a single frame
- Save as MP4, export a GIF, or copy the file and paste it into a chat
- Undo and redo everything, one step at a time

You can open any MP4 or MOV in it too.

## Browser Studio (`⌘B`)

Press <kbd>⌘B</kbd> (or click **Studio**) in either editor to open a full editing workspace in your browser. The local server starts only when you open Studio, so the menu bar app stays tiny when idle.

- **Photo Studio:** layers with selection and arrow-key nudging, inline canvas text editing, adjustments, straighten, filters, rounded frames and backgrounds, blur, eyedropper with HEX/RGB readout, scroll-to-zoom, 1-click copy, and keyboard shortcuts (`?`).
- **Video Studio:** on-device Apple Speech transcription, editable captions, automatic silence removal, zoom keyframes, speed and volume boost (0–200%), loop preview, J/K/L shuttle controls, and export.
- **Share links:** generate a LAN watch link (`/view/...`) for people on your Wi-Fi while Studio is open, or explicitly click **Create public link** if you want a shareable web link.

## Make it work your way

<img src="docs/settings.png" width="440" align="right" alt="The screenshot settings">

Choose what happens after a capture: open the editor, copy it, save it, or copy and save with no window at all. A small thumbnail shows up in the corner — click it to edit, or drag it into another app.

Every action can have its own shortcut: area, full screen, video, copy text, and the last area again.

Runs from the menu bar, can open at login, and comes in dark and light themes.

<br clear="right">

## Shortcuts

| While selecting | |
|---|---|
| <kbd>Tab</kbd> | Switch between screenshot, video and text |
| <kbd>↩</kbd> or <kbd>F</kbd> | Full screen |
| <kbd>R</kbd> | Last area again |
| <kbd>M</kbd> <kbd>A</kbd> | Microphone, Mac sound (video) |
| <kbd>C</kbd> | Toggle Face Cam bubble (video) |

| In the screenshot editor | |
|---|---|
| <kbd>⌘V</kbd> or <kbd>↩</kbd> | Copy and close |
| <kbd>⌘C</kbd> <kbd>⌘S</kbd> | Copy, save |
| <kbd>⇧⌘C</kbd> | Read the text in the picture |
| <kbd>⌘B</kbd> | Open in Browser Photo Studio |
| <kbd>A</kbd> <kbd>R</kbd> <kbd>E</kbd> <kbd>T</kbd> <kbd>H</kbd> <kbd>B</kbd> <kbd>K</kbd> | Arrow, rectangle, ellipse, text, highlighter, redact, crop |
| <kbd>[</kbd> <kbd>]</kbd> | Thinner, thicker |

| In the video editor | |
|---|---|
| <kbd>Space</kbd> <kbd>←</kbd> <kbd>→</kbd> | Play, step one frame |
| <kbd>S</kbd> | Split at the playhead |
| <kbd>⌫</kbd> | Remove or restore the selected piece |
| <kbd>⇧</kbd> + drag on the timeline | Remove that stretch |
| <kbd>I</kbd> <kbd>O</kbd> | Trim the start or end to the playhead |
| <kbd>C</kbd> <kbd>R</kbd> <kbd>M</kbd> | Crop, rotate, mute |
| <kbd>⌘B</kbd> | Open in Browser Video Studio |

In Browser Studio, press <kbd>?</kbd> anytime to view the full shortcut sheet (including <kbd>J</kbd>/<kbd>K</kbd>/<kbd>L</kbd> shuttle keys in Video Studio). Rest the pointer on any native button, or right-click it, to see what it does.

## Privacy

Choxieshoot has no accounts, no analytics, no telemetry, and no background network calls. Captures, settings, OCR (Apple Vision), and Video Studio transcription (Apple Speech) all run locally on your Mac.

Browser Studio serves its editing interface strictly on `127.0.0.1` (your Mac only). Nothing leaves your computer unless you explicitly click **Create public link** in Browser Studio. You can audit the full source in [`Choxieshoot/`](Choxieshoot) — plain Objective-C and vanilla HTML/CSS/JS with zero third-party dependencies.

## Contributing

Bug reports and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for the code layout and test instructions.

If Choxieshoot saves you time, a star helps other people find it.

[MIT license](LICENSE)
