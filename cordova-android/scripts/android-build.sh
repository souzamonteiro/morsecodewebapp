#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CORDOVA_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ANDROID_DIR="$CORDOVA_DIR/platforms/android"
APK_PATH="$ANDROID_DIR/app/build/outputs/apk/debug/app-debug.apk"
APK_RELEASE_PATH="$ANDROID_DIR/app/build/outputs/apk/release/app-release.apk"
AAB_RELEASE_PATH="$ANDROID_DIR/app/build/outputs/bundle/release/app-release.aab"
DEFAULT_KEYSTORE_PROPS="${HOME}/.android-keystores/morsecode-keystore.properties"
EXPECTED_SHA256="${EXPECTED_RELEASE_SHA256:-}"
APP_ID="com.souzamonteiro.morsecode"

if [[ -z "${ANDROID_HOME:-}" && -d "${HOME}/Android/Sdk" ]]; then
  export ANDROID_HOME="${HOME}/Android/Sdk"
fi
if [[ -n "${ANDROID_HOME:-}" ]]; then
  export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-$ANDROID_HOME}"
  export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"
fi

to_windows_path() {
  local p="$1"
  if [[ "$p" =~ ^/([a-zA-Z])/(.*)$ ]]; then
    local drive="${BASH_REMATCH[1]}"
    local rest="${BASH_REMATCH[2]}"
    drive="$(echo "$drive" | tr '[:lower:]' '[:upper:]')"
    echo "$drive:/$rest"
    return
  fi
  echo "$p"
}

