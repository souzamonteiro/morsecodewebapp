#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CORDOVA_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SOURCE_WWW_DIR="$(cd "$CORDOVA_DIR/../www" && pwd)"
TARGET_WWW_DIR="$CORDOVA_DIR/www"
PLATFORM_ASSETS_DIR="$CORDOVA_DIR/platforms/android/app/src/main/assets/www"
PLATFORM_WWW_DIR="$CORDOVA_DIR/platforms/android/platform_www"

echo "[sync] source: $SOURCE_WWW_DIR"

echo "[sync] updating cordova www"
rm -rf "$TARGET_WWW_DIR"
mkdir -p "$TARGET_WWW_DIR"
cp -a "$SOURCE_WWW_DIR/." "$TARGET_WWW_DIR/"

if [[ -d "$CORDOVA_DIR/platforms/android" ]]; then
  echo "[sync] updating android packaged assets"
  rm -rf "$PLATFORM_ASSETS_DIR"
  mkdir -p "$PLATFORM_ASSETS_DIR"
  cp -a "$SOURCE_WWW_DIR/." "$PLATFORM_ASSETS_DIR/"

  if [[ -d "$PLATFORM_WWW_DIR" ]]; then
    echo "[sync] restoring generated Cordova runtime files"
    cp -a "$PLATFORM_WWW_DIR/." "$PLATFORM_ASSETS_DIR/"
  else
    echo "[sync] warning: platform_www not found, Cordova runtime files were not restored"
  fi
fi

echo "[sync] done"
