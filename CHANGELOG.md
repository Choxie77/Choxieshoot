# Changelog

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
