#!/usr/bin/env bash
# Build a portable Linux AppImage for WiFi Usage.
#
# Prerequisites (downloaded once into ~/tools/appimage):
#   appimagetool   https://github.com/AppImage/AppImageKit/releases/download/continuous/appimagetool-x86_64.AppImage
#   linuxdeploy    https://github.com/linuxdeploy/linuxdeploy/releases/download/continuous/linuxdeploy-x86_64.AppImage
#   squashfs-tools RPM extracted into ~/tools/squashfs-tools (provides mksquashfs)
#
# Both AppImages are extracted into ld/ and ai/ subdirectories before use.
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOLS_DIR="${APPDIR_TOOLS:-$HOME/tools/appimage}"
LINUXDEPLOY="$TOOLS_DIR/ld/squashfs-root/AppRun"
APPIMAGETOOL="$TOOLS_DIR/ai/squashfs-root/AppRun"
SQFS_TOOLS="${SQFS_TOOLS:-$HOME/tools/squashfs-tools}"
PATCHELF="${PATCHELF:-$HOME/tools/patchelf/patchelf}"
BUNDLE_DIR="$PROJECT_DIR/build/linux/x64/release/bundle"
APP_DIR="$PROJECT_DIR/build/appdir"
VERSION="$(grep '^version:' "$PROJECT_DIR/pubspec.yaml" | awk '{print $2}' | cut -d+ -f1)"

if [[ ! -x "$LINUXDEPLOY" || ! -x "$APPIMAGETOOL" ]]; then
  echo "appimagetool/linuxdeploy not found under $TOOLS_DIR" >&2
  exit 1
fi
if [[ ! -x "$SQFS_TOOLS/mksquashfs" ]]; then
  echo "mksquashfs not found at $SQFS_TOOLS" >&2
  exit 1
fi
if [[ ! -x "$PATCHELF" ]]; then
  echo "patchelf not found at $PATCHELF" >&2
  exit 1
fi

echo "==> Building Flutter release bundle"
(cd "$PROJECT_DIR" && flutter build linux --release)

echo "==> Populating AppDir"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/usr/bin" "$APP_DIR/usr/lib" \
         "$APP_DIR/usr/share/applications" \
         "$APP_DIR/usr/share/icons/hicolor/256x256/apps"
cp "$BUNDLE_DIR/wifi_usage" "$APP_DIR/usr/bin/"
cp -R "$BUNDLE_DIR/data" "$APP_DIR/usr/bin/"
# Kept adjacent while linuxdeploy scans dependencies, moved to usr/lib later.
cp -R "$BUNDLE_DIR/lib" "$APP_DIR/usr/bin/"
# Window icon loaded by the runner (next to the executable).
mkdir -p "$APP_DIR/usr/bin/resources"
cp "$PROJECT_DIR/linux/runner/resources/app_icon.png" \
   "$APP_DIR/usr/bin/resources/app_icon.png"
cp "$PROJECT_DIR/assets/app_icon_256.png" \
   "$APP_DIR/usr/share/icons/hicolor/256x256/apps/wifi_usage.png"
cp "$PROJECT_DIR/packaging/wifi_usage.desktop" \
   "$APP_DIR/usr/share/applications/wifi_usage.desktop"

echo "==> Deploying dependencies"
export ARCH=x86_64
export PATH="$TOOLS_DIR/ai/squashfs-root/usr/bin:$SQFS_TOOLS:$PATH"

"$LINUXDEPLOY" \
  --appdir "$APP_DIR" \
  --executable "$APP_DIR/usr/bin/wifi_usage" \
  --desktop-file "$APP_DIR/usr/share/applications/wifi_usage.desktop" \
  --icon-file "$APP_DIR/usr/share/icons/hicolor/256x256/apps/wifi_usage.png"

# linuxdeploy rewrites the executable's RUNPATH to $ORIGIN/../lib, but the
# Flutter embedder expects the original bundle layout (<exe>/lib). Restore it.
cp -R "$BUNDLE_DIR"/lib/*.so* "$APP_DIR/usr/bin/lib/"
"$PATCHELF" --set-rpath '$ORIGIN/lib' "$APP_DIR/usr/bin/wifi_usage"

echo "==> Creating AppImage"
OUTPUT="$PROJECT_DIR/build/wifi_usage-$VERSION-x86_64.AppImage"
rm -f "$OUTPUT"
"$APPIMAGETOOL" "$APP_DIR" "$OUTPUT"
chmod +x "$OUTPUT"

echo "==> Done: $OUTPUT"
