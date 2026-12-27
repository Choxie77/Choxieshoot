#!/bin/bash
# Builds Choxieshoot.app. Needs only the Xcode Command Line Tools.
#
#   ./build.sh             build/Choxieshoot.app for Apple silicon and Intel
#   ./build.sh --install   the same, then put it in /Applications and start it
#   ./build.sh --release   the same, plus the .dmg and .zip that go on GitHub
#   ./build.sh --test      build and run the tests
set -euo pipefail
cd "$(dirname "$0")"

APP="Choxieshoot"
BUNDLE="build/${APP}.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Choxieshoot/Info.plist)
MODE="${1:-}"
export COPYFILE_DISABLE=1

FLAGS=(-fobjc-arc -Wall -Wno-deprecated-declarations -mmacosx-version-min=11.0 -I Choxieshoot)
LIBS=(-framework Cocoa -framework Carbon -framework QuartzCore -framework CoreImage -framework Vision
      -framework AVFoundation -framework CoreAudio -framework CoreMedia -framework CoreVideo -framework ImageIO
      -framework UniformTypeIdentifiers -weak_framework ScreenCaptureKit -weak_framework ServiceManagement -weak_framework Speech)

mkdir -p build
# Sources only, never the "._" files macOS leaves on external drives.
SOURCES=()
for file in Choxieshoot/*.m; do SOURCES+=("$file"); done

# Compiles every source given on stdin into $1, several at a time.
compile() {
  local out="$1"; shift
  mkdir -p "$out"
  tr '\n' '\0' | xargs -0 -P "$(sysctl -n hw.ncpu)" -I{} sh -c '
    out="$1"; file="$2"; shift 2
    clang "$@" -c "$file" -o "$out/$(basename "$file" .m).o"' sh "$out" {} "${FLAGS[@]}" "$@"
}

OBJECTS=$(mktemp -d)
STAGE=$(mktemp -d)
trap 'rm -rf "$OBJECTS" "$STAGE"' EXIT

if [ "$MODE" = "--test" ]; then
  echo "==> Building tests"
  { printf '%s\n' "${SOURCES[@]}" | grep -v '/main.m$'; echo Tests/Tests.m; } | compile "$OBJECTS/test" -O1 -g
  clang "$OBJECTS"/test/*.o "${LIBS[@]}" -mmacosx-version-min=11.0 -o build/ChoxieshootTests
  shift
  if [ $# -gt 0 ]; then build/ChoxieshootTests "$@"; exit; fi
  # Groups that do not get in each other's way run side by side.
  build/ChoxieshootTests export recorder cuts > "$OBJECTS/a.log" 2>&1 & A=$!
  build/ChoxieshootTests draw textedit save memory ocr > "$OBJECTS/b.log" 2>&1 & B=$!
  build/ChoxieshootTests copy videoeditor overlay captureflow settings ocrcancel facecam studio uipolish > "$OBJECTS/c.log" 2>&1 & C=$!
  STATUS=0
  for job in $A $B $C; do wait "$job" || STATUS=1; done
  cat "$OBJECTS"/?.log
  exit $STATUS
fi

echo "==> Compiling ${APP} ${VERSION}"
# Assembled in a temporary folder: external drives add hidden "._" files that break the signature.
STAGED="$STAGE/$APP.app"
mkdir -p "$STAGED/Contents/MacOS" "$STAGED/Contents/Resources"
for arch in arm64 x86_64; do
  printf '%s\n' "${SOURCES[@]}" | compile "$OBJECTS/$arch" -Oz -flto -arch "$arch"
  clang -flto -Oz -arch "$arch" -mmacosx-version-min=11.0 -Wl,-dead_strip "$OBJECTS/$arch"/*.o "${LIBS[@]}" -o "$OBJECTS/$APP-$arch"
done
lipo -create "$OBJECTS/$APP-arm64" "$OBJECTS/$APP-x86_64" -output "$STAGED/Contents/MacOS/$APP"
strip -x "$STAGED/Contents/MacOS/$APP" 2>/dev/null
cat Choxieshoot/Info.plist > "$STAGED/Contents/Info.plist"
cat Choxieshoot/AppIcon.icns > "$STAGED/Contents/Resources/AppIcon.icns"
if [ -d "Choxieshoot/Studio" ]; then
  mkdir -p "$STAGED/Contents/Resources/Studio"
  for asset in Choxieshoot/Studio/*; do
    base="$(basename "$asset")"
    case "$base" in
      ._*|.DS_Store) continue ;;
    esac
    [ -f "$asset" ] && cp "$asset" "$STAGED/Contents/Resources/Studio/$base"
  done
fi
printf 'APPL????' > "$STAGED/Contents/PkgInfo"
codesign --force --sign "${CODESIGN_IDENTITY:--}" ${CODESIGN_IDENTITY:+--options runtime --timestamp} "$STAGED" 2>/dev/null
codesign --verify --strict "$STAGED"
rm -rf "$BUNDLE"
ditto --norsrc --noextattr "$STAGED" "$BUNDLE"

if [ "$MODE" = "--release" ]; then
  echo "==> Packaging"
  rm -f "build/$APP.dmg" "build/$APP.zip" "build/SHA256SUMS.txt"
  (cd "$STAGE" && ditto -c -k --keepParent "$APP.app" "$APP.zip")
  mv "$STAGE/$APP.zip" "build/$APP.zip"
  ln -s /Applications "$STAGE/Applications"
  cat > "$STAGE/Read Me First.txt" << 'EOF'
Choxieshoot for Mac
===================

1. Drag Choxieshoot.app into the Applications folder.
2. Open Choxieshoot from Applications.
   Because Choxieshoot is not signed with a paid Apple Developer ID, macOS may
   say it cannot verify the app. Go to:
   System Settings -> Privacy & Security -> scroll down -> click "Open Anyway".

   Want to skip that warning completely? Run this in Terminal instead:
   curl -fsSL https://raw.githubusercontent.com/Choxie77/Choxieshoot/main/install.sh | bash

3. Allow Screen Recording access when prompted, then restart Choxieshoot.

Source, releases & help: https://github.com/Choxie77/Choxieshoot
EOF
  hdiutil create -volname "$APP" -srcfolder "$STAGE" -ov -format ULFO "build/$APP.dmg" >/dev/null
  (cd build && shasum -a 256 "$APP.dmg" "$APP.zip" | tee SHA256SUMS.txt)
  echo "    DMG: $(stat -f %z "build/$APP.dmg") bytes  ZIP: $(stat -f %z "build/$APP.zip") bytes"
fi

if [ "$MODE" = "--install" ]; then
  echo "==> Installing to /Applications"
  osascript -e "tell application id \"com.choxieshoot.app\" to quit" >/dev/null 2>&1 || true
  sleep 1
  rm -rf "/Applications/$APP.app"
  ditto "$STAGE/$APP.app" "/Applications/$APP.app"
  xattr -dr com.apple.quarantine "/Applications/$APP.app" 2>/dev/null || true
  open "/Applications/$APP.app"
  echo "    macOS may ask for Screen Recording access again after an update."
fi

echo "==> $BUNDLE ($(du -sk "$STAGE/$APP.app" | cut -f1) KB)"
