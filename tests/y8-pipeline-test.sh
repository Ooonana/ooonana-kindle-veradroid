#!/bin/sh
# Host unit test & benchmark for Y8 (1B/px) zero-copy direct pipeline (hwcomposer.kindle + display/epd.c + host scripts).
set -eu
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/kfb"
gcc -O2 -std=gnu99 -Wall -Wno-unused-function -pthread -DKFB_DIR="\"$T/kfb\"" -I"$R/tests/hwc/include" -I"$R/android/hwcomposer" \
    -o "$T/y8_test" "$R/tests/hwc/y8_test.c" -lm
rc=0
for mode in y8 color; do
    rm -f "$T/kfb"/*
    echo "64 48" > "$T/kfb/info"; echo 30 > "$T/kfb/hz"; echo 51 > "$T/kfb/hwc.dim"
    dd if=/dev/zero of="$T/kfb/fb" bs=$((64 * 48 * 4)) count=2 2>/dev/null
    mkfifo "$T/kfb/epd.fifo"
    if [ "$mode" = y8 ]; then
        : > "$T/kfb/y8"
        : > "$T/kfb/y8.ok"
        dd if=/dev/zero of="$T/kfb/fb.y8" bs=$((64 * 48)) count=1 2>/dev/null
    fi
    "$T/y8_test" "$T/kfb" "$mode" || rc=1
    if [ "$mode" = y8 ] && [ -e "$T/kfb/fb2" ]; then
        echo "FAIL y8: fb2 was created in Y8 mode"; rc=1
    fi
    if [ "$mode" = color ] && [ -e "$T/kfb/fb.y8" ]; then
        echo "FAIL color: fb.y8 was created in color mode"; rc=1
    fi
done
# Verify epd.c has Y8 direct path + color guard
grep -q '"/y8.ok"' "$R/display/epd.c" || { echo "FAIL epd.c missing y8.ok"; rc=1; }
grep -q 'forcing Y8 direct path off' "$R/display/epd.c" || { echo "FAIL epd.c missing color guard"; rc=1; }
# Verify Colorsoft config disables Y8
grep -q '^KFB_Y8=0' "$R/host/pw6/models/cs.conf" || { echo "FAIL cs.conf missing KFB_Y8=0"; rc=1; }
# Verify prebuilt binaries carry Y8 support
for so in "$R"/host/*/bin/hwcomposer.kindle.so; do
    grep -q 'y8=%d' "$so" || { echo "FAIL $so missing Y8 support"; rc=1; }
done
for epd in "$R"/display/bin/veradroid-epd "$R"/host/pw6/bin/veradroid-epd "$R"/host/k49/bin/veradroid-epd; do
    grep -q 'Y8 direct path enabled' "$epd" || { echo "FAIL $epd missing Y8 support"; rc=1; }
done
[ $rc = 0 ] && echo "y8-pipeline-test: ok"
exit $rc
