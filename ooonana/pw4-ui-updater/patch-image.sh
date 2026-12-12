#!/bin/bash
set -euo pipefail
image=$1
home=$2
ime=$3
[ -f "$image" ] && [ -f "$home" ] && [ -f "$ime" ]
mnt=$(mktemp -d)
cleanup() { if mountpoint -q "$mnt"; then umount "$mnt"; fi; rmdir "$mnt"; }
trap cleanup EXIT
hash() { sha256sum -- "$1" | cut -d' ' -f1; }
oldhome=fe469694e04643f0b510e78b174e77015f765ff7ecc7a74e7e8545060ca95572
oldime=d019e1fc0abff9e8bc928e173a50eccb6d98b3dead870e332c3e7814665f1689
newhome=9d8f9dc14d938494e41fff50a36a3fa49845c893c625c86514d288ca82bf8088
newime=d1f69acb31c7bdf30d5733ab5e98a71e7715d4d91fbd0c03bc8ac8ff139c593a
[[ $(hash "$home") == "$newhome" && $(hash "$ime") == "$newime" ]]
mount -t ext4 -o loop,rw,nodev,nosuid,noexec "$image" "$mnt"
base=
for d in "$mnt/rootfs/system" "$mnt/system"; do
 if [ -d "$d" ] && [ ! -L "$d" ]; then
   [ -z "$base" ] || { echo 'Ambiguous Android layout'; exit 1; }
   base=$d
 fi
done
[ -n "$base" ]
mapfile -t homes < <(find "$base/app" "$base/priv-app" -maxdepth 2 -type f -name VeraHome.apk 2>/dev/null)
mapfile -t imes < <(find "$base/app" "$base/priv-app" -maxdepth 2 -type f -name VeraIME.apk 2>/dev/null)
if (( ${#homes[@]} != 1 || ${#imes[@]} != 1 )); then echo 'Expected one copy of each APK'; exit 1; fi
h=${homes[0]}; i=${imes[0]}
before_h=$(hash "$h"); before_i=$(hash "$i")
if [[ "$before_h" == "$newhome" && "$before_i" == "$newime" ]]; then echo 'APK update already present'; exit 0; fi
if [[ "$before_h" != "$oldhome" || "$before_i" != "$oldime" ]]; then echo 'Preview 13 R1 APK baseline differs; not updating.'; exit 1; fi
# Overwrite only the two existing files on the scratch image, retaining inodes,
# permissions, owner and SELinux extended attributes.
cat -- "$home" > "$h"
cat -- "$ime" > "$i"
[[ $(hash "$h") == "$newhome" && $(hash "$i") == "$newime" ]]
sync -f "$mnt"
umount "$mnt"
e2fsck -fn "$image"
echo 'Verified both APKs and the scratch filesystem.'
