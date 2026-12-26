# Choxieshoot

Screenshots and screen recording for Mac. The download is under 1 MB, it uses about 10 MB of memory while it waits in the menu bar, and nothing you capture leaves your computer.

[![Release](https://img.shields.io/github/v/release/Choxie77/Choxieshoot?color=28A291&label=release)](https://github.com/Choxie77/Choxieshoot/releases/latest)
[![CI](https://github.com/Choxie77/Choxieshoot/actions/workflows/ci.yml/badge.svg)](https://github.com/Choxie77/Choxieshoot/actions/workflows/ci.yml)
[![macOS 11+](https://img.shields.io/badge/macOS-11%2B-28A291)](#install)
[![MIT](https://img.shields.io/badge/license-MIT-28A291)](LICENSE)

**[Download for Mac](https://github.com/Choxie77/Choxieshoot/releases/latest)** (Apple silicon and Intel, macOS 11 or later)

![A screenshot open in the editor, with an arrow, a note, a circled time and a pixelated email address](docs/editor.png)

## Take a screenshot

Press <kbd>⇧⌘2</kbd> anywhere. Drag an area, or click a window to get exactly that window. The screen freezes first, so open menus and tooltips stay in the picture.

- Hold <kbd>Space</kbd> while dragging to move the selection, <kbd>⇧</kbd> to keep it square
- Arrows, shapes, highlighter, text, numbered steps, spotlight, magnifier, pixelate, blur, crop
- Pick a colour off the screen and copy it as HEX, RGB, HSB or HSL
- Copy text straight off the screen, including from images and videos, plus QR codes

Press <kbd>⌘V</kbd> or <kbd>↩</kbd> to copy the picture and close the editor in one go. Then paste it where you were.

## Record the screen, then cut the boring parts

![Splitting a recording twice and removing the piece in the middle](docs/cut.gif)

Record any area at 60 fps with your microphone, your Mac's sound, or both. When you stop, the video opens in an editor:

- Split anywhere and remove any piece, including from the middle. Removed pieces can be restored
- Drag a crop box, or pick 16:9, 9:16, 1:1, 4:5 or 4:3
- Rotate, change the speed, mute, copy a single frame
- Save as MP4, export a GIF, or copy the file and paste it into a chat
- Undo everything, one step at a time

You can open any MP4 or MOV in it too.

## Make it work your way

<img src="docs/settings.png" width="440" align="right" alt="The screenshot settings">

Choose what happens after a capture: open the editor, copy it, save it, or copy and save with no window at all. A small thumbnail shows up in the corner. Click it to edit, or drag it into another app.

Every action can have its own shortcut: area, full screen, video, copy text, and the last area again.

It runs from the menu bar and can open at login. There is a dark and a light look.

<br clear="right">

## Install

1. Download `Choxieshoot.dmg` from the [latest release](https://github.com/Choxie77/Choxieshoot/releases/latest) and drag the app into Applications.
2. Open it. macOS will say it cannot check the app, because it is not signed with a paid Apple developer account. Go to System Settings → Privacy & Security, scroll down, and click **Open Anyway**.
3. Allow Screen Recording when asked, then click Restart in the app.

After an update macOS may ask for Screen Recording again. If the switch is already on and captures still do not work, click "It is already on" in the start window to reset it.

### Or build it yourself

You need the Xcode Command Line Tools (`xcode-select --install`) and nothing else.

```bash
git clone --depth 1 https://github.com/Choxie77/Choxieshoot.git
cd Choxieshoot
./build.sh --install
```

## Shortcuts

| While selecting | |
|---|---|
| <kbd>Tab</kbd> | Switch between screenshot, video and text |
| <kbd>↩</kbd> or <kbd>F</kbd> | Full screen |
| <kbd>R</kbd> | Last area again |
| <kbd>M</kbd> <kbd>A</kbd> | Microphone, Mac sound (video) |

| In the screenshot editor | |
|---|---|
| <kbd>⌘V</kbd> or <kbd>↩</kbd> | Copy and close |
| <kbd>⌘C</kbd> <kbd>⌘S</kbd> | Copy, save |
| <kbd>⇧⌘C</kbd> | Read the text in the picture |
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

Rest the pointer on any button, or right-click it, to see what it does.

## Privacy

The app has no network code. There is no account, no analytics and no upload. Text recognition uses Apple's Vision framework on your Mac. You can check: the source is in [`Choxieshoot/`](Choxieshoot), plain Objective-C with no dependencies.

## Contributing

Bug reports and pull requests are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) explains how the code is laid out and how to run the tests. If something captured or exported wrong, the macOS version and the steps are the most useful things to include.

If Choxieshoot saves you time, a star helps other people find it.

[MIT license](LICENSE)
