# Ooonana Kindle for Paperwhite 4

This branch is an unofficial English-first VeraDroid source fork. [VeraDroid](https://github.com/xyc0677/veradroid) and its contributors remain credited under the upstream license and notices. It is separate from the [Readom-based Ooonana Kindle](https://github.com/Ooonana/ooonana-kindle) (Paperwhite 3, Android 8.1). The Paperwhite 4 build uses VeraDroid Legacy 0.9.88 (Android 7.1.1/API 25); the base is pinned to that revision, not the latest upstream main.

## Preview scope

- English dates and AM/PM in the status bar, both quick panels and recent activity.
- Shorter text on the stock keyboard, without changing its actions.
- Optional [Ooonana English Keyboard port](keyboard/README.md) compiled for API 25. It is not the default, not installed automatically, and does not replace VeraIME.
- No changes to the installer, Linux kernel, native components, or Kindle firmware.

The owner reported successful Paperwhite 4 operation with the earlier English Revision 3 package. That result does not verify this branch, the new UI preview, or the companion keyboard on hardware. This branch contains the targeted source edits; it is not a full source recreation of the earlier private translation package. Run `java ooonana/tests/DateSmoke.java` for the deterministic date-format check. No system image, APK, keys or device data are published here.

## Tested Preview 13 R1 display update

See [PW4 refresh profiles and patch](pw4-refresh/README.md) for the owner-verified Mono Quiet update. This source-only change applies to an existing Preview 13 R1 install and is independent of the UI snapshot on this branch.

## Preview 13 R1 Community Update 2

See the [combined updater and source notes](pw4-update2/README.md) for the compact English-only keyboard, en-US locale, and Mono Quiet across apps. The release is for an existing UI Update 1 install, not a full installer.
