#!/bin/sh
# Shell redirection traps in the host scripts, found by mining the diagnostics uploaded 2026-11-22..26:
#  1. `cmd < missing 2>/dev/null` prints "can't open ...: no such file" into the host log (ash applies redirections left to
#     right, so the stderr redirect is not in force yet when the open fails).  Top repeating host-log error: vd_slog on a
#     start.log that does not exist yet (20 of 21 devices), then uiderrors.txt / settings.app / docs.missing.
#  2. `if : >> "$LOG" 2>/dev/null; then ... else <fallback> fi`: ":" is a special builtin, a failing redirection on it makes a
#     non-interactive ash exit - the "try the log first, else fall back" guard in veradroid.sh killed the script instead
#     (silently: the stderr redirect hid the message).  Probed on a PW5 5.19.2 emulator (BusyBox 1.34.1).  Use ( : >> f ) 2>/dev/null.
# Scope: vd_slog and the veradroid.sh log guards (other sites carry the same pattern but are duplicated into the installers / kual zip
# and pinned by text-equality tests; left for a release that regenerates those).  Dynamic part: run the real vd_slog and a guard under
# the platform shell (busybox sh when present) and require empty stderr / a surviving shell.
cd "$(dirname "$0")/.." || exit 2
fail=0
bad() { echo "FAIL: $*"; fail=1; }
SRC="host/pw6/boot host/k49/boot host/legacy/boot host/pw6/kual host/k49/kual host/legacy/kual kual"
# --- static: the sites that matter (the log helpers and the veradroid.sh log guards) must not use the noisy / fatal forms
for d in pw6 k49 legacy; do
    grep -q 'wc -c < "\$VD_START_LOG" 2>/dev/null' host/$d/boot/lib/common.sh && bad "$d: vd_slog reads start.log with '< f 2>/dev/null'"
    grep -qE '(^|[^(] )(if |&& )?: >>? ?"\$LOG" 2>/dev/null' host/$d/boot/veradroid.sh && bad "$d: veradroid.sh guards the log with a bare ': >> \$LOG 2>/dev/null'"
done
# --- dynamic: the shell a Kindle has (busybox ash); fall back to sh
BB=; command -v busybox >/dev/null 2>&1 && busybox sh -c 'exit 0' 2>/dev/null && BB="busybox sh"
[ -n "$BB" ] || BB=sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
for d in pw6 k49 legacy; do
    f=host/$d/boot/lib/common.sh
    sed -n '/^vd_slog() {/,/^}/p' $f > $T/vd_slog.sh
    [ -s $T/vd_slog.sh ] || { bad "$d: vd_slog not found"; continue; }
    # a start.log path that can be neither read nor created (parent is a file)
    : > $T/notadir
    err=$($BB -c ". $T/vd_slog.sh; VD_START_LOG=$T/notadir/logs/start.log; vd_slog hello; echo done" 2>&1 >/dev/null)
    [ -z "$err" ] || bad "$d: vd_slog writes to stderr: $err"
    out=$($BB -c ". $T/vd_slog.sh; VD_START_LOG=$T/notadir/logs/start.log; vd_slog hello; echo done" 2>/dev/null)
    [ "$out" = done ] || bad "$d: vd_slog did not return (got [$out])"
    # a start.log that does not exist yet in a writable dir: the first line is written, nothing on stderr
    err=$($BB -c ". $T/vd_slog.sh; VD_START_LOG=$T/$d/logs/start.log; vd_slog first" 2>&1 >/dev/null)
    [ -z "$err" ] || bad "$d: first vd_slog call writes to stderr: $err"
    grep -q first $T/$d/logs/start.log 2>/dev/null || bad "$d: first vd_slog line not written"
done
# the veradroid.sh log guard with an unwritable log: take the fallback, keep running
for d in pw6 k49 legacy; do
    g=$(grep -E '^if \( : >>"\$LOG" \) 2>/dev/null; then' host/$d/boot/veradroid.sh | head -1)
    [ -n "$g" ] || { bad "$d: veradroid.sh log guard not in the subshell form"; continue; }
    out=$($BB -c "LOG=$T/notadir/x.log; $g
else echo fallback; fi; echo survived" 2>/dev/null)
    [ "$out" = "fallback
survived" ] || bad "$d: guard did not fall back and survive (got [$out])"
done
[ $fail = 0 ] && echo "redirect-order: all ok" || exit 1
