#!/usr/bin/env bash
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(dirname "$here")"
 : "${ANDROID_HOME:?Set ANDROID_HOME to the SDK directory containing API 25 and Build Tools 34}"
export ANDROID_HOME
bt="$ANDROID_HOME/build-tools/34.0.0"
: "${OOONANA_APP_KEYS:?Set OOONANA_APP_KEYS to the private, reusable companion signing directory}"
umask 077
mkdir -p "$OOONANA_APP_KEYS" "$here/out"
chmod 700 "$OOONANA_APP_KEYS"
w="$(mktemp -d)"
trap 'rm -rf "$w"' EXIT
for spec in "keyboard OoonanaKeyboard ooonana-keyboard-api25-unsigned.apk" "reader OoonanaReaderHub ooonana-reader-hub-api25-unsigned.apk"; do
  read -r src dest apk <<< "$spec"
  mkdir "$w/$src"
  case "$src" in keyboard) source_dir=keyboard ;; reader) source_dir=reader-hub ;; esac
  cp -r "$root/$source_dir/"{AndroidManifest.xml,build.sh,src,res,tests} "$w/$src/"
  (cd "$w/$src"; bash tests/run-host.sh; bash build.sh)
  if [[ ! -e "$OOONANA_APP_KEYS/$src.pk8" && ! -e "$OOONANA_APP_KEYS/$src.pem" ]]; then
    openssl req -x509 -newkey rsa:3072 -nodes -days 10000 -subj "/CN=Ooonana PW4 $dest/" -keyout "$w/$src.key" -out "$w/$src.crt" >/dev/null 2>&1
    openssl pkcs8 -topk8 -inform PEM -outform DER -in "$w/$src.key" -nocrypt -out "$w/$src.pk8"
    install -m 600 "$w/$src.pk8" "$OOONANA_APP_KEYS/$src.pk8"
    install -m 600 "$w/$src.crt" "$OOONANA_APP_KEYS/$src.pem"
  fi
  [[ -s "$OOONANA_APP_KEYS/$src.pk8" && -s "$OOONANA_APP_KEYS/$src.pem" ]] || { echo "Incomplete signer for $src; restore it instead of replacing it." >&2; exit 1; }
  "$bt/apksigner" sign --key "$OOONANA_APP_KEYS/$src.pk8" --cert "$OOONANA_APP_KEYS/$src.pem" --min-sdk-version 25 --v1-signing-enabled true --v2-signing-enabled true --v3-signing-enabled false --v4-signing-enabled false --out "$here/out/$dest.apk" "$w/$src/build/$apk"
  "$bt/apksigner" verify --min-sdk-version 25 --max-sdk-version 25 --print-certs "$here/out/$dest.apk"
  "$bt/zipalign" -c 4 "$here/out/$dest.apk"
done
