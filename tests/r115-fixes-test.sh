#!/bin/sh
# Regression tests for r115 fixes:
#   1. BlocksFiles cross-FS folder move: never wipes copied destination on partial source delete, cleans up partial dst on copy failure.
#   2. media.sh rollback (vm_move off): restores 1023:1023 ownership and writable modes on ext4.
#   3. bootstrap-legacy.sh vd_download: unjoined .seg/* pieces must never be treated as a complete target file.
#   4. Dl.java segmented 200 fallback: aborts siblings, survives sibling IOException, passes fresh Meter.
set -eu
cd "$(dirname "$0")/.."
fail=0
bad() { echo "FAIL: $*"; fail=1; }

# 1. BlocksFiles cross-FS folder move
BF=android/packages/VeraHome/src/com/veradroid/home/BlocksFiles.java
grep -q 'if (copyTree(f, to))' "$BF" || grep -q 'else if (copyTree(f, to))' "$BF" || bad "BlocksFiles: copyTree branch missing"
# Must NOT delete destination `to` when deleteTree(f, null) fails after copyTree succeeded
awk '/else if \(copyTree\(f, to\)\)/,/^[[:space:]]*\} else \{/' "$BF" | grep -q 'deleteTree(to, null)' && bad "BlocksFiles: must never delete destination after copyTree succeeded"
awk '/else if \(copyTree\(f, to\)\)/,/^[[:space:]]*\} else \{/' "$BF" | grep -q 'movedOk = true;' || bad "BlocksFiles: copyTree success must set movedOk = true"
grep -q 'deleteTree(to, null)' "$BF" || bad "BlocksFiles: failed copyTree must clean up partial destination"
grep -q 'srcLeft' "$BF" || bad "BlocksFiles: partial source delete must be surfaced to user"

# 2. media.sh rollback permissions
for l in pw6 k49 legacy; do
    sh -n "host/$l/boot/lib/media.sh" || bad "$l media.sh syntax"
    grep -q 'vm_fix_ext4_perms' "host/$l/boot/lib/media.sh" || bad "$l media.sh missing vm_fix_ext4_perms"
    grep -q '1023:1023' "host/$l/boot/lib/media.sh" || bad "$l media.sh missing 1023:1023 chown"
done
cmp -s host/pw6/boot/lib/media.sh host/k49/boot/lib/media.sh || bad "k49 media.sh differs from pw6"
cmp -s host/pw6/boot/lib/media.sh host/legacy/boot/lib/media.sh || bad "legacy media.sh differs from pw6"

# 3. bootstrap-legacy.sh: unjoined .seg/* pieces must NOT be treated as complete $dw_o
sh -n cloud/static/bootstrap-legacy.sh || bad "bootstrap-legacy.sh syntax"
grep -q 'dw_osz=\$(fsize "\$dw_o")' cloud/static/bootstrap-legacy.sh || bad "bootstrap-legacy.sh must check actual target file size"
T=$(mktemp -d "${TMPDIR:-/tmp}/vd-r115.XXXXXX"); trap 'rm -rf "$T"' EXIT
(
    set -eu
    TMP=$T/tmp; mkdir -p "$TMP"
    DL_RC=0
    fsize() { { wc -c < "$1"; } 2>/dev/null | tr -d ' ' || true; }
    vd_have() {
        vh_s=0; [ -f "$1" ] && vh_s=$(fsize "$1")
        for vh_f in "$1.seg"/[0-9]*; do [ -f "$vh_f" ] && vh_s=$((vh_s + $(fsize "$vh_f"))); done
        echo "$vh_s"
    }
    vd_freekb() { echo 999999; }
    vd_host() { echo "mirror.example"; }
    vd_bad() { :; }
    vlog() { :; }
    vp_now() { date +%s; }
    vp_mb() { echo 0; }
    show() { :; }
    progress_line() { :; }
    sleep() { :; }
    # Simulate segmented download that produced unjoined pieces totaling >= target size, then failed before join
    vd_fetch() {
        mkdir -p "$2.seg"
        dd if=/dev/zero of="$2.seg/0" bs=1024 count=64 2>/dev/null
        dd if=/dev/zero of="$2.seg/1" bs=1024 count=64 2>/dev/null
        return 18
    }
    eval "$(awk '/^vd_download\(\) \{/,/^}/' cloud/static/bootstrap-legacy.sh)"
    if vd_download "https://example.invalid/bundle.tar.gz" "$T/out.tar.gz" 131072; then
        echo "FAIL: bootstrap-legacy vd_download falsely succeeded with unjoined .seg pieces"
        exit 1
    fi
) || fail=1

# 4. Dl.java 200-fallback static checks
DL=android/packages/VeraHome/src/com/veradroid/home/Dl.java
grep -q 'fallback200' "$DL" || bad "Dl.java missing fallback200 flag"
grep -q 'meter != null ? new Meter() : null' "$DL" || bad "Dl.java 200 fallback must pass a fresh Meter"

[ "$fail" = 0 ] && echo "r115-fixes-test: ok"
exit "$fail"