INSTALL=false
CLEAR_DATA=true
LAUNCH_APP=true
RELEASE=false
PACKAGE_TYPE="apk"
SKIP_SYNC=false
KEYSTORE_PROPS="${KEYSTORE_PROPERTIES:-$DEFAULT_KEYSTORE_PROPS}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --install)
      INSTALL=true
      shift
      ;;
    --no-clear-data)
      CLEAR_DATA=false
      shift
      ;;
    --no-launch)
      LAUNCH_APP=false
      shift
      ;;
    --release)
      RELEASE=true
      shift
      ;;
    --bundle)
      PACKAGE_TYPE="bundle"
      RELEASE=true
      shift
      ;;
    --skip-sync)
      SKIP_SYNC=true
      shift
      ;;
    --keystore-properties)
      if [[ $# -lt 2 ]]; then
        echo "Missing value for --keystore-properties"
        exit 1
      fi
      KEYSTORE_PROPS="$2"
      shift 2
      ;;
    *)
      echo "Unknown argument: $1"
      echo "Usage: $0 [--install] [--release] [--bundle] [--skip-sync] [--keystore-properties <path>] [--no-clear-data] [--no-launch]"
      exit 1
      ;;
  esac
done

if [[ "$PACKAGE_TYPE" == "bundle" && "$INSTALL" == "true" ]]; then
  echo "--install is not supported with --bundle (AAB cannot be installed directly)."
  exit 1
fi

if [[ "$SKIP_SYNC" != "true" ]]; then
  "$SCRIPT_DIR/sync-www.sh"
fi

if [[ ! -d "$ANDROID_DIR" ]]; then
  echo "Android platform not found. Run: npx cordova platform add android"
  exit 1
fi

KEYTOOL_BIN="$(command -v keytool || true)"

if [[ -z "$KEYTOOL_BIN" ]]; then
  echo "keytool not found in PATH. Set JAVA_HOME or install a JDK with keytool."
  exit 1
fi

echo "[build] running cordova prepare android (ensuring plugins/platform files)"
(
  cd "$CORDOVA_DIR"
  npx cordova prepare android --no-telemetry
)

echo "[build] preparing Gradle build"
cd "$ANDROID_DIR"

if [[ "$RELEASE" == "true" ]]; then
  if [[ ! -f "$KEYSTORE_PROPS" ]]; then
    echo "Keystore properties not found: $KEYSTORE_PROPS"
    echo "Run ./scripts/create-keystore.sh (or npm run create:keystore) to create MorseCode release keys."
    exit 1
  fi

  set -a
  # shellcheck disable=SC1090
  source "$KEYSTORE_PROPS"
  set +a

  if [[ -z "${STORE_FILE:-}" || -z "${STORE_PASSWORD:-}" || -z "${KEY_ALIAS:-}" || -z "${KEY_PASSWORD:-}" ]]; then
    echo "Keystore properties file is missing required keys (STORE_FILE, STORE_PASSWORD, KEY_ALIAS, KEY_PASSWORD)."
    exit 1
  fi

  if [[ ! -f "$STORE_FILE" ]]; then
    echo "Keystore file does not exist: $STORE_FILE"
    exit 1
  fi

  if [[ -n "$EXPECTED_SHA256" ]]; then
    "$KEYTOOL_BIN" -list -v -keystore "$STORE_FILE" -alias "$KEY_ALIAS" -storepass "$STORE_PASSWORD" -keypass "$KEY_PASSWORD" > /tmp/morsecode-keytool.txt
    ACTUAL_SHA256="$(grep -m1 'SHA256:' /tmp/morsecode-keytool.txt | sed 's/^.*SHA256: //')"
    if [[ "$ACTUAL_SHA256" != "$EXPECTED_SHA256" ]]; then
      echo "Fingerprint mismatch."
      echo "Expected: $EXPECTED_SHA256"
      echo "Actual:   $ACTUAL_SHA256"
      exit 1
    fi
  fi

  STORE_FILE_RESOLVED="$(to_windows_path "$STORE_FILE")"

  cat > "$ANDROID_DIR/release-signing.properties" <<EOF
storeFile=$STORE_FILE_RESOLVED
storePassword=$STORE_PASSWORD
keyAlias=$KEY_ALIAS
keyPassword=$KEY_PASSWORD
EOF

  if [[ "$PACKAGE_TYPE" == "bundle" ]]; then
    echo "[build] running Gradle bundleRelease"
    ./gradlew bundleRelease
    APK_PATH="$AAB_RELEASE_PATH"
  else
    echo "[build] running Gradle assembleRelease"
    ./gradlew assembleRelease
    APK_PATH="$APK_RELEASE_PATH"
  fi
else
  echo "[build] running Gradle assembleDebug"
  ./gradlew assembleDebug
fi

echo "[build] artifact: $APK_PATH"

if [[ "$INSTALL" != "true" ]]; then
  exit 0
fi

ADB_BIN="${ADB_EXE:-adb}"
if ! command -v "$ADB_BIN" >/dev/null 2>&1; then
  echo "ADB not found: $ADB_BIN"
  echo "Set ADB_EXE env var if adb is not in PATH."
  exit 1
fi

echo "[deploy] installing apk"
set +e
INSTALL_OUTPUT="$($ADB_BIN install -r -d "$APK_PATH" 2>&1)"
INSTALL_CODE=$?
set -e
echo "$INSTALL_OUTPUT"

if [[ $INSTALL_CODE -ne 0 ]]; then
  if echo "$INSTALL_OUTPUT" | grep -q "INSTALL_FAILED_UPDATE_INCOMPATIBLE"; then
    echo "[deploy] existing install has different signature; uninstalling and retrying"
    "$ADB_BIN" uninstall "$APP_ID" || true
    "$ADB_BIN" install "$APK_PATH"
  else
    echo "[deploy] install failed"
    exit $INSTALL_CODE
  fi
fi

if [[ "$CLEAR_DATA" == "true" ]]; then
  echo "[deploy] clearing app data"
  "$ADB_BIN" shell pm clear "$APP_ID"
fi

if [[ "$LAUNCH_APP" == "true" ]]; then
  echo "[deploy] launching app"
  "$ADB_BIN" shell monkey -p "$APP_ID" -c android.intent.category.LAUNCHER 1
fi

echo "[deploy] done"
