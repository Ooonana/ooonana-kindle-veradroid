#!/bin/sh
# PW4 5.18.1 field report (2026-11-28, offline package): the install failed and the screen said "installation failed (code 1): check Wi-Fi / space,
# then press the power key" although Wi-Fi and space were fine. The real reason (no binder module for this kernel build) was the line BEFORE the
# generic hint in install.log, and the install scripts put the LAST log line on the screen.
# 1. the legacy installer's die() writes the specific reason as its last line and the hint (by error code, not always Wi-Fi / space) before it
# 2. the three install scripts that print a reason on the screen pick the reason line, not the hint
# 3. a kernel with no matching binder module is reported as such, with the firmware and the full `uname -v`
cd "$(dirname "$0")/.." || exit 2
fail=0; bad() { echo "FAIL $1"; fail=1; }
T=${TMPDIR:-/tmp}/vd-failreason.$$; mkdir -p "$T"; trap 'rm -rf "$T"' EXIT
B=cloud/static/bootstrap-legacy.sh

# ---- 1. die() in isolation (stubs for what it calls) ----
sed -n '/^die() {$/,/^}$/p' $B > "$T/die.sh"
[ -s "$T/die.sh" ] || bad "cannot extract die() from $B"
run_die() { # [DIE_CODE=n] message -> log lines
    : > "$T/log"
    ( VP_ON=; UPD_MODE=manual
      show() { printf '%s\n' "$*" >> "$T/log"; }
      vlog() { echo "vlog: $*" >> "$T/vlog"; }
      vd_result() { echo "result: $*" >> "$T/result"; }
      vp_error() { :; }
      sleep() { :; }
      . "$T/die.sh"
      eval "$1 die \"\$2\"" ) >/dev/null 2>&1
}
rm -f "$T/result" "$T/vlog"
run_die "DIE_CODE=33" "这台 Kindle 的固件（Kindle 5.18.1）内核还没有适配，暂时不能安装：4.1.15-lab126 #1 SMP PREEMPT Thu Jan 1 00:00:00 UTC 2026"
last=$(grep -v '^[[:space:]]*$' "$T/log" | tail -1)
case "$last" in *还没有适配*4.1.15-lab126*) ;; *) bad "last line is not the reason: $last" ;; esac
grep -q '请检查 Wi-Fi / 空间' "$T/log" && bad "kernel rejection still says Wi-Fi / space"
grep -q '代码 33' "$T/log" || bad "no error code on the reason line"
grep -q 'result: error 33' "$T/result" || bad "update.result does not carry the code"
# classification without an explicit code
run_die "" "Kindle 空间不够：至少需要约 500 MB"
grep -q '存储空间不够' "$T/log" || bad "space problem: no space hint"
grep -q '代码 21' "$T/log" || bad "space problem: not code 21"
run_die "" "这台 Kindle 的内核（4.1.15-lab126 #1）还没有对应的 binder 模块，暂时不能安装"
grep -q '请检查 Wi-Fi / 空间' "$T/log" && bad "unclassified machine problem blames Wi-Fi / space"
grep -q '代码 31' "$T/log" || bad "kernel message not classified as a machine problem (31)"
run_die "DIE_CODE=16" "离线安装包已损坏（SHA-256 校验失败）"
grep -q '离线安装包拷坏了' "$T/log" || bad "offline package corrupt: no hint"

# ---- 2. the scripts that print a reason on the screen ----
for w in cloud/static/VeraDroid-Offline.sh cloud/static/VeraDroid.sh cloud/static/VeraDroid-Experimental.sh; do
    # the block that fills $why (from "why=; whyen=" to the closing fi)
    awk '/^why=; whyen=$/ {p=1} p {print} p && /^fi$/ {exit}' "$w" > "$T/why.sh"
    [ -s "$T/why.sh" ] || { bad "$w: cannot find the why block"; continue; }
    # a log as the offline installer leaves it after the PW4 5.18.1 failure
    cat > "$T/install.log" <<'EOF'
Backup 261/261 MB (99%), about 1 min left
正在校验 SHA-256…
正在解压安装包…
解压 100% [####################]
这台 Kindle 的固件（Kindle 5.18.1）内核还没有适配，暂时不能安装
Update/install failed, nothing changed / 安装失败（代码 33）：这台 Kindle 的固件（Kindle 5.18.1）内核还没有适配，暂时不能安装
bootstrap rc=1
EOF
    got=$(LOG=$T/install.log; . "$T/why.sh"; printf '%s' "$why")
    case "$got" in *内核还没有适配*) ;; *) bad "$w: why='$got'" ;; esac
    # old style log (the generic hint is the last line, reason line above it): the reason still wins
    cat > "$T/install.log" <<'EOF'
Update/install failed, nothing changed / 安装失败：这台 Kindle 的内核（4.1.15-lab126 #1）还没有对应的 binder 模块，暂时不能安装
请检查 Wi-Fi / 空间，然后按电源键回到原生后重试
bootstrap rc=1
EOF
    got=$(LOG=$T/install.log; . "$T/why.sh"; printf '%s' "$why")
    case "$got" in *binder*) ;; *) bad "$w: old-style log: why='$got'" ;; esac
    # no reason line at all (installer stopped before its own messages): fall back to the last line
    printf '%s\n' "device: older Kindle (kernel 4.1)" "no space left on device" "bootstrap rc=1" > "$T/install.log"
    got=$(LOG=$T/install.log; . "$T/why.sh"; printf '%s' "$why")
    [ "$got" = "no space left on device" ] || bad "$w: fallback why='$got'"
done

# ---- 3. the kernel rejection names the firmware and the full uname -v ----
grep -n 'no binder module for this kernel build' $B | grep -q "uname -v='\$kv'" || bad "install-detail.log does not get the uname -v"
grep -q 'DIE_CODE=33 die' $B || bad "kernel rejection does not use its own code"

[ $fail = 0 ] && echo "installer-fail-reason: ok"; exit $fail
