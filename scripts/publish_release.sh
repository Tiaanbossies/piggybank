#!/usr/bin/env bash
# Publishes an already-built release APK (see scripts/build_release.sh) to the
# Absolute VPS download folder, served by Caddy at
# https://piggybank.fynboscreative.co.za/downloads/, so the in-app update check
# can offer it without a USB cable or Play Store listing.
#
# Ships two copies on the server:
#   - piggybank-v<version>+<build>.apk   (versioned, kept for history/rollback)
#   - piggybank-latest.apk               (overwritten each run)
# plus latest.json (version/build/date). The backend's GET /api/updates/latest
# reads latest.json to tell the app a newer build exists.
#
# Requires: scripts/build_release.sh already run for this version, and SSH
# access via the `absolute-vps` alias. Publishing is Tiaan's call: run this
# only with his explicit go-ahead.
set -euo pipefail

cd "$(dirname "$0")/.."

SERVER="absolute-vps"
REMOTE_DIR="/srv/piggybank-downloads"
DOWNLOAD_HOST="https://piggybank.fynboscreative.co.za/downloads"

VERSION=$(grep '^version:' pubspec.yaml | awk '{print $2}' | cut -d+ -f1)
BUILD_NUMBER=$(grep '^version:' pubspec.yaml | awk '{print $2}' | cut -d+ -f2)
APK_PATH="build/app/outputs/flutter-apk/app-release.apk"

if [ ! -f "$APK_PATH" ]; then
  echo "error: $APK_PATH not found -- run scripts/build_release.sh first" >&2
  exit 1
fi

VERSIONED_NAME="piggybank-v${VERSION}+${BUILD_NUMBER}.apk"
BUILT_AT=$(date -u +%Y-%m-%dT%H:%M:%SZ)

echo "Publishing ${VERSIONED_NAME} (version ${VERSION}, build ${BUILD_NUMBER}) to ${SERVER}:${REMOTE_DIR}..."

ssh "$SERVER" "mkdir -p ${REMOTE_DIR}"
scp "$APK_PATH" "${SERVER}:${REMOTE_DIR}/${VERSIONED_NAME}"
ssh "$SERVER" "cp ${REMOTE_DIR}/${VERSIONED_NAME} ${REMOTE_DIR}/piggybank-latest.apk"
ssh "$SERVER" "cat > ${REMOTE_DIR}/latest.json" <<EOF
{
  "version": "${VERSION}",
  "buildNumber": "${BUILD_NUMBER}",
  "filename": "${VERSIONED_NAME}",
  "publishedAt": "${BUILT_AT}"
}
EOF

echo
echo "Done. Check on any phone with internet access:"
echo "  ${DOWNLOAD_HOST}/latest.json"
echo "  ${DOWNLOAD_HOST}/piggybank-latest.apk"
echo "Tap the downloaded file to install (enable \"install unknown apps\" for the browser if prompted)."
