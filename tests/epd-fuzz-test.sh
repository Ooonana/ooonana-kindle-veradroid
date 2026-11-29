#!/bin/sh
# Fuzz / stress test of display/epd.c (veradroid-epd) under AddressSanitizer + UBSan: random FIFO lines (every command with
# hostile arguments, garbage bytes, over-long lines, rectangles outside the screen), random pictures, six argument sets
# (plain / rotated / colour / pace + flash). Pass: alive, no sanitizer report, and idle (< 5 % CPU) once the input stops.
# Needs Linux with gcc (sanitizers), python3 and fbink.h (FBINK_DIR, as epd-test.sh).
#   sh tests/epd-fuzz-test.sh [seconds per run (default 20)] [seed]     FUZZ_VALID=0.8: mostly valid commands (state machine)
set -eu
R=$(cd "$(dirname "$0")/.." && pwd)
FB=${FBINK_DIR:-${VD_BUILD:-$HOME/veradroid-build}/rot/FBInk}
[ -f "$FB/fbink.h" ] || { echo "epd-fuzz-test: no fbink.h in $FB (set FBINK_DIR)"; exit 1; }
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
gcc -O1 -g -fsanitize=address,undefined -pthread -I "$FB" "$R/display/epd.c" "$R/tests/epd/fbinkstub.c" -lm -o "$T/epd"
python3 "$R/tests/epd/fuzz.py" "$T/epd" "${1:-20}" ${2:+"$2"}
