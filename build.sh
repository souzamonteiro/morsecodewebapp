#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CORDOVA_DIR="$ROOT_DIR/cordova-android"
SOURCE_WWW_DIR="$ROOT_DIR/www"

SYNC_ONLY=false
INSTALL=true
ANDROID_ARGS=()

for arg in "$@"; do
  case "$arg" in
    --sync-only)
      SYNC_ONLY=true
      ;;
    --no-install)
      INSTALL=false
      ;;
    *)
      ANDROID_ARGS+=("$arg")
      ;;
  esac
done

if [[ ! -d "$SOURCE_WWW_DIR" ]]; then
  echo "[build] source directory not found: $SOURCE_WWW_DIR"
  exit 1
fi

if [[ ! -d "$CORDOVA_DIR" ]]; then
  echo "[build] cordova directory not found: $CORDOVA_DIR"
  exit 1
fi

echo "[build] syncing www into Cordova wrapper"
(
  cd "$CORDOVA_DIR"
  npm run sync:www
)

echo "[build] sync completed"

if [[ "$SYNC_ONLY" == "true" ]]; then
  echo "[build] --sync-only enabled, skipping android build"
  exit 0
fi

# Bundle builds (AAB) cannot be installed directly via adb
IS_BUNDLE=false
for arg in "${ANDROID_ARGS[@]}"; do
  if [[ "$arg" == "--bundle" ]]; then
    IS_BUNDLE=true
    break
  fi
done

if [[ "$INSTALL" == "true" && "$IS_BUNDLE" == "false" ]]; then
  HAS_INSTALL=false
  for arg in "${ANDROID_ARGS[@]}"; do
    if [[ "$arg" == "--install" ]]; then
      HAS_INSTALL=true
      break
    fi
  done
  if [[ "$HAS_INSTALL" == "false" ]]; then
    ANDROID_ARGS+=("--install")
  fi
fi

echo "[build] running android build script"
(
  cd "$CORDOVA_DIR"
  bash ./scripts/android-build.sh --skip-sync "${ANDROID_ARGS[@]}"
)

echo "[build] done"
