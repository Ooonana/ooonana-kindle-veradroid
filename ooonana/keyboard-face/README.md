# Ooonana Kindle PW4 Preview 5: the default keyboard face

Preview 4 included the reference-style English Ooonana keyboard as an opt-in companion. This patch instead styles the existing default VeraIME, while leaving that optional keyboard alone.

- White keys, thin black outlines, small rounded corners, a vector Backspace icon and fitted key text.
- All eight bottom-row controls are retained. Put 123 first, keep the wider Space key, and move the language key to the right. The language key still changes English/Pinyin on tap; hold it to open the Android keyboard picker.
- Keep native number and symbol pages, candidate strip, Edit, cursor/selection, copy/paste, Caps Lock, options and learned dictionary. No change to event handlers, composition or keyboard default selection. The stock Enter action is displayed as Search, Done, etc., where appropriate.
- On top of exact Preview 4. Launcher styling, per-device settings, companion apps, installer and native files remain unchanged. This is a keyboard update, not a full launcher theme rewrite or a claim of pixel-perfect PW4 rendering.

## Build

Use the pinned legacy VeraIME APK from the private Preview 4 bundle. Its SHA-256 is pinned in package_preview5.py. Disassemble classes.dex at API 25. Run compile.sh with SDK, JAVAC, SMALI_JARS and KEYGRID paths set; KEYGRID is the pinned upstream VeraIME KeyGrid.java. Apply patch.py smali to a copy of the base disassembly with the built helpers, assemble, and use patch.py apk to replace only the DEX. Sign locally with the APK's existing identity. Do not publish signing material or packaged Android images.

Run package_preview5.py with exact Preview 4 ZIP, signed VeraIME APK, output ZIP and the Android build tools directory. Use the original adjacent packaging/package.py. This verifies signatures, exact root filesystem and outer changes, and all manifest digests.

Host tests exercise the row widths, label fit and icon sizing. API25 DEX compilation and package integrity are checked. Boot, touch, paint and E Ink behavior still need a real PW4 test.

## PW4 photo follow-up

The next build uses a bold Del key instead of the thin backspace drawing, and
shortens Symbols to Sym without changing its action. Accessible labels keep
the full names. The Quick Controls shortcut is now a single-line To Kindle
button with the full Return to Kindle screen-reader label. The password dialog
uses Hide keyboard. These source changes are not part of the existing
Preview 13 R1 installer or the Mono Quiet display-only patch.
