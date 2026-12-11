# Ooonana Kindle PW4 Preview 4: Settings fixes

This launcher-only patch targets the exact private Preview 3 ZIP and launcher (see SHA pins).
It preserves upstream attribution, hardware capability checks, Basic/Advanced and Compact mode,
saved network and pairing actions, gestures, device and recovery menus, and companion APKs.

- In Blocks, My Kindle → Launcher & appearance → App grid, wallpaper & icons → Apps per row
  now honors the shared 2–5 preference. Before a preference is set, use 3 columns below 320dp
  or 4 otherwise. The menu shows the adaptive default in Blocks and keeps Classic’s original default.
  Include the unset preference in the Apps cache signature so a first change to 3 invalidates it.
- The tile style gets the actual native label view and finds the icon beside it, so pin/hidden badges
  can no longer be mistaken for the icon. Keep badge text available to accessibility.
- Improve the inherited launcher settings and Wi-Fi/Bluetooth labels/status messages without changing
  routing, connection operations, hardware detection, or settings storage. There is no system-wide
  redesign and some legacy/third-party text can remain.

## Build and test

Use Android API 25, Android Build Tools 34.0.0, Java for target 8, baksmali/smali, Python and the matching
private Preview 3 launcher APK. Compile the helper sources with compile-only stubs, and never package
the stubs. Run `compile.sh` with SDK, JAVAC, SMALI_JARS set to your paths. Disassemble Preview 3 classes.dex,
run `python patch.py smali INPUT_TREE build/helpers build/changes.json`, then assemble API25 DEX.
Use `python patch.py apk PREVIEW3_LAUNCHER NEW_DEX UNSIGNED_APK` and verify the signed APK with the
same identity as the baseline. Do not distribute signing material. Run
`python package_preview4.py PREVIEW3_ZIP SIGNED_APK OUTPUT_ZIP BUILD_TOOLS` with the adjacent original
`packaging/package.py` available.

Host checks exercise column selection, exact width thresholds, tile child handling and font sizing.
Physical PW4 boot, touch, E Ink, real Wi-Fi/Bluetooth use, and label fit at every setting need device QA.
