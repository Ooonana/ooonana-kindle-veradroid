Ooonana Kindle PW4 • Preview 13 R1 Community Update 2

Use this in-place update on a working Preview 13 R1 installation with UI
Update 1 and Mono Quiet. It isn't a clean-install or Kindle firmware ZIP.
Keep the original installer if you need it for recovery.

- Compact English-only keyboard: no Pinyin switch or extra Hide buttons.
  Bigger Shift, Backspace, Symbols, and Done targets; the nav arrow remains.
- Reviewed English copy and Android locale en-US (not Wi-Fi region/timezone).
- Mono Quiet stays active across ordinary app switches with Fast or Ultra-fast
  selected. Manual Refresh still works.
- Optional Stop framework mode frees more Kindle RAM while in Android.
  It does not stop lab126_gui or change the Kindle firmware.

On Windows with PowerShell 7 and Ubuntu WSL:
1. Quit Android fully and connect the Kindle from the regular Kindle home.
2. Extract and run .\Install-PW4-Update.ps1 -DriveLetter G (replace G as needed).
   Add -StopKindleFramework to prioritize RAM; otherwise keep your setting.
3. Keep it connected until both parts verify. Safely eject and relaunch Android.
The updater needs roughly 1.6 GB free on the PC temp drive and Kindle.

It checks the installed file hashes, updates a disposable copy of the Android
image, checks the filesystem, verifies the USB copy, then replaces the image.
It keeps your Android app data and doesn't reset your Kindle or change books.
A prerelease: the update and keyboard were checked off-device; the physical
display and power controls have not been checked with this build.


Source notes: the release ZIP contains the signed APK payloads; Git contains
only source, literal mappings, and updater scripts. The localization mapping
is class-scoped and preserves format placeholders. The final keyboard overlay
takes the reviewed English VeraIME as input, disables the language switch
and Pinyin initialization, and removes the Chinese IME subtype declaration.
The display source delta is in [mono-quiet-apps.patch](../pw4-refresh/mono-quiet-apps.patch).
