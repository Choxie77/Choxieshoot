# Contributing

You need macOS and the Xcode Command Line Tools (`xcode-select --install`). There are no dependencies.

```bash
./build.sh             # build/Choxieshoot.app
./build.sh --install   # build, copy to /Applications, start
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
| `VideoPreviewWindow`, `VideoTimelineView`, `VideoCropOverlayView` | The video editor |
| `VideoEditorEngine` | Exports to MP4 and GIF |
| `TextRecognizer` | Reads text and QR codes, in a separate short-lived process |
| `ScreenPermission` | Finds out whether macOS lets the app see the screen |
| `ChoxieshootPreferences` | Every setting and its default |
| `CSTheme`, `CSControls` | Colours and the flat buttons, switches and menus |

## Ground rules

- **Keep it small.** No third-party libraries. If a change adds more than about 50 KB or raises idle memory, say why in the pull request.
- **Nothing goes online.** No network calls of any kind.
- **Colours come from `CSTheme`.** Green for screenshots, coral for video. No gradients, blur or glow.
- **Fixing a bug?** Add a check to `Tests/Tests.m` that fails without the fix.
- A custom view that handles dragging must return `NO` from `mouseDownCanMoveWindow`, or the window moves instead.
