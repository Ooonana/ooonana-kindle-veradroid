# PW4 Preview 2

This source branch adds a four-column app drawer (three at narrow widths), search, and a swipeable icon-and-name Recents carousel with Previous/Next buttons. It reuses upstream app launch and task controls. The quick panel lays out the four existing screen modes in a 2×2 grid and leaves Full refresh as a separate action. The base is VeraDroid Legacy 0.9.88 Android 7.1.1 (API 25).

The compact nav strip is **Quick Controls → Recents → Home → Back → Refresh**. It uses the existing VeraHome window and retains its lock-screen behavior. Enable it under VeraHome Settings → Navigation → Navigation Method by choosing **Three keys.** or **Button + Gestures**. Swipe down to hide the buttons; swipe up on the bottom handle or tap it to restore them. If the stock bottom-edge swipe is assigned to Back, it can take precedence. Use tap or disable the separate **Row top from bottom: return** gesture. Hiding does not reclaim Android's reserved bottom inset.

## Companion apps

Ooonana English Keyboard and Ooonana Reader Hub may be preinstalled as ordinary Android apps. VeraIME remains selectable and Android's input defaults are unmodified. Reader Hub's Open once requires a compatible installed reader; the stock file picker does not provide persistent library access. Production app IDs differ from the stand-alone TEST APK IDs.

## Local build and packaging

Canonical VeraHome UI Java changes are in the upstream VeraHome source tree. Build with the upstream AOSP toolchain for source builds. The three smali helpers here support a separate private binary-overlay workflow for the exact English Preview 1: compile the additive Java helpers for API 25, disassemble them, apply only the guarded UI hook scripts to a fresh copy of the VeraHome DEX, and use the original application's legitimate signing lineage. No signing keys or original binaries are supplied here.

Set ANDROID_HOME to an SDK containing platform API 25 and Build Tools 34.0.0. With Java, Python 3.12 and OpenSSL available, set OOONANA_APP_KEYS to a **private** signing directory and run `bash ooonana/packaging/build-apps.sh`. Preserve the independent companion signing keys for future updates; never upload them.

```
python ooonana/packaging/package.py \
  --base /path/to/exact-english-preview1.zip \
  --apps ooonana/packaging/out \
  --build-tools "$ANDROID_HOME/build-tools/34.0.0" \
  --verahome /path/to/modified-verahome.apk \
  --output Ooonana-Kindle-PW4-Preview2.zip
```

The packager verifies all supplied APK signatures, content CRCs, image diffs and 264 bundle checksums. It preserves the installer/bootstrap and native contents. The code has not been booted on an actual PW4. The prior English Revision 3 report does not validate this package. This repository publishes source only; it does not distribute third-party system payloads or complete ROM binaries.
