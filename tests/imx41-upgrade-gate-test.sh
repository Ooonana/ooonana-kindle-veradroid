#!/bin/sh
# Regression test: 4.1 kernel (imx41: PW4 / KT4 / Oasis 2 / Oasis 3) upgrade paths
# must not be blocked by the emulator-only confirmation gate, while fresh installs
# and unconfirmed background auto-updates remain gated.
set -eu
cd "$(dirname "$0")/.."
fail() { echo "FAIL: $*"; exit 1; }

FILES="host/legacy/boot/lib/localupdate.sh host/pw6/boot/lib/localupdate.sh host/k49/boot/lib/localupdate.sh host/legacy/boot/lib/cmd.sh host/legacy/boot/lib/auto-update.sh cloud/static/VeraDroid-Update.sh cloud/static/VeraDroid-Offline.sh cloud/static/VeraDroid-Legacy.sh cloud/static/bootstrap-legacy.sh"
for f in $FILES; do
    sh -n "$f" || fail "syntax error: $f"
done

# 1. localupdate.sh exports VD_EMUONLY_OK=1 on legacy variant (3.x and 4.1)
for lu in host/legacy/boot/lib/localupdate.sh host/pw6/boot/lib/localupdate.sh host/k49/boot/lib/localupdate.sh; do
    line=$(grep -n 'legacy) export .*VD_EMUONLY_OK=1' "$lu" | head -1) || fail "$lu missing VD_EMUONLY_OK=1"
    [ -n "$line" ] || fail "$lu missing VD_EMUONLY_OK=1"
done

# 2. cmd.sh fullupdate / auto-update.sh / VeraDroid-Update.sh / Offline / Legacy cover 4.1.*
grep -q '3\.\*|4\.1\.\*) export VD_EXPERIMENTAL=1 VD_EMUONLY_OK=1' host/legacy/boot/lib/cmd.sh || fail "cmd.sh fullupdate missing 4.1.* VD_EMUONLY_OK=1"
grep -q 'case "\$(uname -r)" in 3\.\*|4\.1\.\*) au_emuonly=1' host/legacy/boot/lib/auto-update.sh || fail "auto-update.sh missing 4.1.* emulator-only fallback"
grep -q 'export .*VD_EMUONLY_OK=1' cloud/static/VeraDroid-Update.sh || fail "VeraDroid-Update.sh missing VD_EMUONLY_OK=1"
grep -q 'export VD_EMUONLY_OK=1' cloud/static/VeraDroid-Offline.sh || fail "VeraDroid-Offline.sh missing VD_EMUONLY_OK=1"
grep -q 'export VD_EMUONLY_OK=1' cloud/static/VeraDroid-Legacy.sh || fail "VeraDroid-Legacy.sh missing VD_EMUONLY_OK=1"

# 3. Execute the actual gate snippet from cloud/static/bootstrap-legacy.sh against a mocked root
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

GATE="$T/gate.sh"
{
    echo '#!/bin/sh'
    echo 'set -eu'
    echo 'vlog() { :; }'
    echo 'show() { echo "SHOW: $*"; }'
    echo 'MODEL=imx41'
    awk '/^model_tested\(\)/{p=1} p{print} /^if \[ "\$TESTED" = emulator-only \] && ! emuonly_ok; then/{seen=1} seen && /^fi$/{exit}' cloud/static/bootstrap-legacy.sh \
        | sed "s|/mnt/base-us|$T/mnt/base-us|g"
    echo 'echo "GATE_PASSED"'
} > "$GATE"
sh -n "$GATE" || fail "extracted gate syntax error"

# Case A: fresh imx41 install without confirmation -> MUST fail (rc=1)
out=$(sh "$GATE" 2>&1) && fail "fresh imx41 should be blocked: $out"

# Case B: fresh imx41 with only VD_LEGACY_TEST=1 -> MUST fail (rc=1)
out=$(VD_LEGACY_TEST=1 sh "$GATE" 2>&1) && fail "fresh imx41 with only VD_LEGACY_TEST=1 should be blocked: $out"

# Case C: imx41 offline update from fixed localupdate.sh (VD_LEGACY_TEST=1 VD_EMUONLY_OK=1) -> MUST pass
out=$(VD_LEGACY_TEST=1 VD_EMUONLY_OK=1 sh "$GATE" 2>&1) || fail "imx41 with VD_EMUONLY_OK=1 failed: $out"
echo "$out" | grep -q "GATE_PASSED" || fail "Case C did not pass gate: $out"

# Prepare mocked existing installation
mkdir -p "$T/mnt/base-us/veradroid/boot"
: > "$T/mnt/base-us/veradroid-sys.img"

# Case D: installed imx41 upgraded by older localupdate.sh (only VD_LEGACY_TEST=1, no VD_EMUONLY_OK) -> MUST pass
out=$(VD_LEGACY_TEST=1 sh "$GATE" 2>&1) || fail "installed imx41 upgrade blocked: $out"
echo "$out" | grep -q "GATE_PASSED" || fail "Case D did not pass gate: $out"

# Case E: installed imx41 background auto-update WITHOUT VD_EMUONLY_OK -> MUST NOT pass gate
out=$(VD_AUTOUPDATE=1 sh "$GATE" 2>&1) || fail "Case E unexpected rc: $out"
echo "$out" | grep -q "no automatic update without the user's confirmation" || fail "Case E missing auto-update block message: $out"
echo "$out" | grep -q "GATE_PASSED" && fail "Case E should not pass gate: $out"

# Case F: installed imx41 background auto-update WITH VD_EMUONLY_OK=1 (kmod unchanged) -> MUST pass
out=$(VD_AUTOUPDATE=1 VD_EMUONLY_OK=1 sh "$GATE" 2>&1) || fail "Case F failed: $out"
echo "$out" | grep -q "GATE_PASSED" || fail "Case F did not pass gate: $out"

echo "IMX41-UPGRADE-GATE OK"
