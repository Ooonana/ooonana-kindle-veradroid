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
oldhome=9d8f9dc14d938494e41fff50a36a3fa49845c893c625c86514d288ca82bf8088
oldime=d1f69acb31c7bdf30d5733ab5e98a71e7715d4d91fbd0c03bc8ac8ff139c593a
newhome=392d2254e0ba055e540e6869d0653902edc1d45e008113d4d2ab0540639b5e00
newime=f0d0edfab72ead4f4f595f7982ec57c0e5082eddc63cfc8bdc4fa6d9097c8cff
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
grep -qx 'ro.product.locale=en-US' "$base/build.prop" || {
  echo 'Unexpected Android locale default; not updating this image.'
  exit 1
}
data="$mnt/data"
prop="$data/property"
locale="$prop/persist.sys.locale"
if [[ ! -d "$data" || -L "$data" || ! -d "$prop" || -L "$prop" || -L "$locale" ]]; then
  echo 'Unexpected Android property directory; not updating this image.'
  exit 1
fi
if [[ -e "$locale" ]]; then
  [[ -f "$locale" && $(stat -c '%u:%g:%h' "$locale") == 0:0:1 ]] || {
    echo 'Unexpected Android locale property metadata; not updating this image.'
    exit 1
  }
fi
mapfile -t homes < <(find "$base/app" "$base/priv-app" -maxdepth 2 -type f -name VeraHome.apk 2>/dev/null)
mapfile -t imes < <(find "$base/app" "$base/priv-app" -maxdepth 2 -type f -name VeraIME.apk 2>/dev/null)
if (( ${#homes[@]} != 1 || ${#imes[@]} != 1 )); then echo 'Expected one copy of each APK'; exit 1; fi
h=${homes[0]}; i=${imes[0]}
before_h=$(hash "$h"); before_i=$(hash "$i")
if [[ "$before_h" == "$newhome" && "$before_i" == "$newime" ]]; then
  update_apks=0
else
  update_apks=1
fi
case "$before_h" in "$oldhome"|"$newhome"|"f7a481d50b2a0411b4a39a088c0069cadb320ea8c453a6a903ea004a5a896885") ;; *) echo 'Unexpected VeraHome baseline'; exit 1 ;; esac
case "$before_i" in "$oldime"|"$newime"|"43f7fdfdf28421bd2a0c5c5019d015673efe416d206c861104119954a9cda84c"|"ce4244c53abfba644119d689f2844e904223ed92ef64a0a640605806ed888c41") ;; *) echo 'Unexpected VeraIME baseline'; exit 1 ;; esac
# Overwrite only the two existing files on the scratch image, retaining inodes,
# permissions, owner and SELinux extended attributes.
if [[ "$update_apks" == 1 ]]; then
  cat -- "$home" > "$h"
  cat -- "$ime" > "$i"
fi
[[ $(hash "$h") == "$newhome" && $(hash "$i") == "$newime" ]]
# Android 7.1 init reads these as root-only, root-owned persistent properties.
# Do not write timezone, Wi-Fi country, the Kindle region, or account settings.
if [[ -f "$locale" ]]; then
  printf '%s' en-US > "$locale"
  chmod 600 "$locale"
else
  (umask 077; set -o noclobber; printf '%s' en-US > "$locale")
fi
[[ $(cat "$locale") == en-US && $(stat -c '%u:%g:%a:%h' "$locale") == 0:0:600:1 ]]
sync -f "$mnt"
umount "$mnt"
e2fsck -fn "$image"
echo 'Verified both APKs, Android en-US, and the scratch filesystem.'
