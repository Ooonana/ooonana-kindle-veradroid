#!/bin/sh
# Fuzz / stress test of input/vinput.c (veradroid-input) under AddressSanitizer + UBSan, on the fake evdev / uinput shim of
# vinput-test.sh: random plausible and hostile event frames for protocol B / A / A+ids / single touch (also rotated), --inject
# lines and USR1 / USR2. Pass: alive, exit 0, no sanitizer report, and a finger left down with no events = sleeping (< 5 % CPU).
# (signed-overflow checks are off: panel values come from the kernel, INT_MIN never reaches the rotation maths on a real panel)
#   sh tests/vinput-fuzz-test.sh [seconds per run (default 10)] [seed]      Linux + gcc + python3
set -eu
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
gcc -O1 -g -fsanitize=address,undefined -fno-sanitize=signed-integer-overflow "$R/input/vinput.c" -o "$T/vinput"
gcc -O2 -shared -fPIC -o "$T/fakeevdev.so" "$R/tests/vinput/fakeevdev.c" -ldl
python3 "$R/tests/vinput/fuzz.py" "$T/vinput" "$T/fakeevdev.so" "${1:-10}" ${2:+"$2"}
