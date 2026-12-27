#!/usr/bin/env bash
set -euo pipefail

: "${ASC_KEY_ID:?Set ASC_KEY_ID to your App Store Connect API key ID}"
: "${ASC_ISSUER_ID:?Set ASC_ISSUER_ID to your App Store Connect issuer ID}"

KEY_FILE="$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8"
if [[ ! -f "$KEY_FILE" ]]; then
  echo "Missing API key file: $KEY_FILE" >&2
  echo "Download it from App Store Connect -> Users and Access -> Integrations -> App Store Connect API." >&2
  exit 1
fi

cd "$(dirname "$0")/.."

BUILD_ARGS=(--release --export-method app-store)
if [[ -n "${BUILD_NUMBER:-}" ]]; then
  BUILD_ARGS+=(--build-number "$BUILD_NUMBER")
fi

flutter build ipa "${BUILD_ARGS[@]}"

IPA=$(ls -t build/ios/ipa/*.ipa | head -1)
if [[ -z "$IPA" ]]; then
  echo "No IPA found under build/ios/ipa" >&2
  exit 1
fi

echo "Validating $IPA..."
xcrun altool --validate-app -f "$IPA" -t ios \
  --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"

echo "Uploading $IPA to TestFlight..."
xcrun altool --upload-app -f "$IPA" -t ios \
  --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"

echo "Upload submitted. TestFlight processing continues in App Store Connect."
