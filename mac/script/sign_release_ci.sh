#!/usr/bin/env bash
# Only run on an ephemeral GitHub-hosted Mac for a stable release.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]]
[[ "$1" =~ ^mac-v[0-9]+\.[0-9]+\.[0-9]+$ ]]
: "${MAC_CERTIFICATE_P12_BASE64:?Missing Developer ID Application certificate and key}"
: "${MAC_CERTIFICATE_PASSWORD:?Missing certificate export password}"
: "${APPLE_ID:?Missing Apple ID}"
: "${APPLE_TEAM_ID:?Missing Apple Team ID}"
: "${APPLE_APP_SPECIFIC_PASSWORD:?Missing app-specific password}"
umask 077
tmp=$(mktemp -d "$RUNNER_TEMP/timepocket-signing.XXXXXXXX")
keychain="$tmp/signing.keychain-db"
cleanup() {
  security delete-keychain "$keychain" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT
password=$(openssl rand -hex 32)
printf '%s' "$MAC_CERTIFICATE_P12_BASE64" | base64 -D > "$tmp/signing.p12"
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 3600 "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$tmp/signing.p12" -k "$keychain" -P "$MAC_CERTIFICATE_PASSWORD" -T /usr/bin/codesign
rm "$tmp/signing.p12"
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
security list-keychains -d user -s "$keychain"
identity=$(security find-identity -v -p codesigning "$keychain" |
  awk -v team="($APPLE_TEAM_ID)" '/"Developer ID Application:/ && index($0,team) {print $2}')
[[ "$identity" =~ ^[[:xdigit:]]{40}$ ]] || { echo "Expected one valid Developer ID Application identity for the selected team." >&2; exit 1; }
xcrun notarytool store-credentials TimePocketCI --keychain "$keychain" \
  --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_SPECIFIC_PASSWORD"
unset MAC_CERTIFICATE_P12_BASE64 MAC_CERTIFICATE_PASSWORD APPLE_APP_SPECIFIC_PASSWORD APPLE_ID APPLE_TEAM_ID
DEVELOPER_ID="$identity" NOTARY_PROFILE=TimePocketCI NOTARY_KEYCHAIN="$keychain" ./script/package_dmg.sh "$1"
