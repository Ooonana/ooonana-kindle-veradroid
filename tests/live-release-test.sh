#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Live smoke test: OTA endpoint points at a downloadable APK with matching size/SHA.
set -u
BASE=${BASE:-https://veradroid.wenjin.jp}
TMP=${TMPDIR:-/tmp}/vd-ota-test.apk
# No device_id: the check must not register a fake device in the live DB. The live site may require a bound account for OTA
# (admin setting require_bind_ota=1 -> 403 code=bind_required, cloud/app.py ota_check): that is the expected answer then.
# This is the one networked check in tests/: no network -> SKIP, not FAIL.
out=$(curl -sS -m 30 -w '\n%{http_code}' "$BASE/api/ota/check?package=com.veradroid.home&version_code=0&version_name=test&model=PW6") || { echo "SKIP: $BASE not reachable"; exit 0; }
code=$(printf '%s' "$out" | tail -n 1); json=$(printf '%s' "$out" | sed '$d')
if [ "$code" = 403 ] && printf '%s' "$json" | grep -q '"code": *"bind_required"'; then echo "OK OTA requires a bound account (bind_required)"; exit 0; fi
[ "$code" = 200 ] || { echo "FAIL ota endpoint: HTTP $code"; exit 1; }
url=$(printf '%s' "$json" | python3 -c 'import json,sys; print(json.load(sys.stdin)["url"])')
sha=$(printf '%s' "$json" | python3 -c 'import json,sys; print(json.load(sys.stdin)["sha256"])')
size=$(printf '%s' "$json" | python3 -c 'import json,sys; print(json.load(sys.stdin)["size"])')
curl -fsSL "$url" -o "$TMP" || { echo "FAIL download"; exit 1; }
got_size=$(wc -c < "$TMP" | tr -d ' ')
got_sha=$(shasum -a 256 "$TMP" | cut -d' ' -f1)
rm -f "$TMP"
[ "$got_size" = "$size" ] || { echo "FAIL size got=$got_size want=$size"; exit 1; }
[ "$got_sha" = "$sha" ] || { echo "FAIL sha"; exit 1; }
echo "OK OTA $size bytes $sha"
