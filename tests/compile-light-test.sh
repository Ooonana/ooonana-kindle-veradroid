#!/bin/sh
# compile_babysit (host/pw6 + host/k49 boot/lib/compile.sh) on 512 MB models: a light verify-at-runtime compile (big apps such as
# 番茄) is no longer stopped when the app starts or comes to the front. Stopping it left the app with no odex at all (installd had
# truncated it), its push processes never exit, so "will finish after it exits" never came (pw5-5192 emulator, 1.43 and 1.49-cand:
# "restored to none", 番茄 restarted again and again). A speed / speed-profile compile is still stopped as before.
cd "$(dirname "$0")/.." || exit 2
fail() { echo "FAIL: $*"; exit 1; }
C=host/pw6/boot/lib/compile.sh
cmp -s $C host/k49/boot/lib/compile.sh || fail "host/k49/boot/lib/compile.sh differs from host/pw6"
sh -n $C || fail "syntax $C"
grep -q 'CBS_MODE=$mode; compile_babysit $cp_ "$pkg"; CBS_MODE=' $C || fail "compile_one does not tell compile_babysit the filter"
T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
mkdir -p $T/w
run() { # CBS_MODE -> what compile_babysit did while the app was running in front
    W=$T/w X=$T/x SYS=$T/s M="$1" sh -c '
        . '$C' 2>/dev/null
        t() { :; }; compile_big() { return 0; }; compile_fg_abort() { return 0; }; compile_fg() { echo com.dragon.read; }
        compile_fg_app() { return 0; }; compile_app_running() { return 0; }; compile_session_pending() { return 1; }
        compile_user_active() { return 1; }; compile_preempt_pkg() { return 1; }; mem_avail_mb() { echo 400; }; compile_active_abort_mb() { echo 60; }
        pgrep() { return 1; }; renice() { :; }; ionice() { :; }
        compile_babysit_stop() { echo "stop:$1"; kill $P 2>/dev/null; killed=$1; }
        sleep 3 & P=$!
        CBS_MODE=$M; compile_babysit $P com.dragon.read 2>/dev/null; CBS_MODE=
        echo done' | tr '\n' ' '
}
r=$(run verify-at-runtime); case "$r" in *stop:*) fail "light verify-at-runtime compile was stopped ($r)" ;; *done*) ;; *) fail "light run: $r" ;; esac
r=$(run speed); case "$r" in *stop:*) ;; *) fail "speed compile of a running app in front was not stopped ($r)" ;; esac
echo "compile-light-test: ok"
