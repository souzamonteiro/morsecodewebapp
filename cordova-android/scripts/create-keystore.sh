#!/usr/bin/env bash
set -euo pipefail

KEYSTORE_DIR="${HOME}/.android-keystores"
KEYSTORE_FILE="${KEYSTORE_DIR}/morsecode-release.jks"
PROPS_FILE="${KEYSTORE_DIR}/morsecode-keystore.properties"
KEY_ALIAS="${KEY_ALIAS:-morsecode}"
DNAME="${KEY_DNAME:-CN=Roberto Luiz Souza Monteiro, OU=Mobile, O=SouzaMonteiro, L=Salvador, ST=BA, C=BR}"

mkdir -p "$KEYSTORE_DIR"

if [[ -f "$KEYSTORE_FILE" ]]; then
  echo "[keystore] Keystore already exists: $KEYSTORE_FILE"
  exit 1
fi

if [[ -f "$PROPS_FILE" ]]; then
  echo "[keystore] Properties file already exists: $PROPS_FILE"
  exit 1
fi

if [[ -z "${STORE_PASSWORD:-}" ]]; then
  read -r -s -p "Enter keystore password (min 6 chars): " STORE_PASSWORD
  echo
  read -r -s -p "Confirm keystore password: " STORE_PASSWORD_CONFIRM
  echo
  if [[ "$STORE_PASSWORD" != "$STORE_PASSWORD_CONFIRM" ]]; then
    echo "Passwords do not match."
    exit 1
  fi
fi

if [[ -z "${KEY_PASSWORD:-}" ]]; then
  read -r -s -p "Enter key password (leave empty to use keystore password): " KEY_PASSWORD
  echo
  KEY_PASSWORD="${KEY_PASSWORD:-$STORE_PASSWORD}"
fi

keytool -genkeypair \
  -v \
  -keystore "$KEYSTORE_FILE" \
  -alias "$KEY_ALIAS" \
  -keyalg RSA \
  -keysize 2048 \
  -validity 10000 \
  -storepass "$STORE_PASSWORD" \
  -keypass "$KEY_PASSWORD" \
  -dname "$DNAME"

chmod 600 "$KEYSTORE_FILE"

cat > "$PROPS_FILE" <<EOF
STORE_FILE=$KEYSTORE_FILE
STORE_PASSWORD=$STORE_PASSWORD
KEY_ALIAS=$KEY_ALIAS
KEY_PASSWORD=$KEY_PASSWORD
EOF

chmod 600 "$PROPS_FILE"

echo "[keystore] Created: $KEYSTORE_FILE"
echo "[keystore] Properties: $PROPS_FILE"
echo "[keystore] SHA-256 fingerprint:"
keytool -list -v -keystore "$KEYSTORE_FILE" -alias "$KEY_ALIAS" -storepass "$STORE_PASSWORD" -keypass "$KEY_PASSWORD" | grep -m1 'SHA256:' || true
