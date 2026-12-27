# Contributing

You need macOS and the Xcode Command Line Tools (`xcode-select --install`). There are no third-party dependencies.

```bash
./build.sh             # build/Choxieshoot.app
./build.sh --install   # build, copy to /Applications, clear quarantine, start
./build.sh --release   # build + Choxieshoot.dmg, Choxieshoot.zip, SHA256SUMS.txt
./build.sh --test      # run the tests, about 15 seconds
./build.sh --test live # also records the real screen; needs Screen Recording access for your terminal
```

The tests open windows and use the clipboard for a moment. They put the clipboard back afterwards.

## Where things are

| File | What it does |
|---|---|
| `AppDelegate` | Menus, shortcuts, and what happens before and after a capture |
| `CaptureOverlay` | The dimmed selection screen |
| `EditorWindow`, `CanvasView`, `ToolbarView` | The screenshot editor and its drawing tools |
| `VideoRecorder`, `RecordingControlWindow` | Recording, and the bar shown meanwhile |
| `CSMediaDevices` | Lists and switches cameras, microphones, and audio output devices |
| `FaceCamBubbleWindow` | Floating draggable/resizable Face Cam bubble and hover controls |
| `CSVideoSettingsPanel` | Video & Devices HUD panel on the recording overlay |
| `VideoPreviewWindow`, `VideoTimelineView`, `VideoCropOverlayView` | The native video editor |
| `VideoEditorEngine` | Exports to MP4 and GIF (cuts, crop, rotate, speed, volume) |
| `CSStudioServer`, `Choxieshoot/Studio/` | On-demand local Browser Photo & Video Studio and watch page |
| `TextRecognizer` | Reads text and QR codes, in a separate short-lived process |
| `ScreenPermission` | Finds out whether macOS lets the app see the screen |
| `ChoxieshootPreferences` | Every setting and its default |
| `CSTheme`, `CSControls` | Colours and the flat buttons, switches and menus |

## Ground rules

- **Keep it small.** No third-party libraries. Keep `build/Choxieshoot.dmg` under 1.5 MB (`1572864` bytes). If a change adds more than about 50 KB or raises idle memory, say why in the pull request.
- **No unsolicited network calls.** Everything runs locally by default. Any network request must be an explicit, opt-in user action.
- **Colours come from `CSTheme`.** Green for screenshots, coral for video. No gradients, blur or glow in the native app.
- **Fixing a bug?** Add a check to `Tests/Tests.m` that fails without the fix.
- A custom view that handles dragging must return `NO` from `mouseDownCanMoveWindow`, or the window moves instead.
