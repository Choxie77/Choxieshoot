#!/usr/bin/env bash
# Easy installer for Choxieshoot on macOS.
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/Choxie77/Choxieshoot/main/install.sh | bash
#   bash install.sh [--version v3.1] [--dir /Applications] [--no-open] [--uninstall]
set -euo pipefail

REPO="Choxie77/Choxieshoot"
APP_NAME="Choxieshoot"
BUNDLE_ID="com.choxieshoot.app"
INSTALL_DIR="/Applications"
VERSION="latest"
OPEN_AFTER=1
UNINSTALL=0

usage() {
  cat << 'EOF'
Choxieshoot installer for macOS 11+

Options:
  --version <tag>   Install a specific release tag (e.g. v3.1). Default: latest
  --dir <path>      Install folder. Default: /Applications
  --no-open         Do not launch Choxieshoot after installing
  --uninstall       Quit and remove Choxieshoot from the install folder
  -h, --help        Show this help message
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --version)
      [ $# -ge 2 ] || { echo "Error: --version requires a tag (e.g. v3.1)." >&2; exit 1; }
      VERSION="$2"
      shift 2
      ;;
    --dir)
      [ $# -ge 2 ] || { echo "Error: --dir requires a path." >&2; exit 1; }
      INSTALL_DIR="$2"
      shift 2
      ;;
    --no-open)
      OPEN_AFTER=0
      shift
      ;;
    --uninstall)
      UNINSTALL=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [ "$(uname -s)" != "Darwin" ]; then
  echo "Error: Choxieshoot only runs on macOS." >&2
  exit 1
fi

MACOS_VER="$(sw_vers -productVersion)"
MACOS_MAJOR="${MACOS_VER%%.*}"
if [ "$MACOS_MAJOR" -lt 11 ]; then
  echo "Error: Choxieshoot requires macOS 11 (Big Sur) or later. Found macOS ${MACOS_VER}." >&2
  exit 1
fi

TARGET_APP="${INSTALL_DIR%/}/${APP_NAME}.app"

run_with_perm() {
  if [ -d "$INSTALL_DIR" ] && [ -w "$INSTALL_DIR" ]; then
    "$@"
  elif [ ! -e "$INSTALL_DIR" ] && [ -w "$(dirname "$INSTALL_DIR")" ]; then
    "$@"
  else
    sudo "$@"
  fi
}

quit_app() {
  osascript -e "tell application id \"${BUNDLE_ID}\" to quit" >/dev/null 2>&1 || true
  for _ in 1 2 3 4 5 6; do
    if ! pgrep -x "$APP_NAME" >/dev/null 2>&1; then
      return 0
    fi
    sleep 0.3
  done
}

if [ "$UNINSTALL" -eq 1 ]; then
  echo "==> Uninstalling ${APP_NAME} from ${INSTALL_DIR}"
  quit_app
  if [ -d "$TARGET_APP" ]; then
    run_with_perm rm -rf "$TARGET_APP"
    echo "    Removed ${TARGET_APP}"
  else
    echo "    ${TARGET_APP} was not found."
  fi
  echo "    To also remove saved preferences, run:"
  echo "    defaults delete ${BUNDLE_ID}"
  exit 0
fi

if [ "$VERSION" = "latest" ]; then
  BASE_URL="https://github.com/${REPO}/releases/latest/download"
else
  case "$VERSION" in
    v*) TAG="$VERSION" ;;
    *) TAG="v${VERSION}" ;;
  esac
  BASE_URL="https://github.com/${REPO}/releases/download/${TAG}"
fi

TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

ZIP_PATH="${TMPDIR}/${APP_NAME}.zip"
SUMS_PATH="${TMPDIR}/SHA256SUMS.txt"

echo "==> Downloading ${APP_NAME} (${VERSION})"
curl -fL --progress-bar "${BASE_URL}/${APP_NAME}.zip" -o "$ZIP_PATH"

if curl -fsSL "${BASE_URL}/SHA256SUMS.txt" -o "$SUMS_PATH" 2>/dev/null; then
  EXPECTED_SHA="$(awk -v f="${APP_NAME}.zip" '$2 == f || $2 == "*" f { print $1; exit }' "$SUMS_PATH")"
  if [ -n "$EXPECTED_SHA" ]; then
    ACTUAL_SHA="$(shasum -a 256 "$ZIP_PATH" | awk '{ print $1 }')"
    if [ "$ACTUAL_SHA" != "$EXPECTED_SHA" ]; then
      echo "Error: SHA-256 checksum mismatch for ${APP_NAME}.zip!" >&2
      echo "  Expected: ${EXPECTED_SHA}" >&2
      echo "  Actual:   ${ACTUAL_SHA}" >&2
      exit 1
    fi
    echo "    Verified SHA-256 checksum"
  fi
else
  echo "    Note: SHA256SUMS.txt not published for this release; skipping checksum verification."
fi

echo "==> Extracting ${APP_NAME}.app"
ditto -x -k "$ZIP_PATH" "$TMPDIR/unpacked"
EXTRACTED_APP="${TMPDIR}/unpacked/${APP_NAME}.app"
if [ ! -d "$EXTRACTED_APP" ]; then
  echo "Error: ${APP_NAME}.app not found inside downloaded archive." >&2
  exit 1
fi

quit_app

echo "==> Installing to ${TARGET_APP}"
if [ ! -d "$INSTALL_DIR" ]; then
  run_with_perm mkdir -p "$INSTALL_DIR"
fi
if [ -e "$TARGET_APP" ]; then
  run_with_perm rm -rf "$TARGET_APP"
fi
run_with_perm ditto "$EXTRACTED_APP" "$TARGET_APP"
run_with_perm xattr -dr com.apple.quarantine "$TARGET_APP" 2>/dev/null || true

INSTALLED_VERSION="$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "${TARGET_APP}/Contents/Info.plist" 2>/dev/null || echo "unknown")"
echo "==> Installed ${APP_NAME} ${INSTALLED_VERSION} at ${TARGET_APP}"
echo "    On first capture, allow Screen Recording access in System Settings -> Privacy & Security."

if [ "$OPEN_AFTER" -eq 1 ]; then
  open "$TARGET_APP"
fi
