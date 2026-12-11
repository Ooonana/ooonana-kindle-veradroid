# Ooonana Kindle PW4 Preview 6: rounded ink theme

See [DESIGN.md](DESIGN.md) for the approved target and visual rules. This patch is on the exact Preview 5 base. It changes only VeraHome DEX, not any settings schema, update path, APK identity, keyboard, reader components, Bluetooth/Wi-Fi logic, native code or installer.

Use Android API 25 and Build Tools 34.0.0, matching signer and smali tools. Run compile.sh with SDK, JAVAC, SMALI_JARS set to their installed paths. Run patch.py smali on disassembled Preview 5 VeraHome with build/helpers, compile the merged smali at API25, and run patch.py apk BASE_APK DEX UNSIGNED_APK. Sign locally with the base signer; don't publish signer material or system images. To build the offline package, run package_preview6.py BASE_ZIP SIGNED_APK OUTPUT_ZIP BUILD_TOOLS_DIR with the adjacent packaging helper. Input SHA and exact archive changes are checked.

Validation: host tests cover frame geometry and contrast, plus existing navigation and Recents tests. Compared every original launcher method and checked the original action listeners and host calls. Checked the built DEX and signatures and all 264 inner digests. No physical PW4 boot, visual fidelity, or E Ink refresh claim.
