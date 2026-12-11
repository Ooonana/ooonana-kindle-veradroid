# Ooonana Kindle PW4 Preview 3: presentation cleanup

For the exact Preview 2 offline image (SHA-256 pinned in package_preview3.py). No Android/native image components except the two copies of the launcher APK change. No change to the keyboard, Reader Hub, updater behavior, package IDs, preferences, paths, permissions, installer or bootstrap.

Launcher: Ooonana Kindle label, title defaults, About attribution, English onboarding, navigation and display labels, transfer copy, lunar calendar text, and local web console branding. Upstream name remains on About, upstream services/updates, and literal VeraDroid storage paths. Prior custom titles are not overwritten. Some third-party app/online text, advanced legacy strings and the stock Kindle-side names can still appear. This patch does not block upstream OTA; stock updates can replace the preview.

1. Disassemble the exact Preview 2 VeraHome classes.dex with baksmali API 25.
2. Run `python polish.py smali PATH_TO_DISASSEMBLY changes.json`. The script refuses missing expected inputs.
3. Assemble the revised smali with smali API 25; run `python polish.py apk PREVIEW2_VERAHOME_APK ASSEMBLED_DEX UNSIGNED_APK`, then sign with the existing appropriate signer. Do not package signing material.
4. Run `python package_preview3.py PREVIEW2_ZIP SIGNED_APK NEW_ZIP ANDROID_BUILD_TOOLS_DIR`.

Verification: assembled DEX parses, exact manifest label diff, web JavaScript parses, same signer, companion signatures/IDs checked, 264 inner hashes checked, exact package deltas checked. Keyboard/Reader Hub, navigation and Recents host checks passed. No physical PW4 boot, layout or gesture QA.
