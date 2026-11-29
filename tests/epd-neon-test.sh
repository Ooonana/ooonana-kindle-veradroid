#!/bin/sh
# display/epd.c pixel loops: the NEON build (what ships; 16 pixels per step, tails for panel widths like 1236 / 1248) must give
# bit-identical results to the scalar build (rgba_to_y8_opaque, rgba_to_y8_fast, lightf_pass; invert / light filter / darken).
# Both are built for 32-bit ARM (docker image vdcross-legacy:gcc5-glibc219 + FBInk headers) and run under qemu-arm: the NEON
# paths are not compiled on a x86 host, so no other test here exercises them.   Run: sh tests/epd-neon-test.sh
set -eu
R=$(cd "$(dirname "$0")/.." && pwd)
FB=${FBINK_DIR:-${VD_BUILD:-$HOME/veradroid-build}/rot/FBInk}
IMG=${CROSS_IMG:-vdcross-legacy:gcc5-glibc219}
command -v docker >/dev/null 2>&1 && command -v qemu-arm >/dev/null 2>&1 && [ -f "$FB/fbink.h" ] || { echo "epd-neon-test: needs docker + qemu-arm + FBInk headers; skipped"; exit 0; }
T=$(mktemp -d /tmp/vdneon-test.XXXXXX)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/display" "$T/tests/epd"
cp "$R/display/epd.c" "$R/display/badge_font.h" "$T/display/"; cp "$R/tests/epd/neon_test.c" "$R/tests/epd/fbinkstub.c" "$T/tests/epd/"
docker run --rm -v "$T":/w -v "$FB":/fbink:ro "$IMG" sh -c '
set -e; cd /w; CC="arm-linux-gnueabihf-gcc -O2 -static -pthread -Wall -Wno-unused-function -I /fbink"
$CC -mfpu=neon tests/epd/neon_test.c tests/epd/fbinkstub.c -lm -o neon
$CC -mfpu=vfpv3-d16 tests/epd/neon_test.c tests/epd/fbinkstub.c -lm -o scalar
arm-linux-gnueabihf-objdump -d neon | grep -q vld4 || { echo "the NEON build has no NEON loads: not testing the shipped path"; exit 1; }
arm-linux-gnueabihf-objdump -d scalar | grep -q vld4 && { echo "the scalar build has NEON loads"; exit 1; }
exit 0'
qemu-arm "$T/neon" > "$T/n.out"
qemu-arm "$T/scalar" > "$T/s.out"
n=$(wc -l < "$T/n.out" | tr -d ' ')
if cmp -s "$T/n.out" "$T/s.out"; then echo "ok: NEON == scalar on $((n - 1)) cases ($(tail -n 1 "$T/n.out"))"; else echo "FAIL: NEON and scalar differ"; diff "$T/n.out" "$T/s.out" | head -10; exit 1; fi
