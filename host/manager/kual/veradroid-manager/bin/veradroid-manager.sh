#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# KUAL entry wrapper for VeraDroid Mainline Unified Manager
set -eu
SELF_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
if [ -r /mnt/base-us/veradroid/manager/veradroid-manager.sh ]; then
    exec /bin/sh /mnt/base-us/veradroid/manager/veradroid-manager.sh "$@"
elif [ -r /mnt/us/veradroid/manager/veradroid-manager.sh ]; then
    exec /bin/sh /mnt/us/veradroid/manager/veradroid-manager.sh "$@"
elif [ -r "$SELF_DIR/../veradroid-manager.sh" ]; then
    exec /bin/sh "$SELF_DIR/../veradroid-manager.sh" "$@"
elif [ -r "$SELF_DIR/veradroid-manager-core.sh" ]; then
    exec /bin/sh "$SELF_DIR/veradroid-manager-core.sh" "$@"
elif [ -r "$SELF_DIR/../../../veradroid-manager.sh" ]; then
    exec /bin/sh "$SELF_DIR/../../../veradroid-manager.sh" "$@"
else
    echo "ERROR: veradroid-manager.sh not found" >&2
    exit 1
fi
