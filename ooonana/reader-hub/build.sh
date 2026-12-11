#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
set -euo pipefail
cd "$(dirname "$0")"
: "${ANDROID_HOME:?Set ANDROID_HOME to the Android SDK}"
bt="${ANDROID_HOME}/build-tools/34.0.0"
platform="${ANDROID_HOME}/platforms/android-25/android.jar"
[ -f "$platform" ] || { echo "Missing Android API 25 SDK" >&2; exit 1; }
w="$(mktemp -d)"
trap 'rm -rf "$w"' EXIT
mkdir -p "$w/classes" "$w/gen" "$w/dex" build
"$bt/aapt2" compile --dir res -o "$w/res.zip"
"$bt/aapt2" link -I "$platform" --manifest AndroidManifest.xml --java "$w/gen" -o "$w/base.apk" "$w/res.zip"
mapfile -t sources < <(find src "$w/gen" -type f -name '*.java' | sort)
javac -encoding UTF-8 -source 8 -target 8 -bootclasspath "$platform:$bt/core-lambda-stubs.jar" -d "$w/classes" "${sources[@]}"
jar -cf "$w/classes.jar" -C "$w/classes" .
"$bt/d8" --min-api 25 --lib "$platform" --output "$w/dex" "$w/classes.jar"
zip -qj "$w/base.apk" "$w/dex/classes.dex"
"$bt/zipalign" -f 4 "$w/base.apk" build/ooonana-reader-hub-api25-unsigned.apk
"$bt/aapt2" dump badging build/ooonana-reader-hub-api25-unsigned.apk
"$bt/zipalign" -c 4 build/ooonana-reader-hub-api25-unsigned.apk
