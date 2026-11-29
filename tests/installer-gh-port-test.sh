#!/bin/sh
# Installer fixes from GitHub issues #2 #4 #10 #17 #21 (both cloud/static/bootstrap.sh and bootstrap-legacy.sh):
#   #2  3.0 / 4.1 kernels: vd_sys_room_early names the real reason (no online grow there) instead of "online grow failed"
#   #4  new system image on LOWPRI machines is written in 8 MB chunks (32 MB + sync reset a PW4)
#   #10 syncer_on stops when the installer dies ([ -d /proc/$$ ])
#   #17 VD_IMGMB only sizes a NEW image: logged when an existing one is kept (legacy installer)
#   #21 offline bundle: 8 MB dd + sync copy on LOWPRI machines with a size check, <bundle>.sha256 checked when present,
#       gzip -t before unpacking when there is no SHA-256; offline.sh ships the .sha256; cleanup removes it
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0; F() { echo "FAIL: $*"; fail=1; }
fn() { awk -v n="$2" '$0 ~ "^" n "\\(\\)" { p = 1; print; if ($0 ~ /}$/) exit; next } p { print } p && /^}/ { exit }' "$1"; }
for B in cloud/static/bootstrap.sh cloud/static/bootstrap-legacy.sh; do
    sh -n $B || { F "$B syntax"; continue; }
    grep -q 'syncer_on() { \[ -n "$LOWPRI" \] || return 0; ( while \[ -d /proc/\$\$ \]; do sleep 2; sync; done )' $B || F "$B: syncer_on runs forever (#10)"
    grep -q 'while :; do sleep 2; sync; done' $B && F "$B: an endless sync loop is left (#10)"
    grep -q 'dd if=/dev/zero of="$SYSTEM_IMG" bs=1M count=32 seek=$o' $B && F "$B: image still created in 32 MB chunks (#4)"
    grep -q 'c8=$((IMGMB - o)); \[ $c8 -le 8 \] || c8=8' $B || F "$B: image creation not in 8 MB chunks (#4)"
    sed -n '/^# BEGIN vd_sys_room_early$/,/^# END vd_sys_room_early$/p' $B | grep -q 'case "$(uname -r)" in 3.\*|4.1.\*) \[ -n "$vr_why" \] || vr_why=' || F "$B: room_early gives no reason on 3.0 / 4.1 (#2)"
    grep -q 'cp "$VD_BUNDLE" "$TMP/bundle.tar.gz"' $B && F "$B: offline bundle still copied with one cp (#21)"
    grep -q 'vd_copy_bundle "$VD_BUNDLE" "$TMP/bundle.tar.gz" "${size:-0}"' $B || F "$B: offline copy does not use vd_copy_bundle (#21)"
    grep -q 'sha=$(vd_offline_sha "$VD_BUNDLE")' $B || F "$B: offline .sha256 not read (#21)"
    grep -q 'if \[ "$offline" = 1 \] && \[ -z "$sha" \] && ! .*gzip -t "$TMP/bundle.tar.gz"' $B || F "$B: no gzip -t for offline bundles without SHA-256 (#21)"
    grep -q 'rm -f "$VD_OFFLINE_BUNDLE" "$VD_OFFLINE_BUNDLE.sha256"' $B || F "$B: offline cleanup leaves the .sha256 (#21)"
    # behaviour: vd_copy_bundle (LOWPRI: chunked + size check; otherwise cp) and vd_offline_sha
    fn $B vd_copy_bundle > $T/f.sh; fn $B vd_offline_sha >> $T/f.sh
    (
        vlog() { :; }; fsize() { wc -c < "$1" | tr -d ' '; }
        . $T/f.sh
        head -c $((19 * 1048576 + 777)) /dev/urandom > $T/src
        n=$(wc -c < $T/src | tr -d ' ')
        LOWPRI="nice -n 10"; vd_copy_bundle $T/src $T/dst "$n" || { echo "FAIL: $B: chunked copy rc"; exit 1; }
        cmp -s $T/src $T/dst || { echo "FAIL: $B: chunked copy differs"; exit 1; }
        vd_copy_bundle $T/src $T/dst $((n + 1)) && { echo "FAIL: $B: chunked copy accepted a wrong size"; exit 1; }
        LOWPRI=; rm -f $T/dst; vd_copy_bundle $T/src $T/dst "$n" && cmp -s $T/src $T/dst || { echo "FAIL: $B: plain copy"; exit 1; }
        [ -z "$(vd_offline_sha $T/src)" ] || { echo "FAIL: $B: sha without a .sha256"; exit 1; }
        h=$(cd $T && { sha256sum src 2>/dev/null || shasum -a 256 src; } | tee src.sha256 | cut -c1-64)
        [ "$(vd_offline_sha $T/src)" = "$h" ] || { echo "FAIL: $B: .sha256 not read"; exit 1; }
        echo "NOT A HASH" > $T/src.sha256; [ -z "$(vd_offline_sha $T/src)" ] || { echo "FAIL: $B: junk .sha256 accepted"; exit 1; }
        rm -f $T/src.sha256
    ) || fail=1
done
# bootstrap.sh: an offline SHA-256 mismatch must stop, not "download again" from an empty $url
# (code 16 = damaged offline package: not the "network corrupted the download" hint of 15)
for B in cloud/static/bootstrap.sh cloud/static/bootstrap-legacy.sh; do
    awk '/^if \[ -n "\$sha" \]; then$/,/^fi$/' $B | grep -q '\[ "$offline" = 1 \] && DIE_CODE=16 die' || F "$B: offline sha mismatch does not stop with code 16 (#21)"
    grep -q '16) echo "Offline package is damaged' $B || F "$B: no English text for code 16"
done
grep -q '        16) dw="离线安装包拷坏了' cloud/static/bootstrap.sh || F "bootstrap.sh: die has no hint for code 16"
# #17
grep -q 'elif \[ -n "${VD_IMGMB:-}" \]; then' cloud/static/bootstrap-legacy.sh || F "legacy: VD_IMGMB on an existing image is not logged (#17)"
# #21 packaging
# README first line is how installers recognise (and delete) it: must stay unchanged
for v in pw6 k49; do head -1 cloud/offline/README-$v.txt | grep -q '^把下面 3 个文件放进 documents（VeraDroid 离线安装包' || F "README-$v first line changed"; done
[ $fail = 0 ] && echo "installer-gh-port-test OK"
exit $fail
