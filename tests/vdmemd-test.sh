#!/bin/sh
# tools/vdmemd/vdmemd_test.c (unit tests with a mocked /proc): builds and runs it. Needs a C compiler and Linux headers (sched_setscheduler, ioprio);
# audit r108 #8 / #9: only cached (adj >= 900) subprocesses are hunted and a respawning one is given up on; SCHED_IDLE only for cached apps;
# the frozen flag follows /proc/<pid>/stat.
cd "$(dirname "$0")/.." || exit 2
[ "$(uname -s)" = Linux ] || { echo "vdmemd-test: skipped (needs Linux)"; exit 0; }
command -v cc >/dev/null 2>&1 || { echo "vdmemd-test: skipped (no cc)"; exit 0; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cc -O1 -o "$T/vdmemd_test" tools/vdmemd/vdmemd_test.c 2>"$T/cc.err" || { cat "$T/cc.err"; echo "FAIL vdmemd_test does not build"; exit 1; }
"$T/vdmemd_test" > "$T/out" 2>&1 || { tail -5 "$T/out"; echo "FAIL vdmemd_test"; exit 1; }
grep -q 'vdmemd_test: ALL PASS' "$T/out" || { tail -5 "$T/out"; echo "FAIL vdmemd_test did not finish"; exit 1; }
echo "vdmemd-test: ok"
