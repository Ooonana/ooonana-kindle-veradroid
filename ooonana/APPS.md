# Ooonana apps on VeraDroid PW4

Keep VeraHome as the launcher and VeraIME as the default input method. Optional apps install separately; none changes the Kindle firmware, VeraDroid host services, or E Ink driver.

The [Readom project's repository](https://github.com/Ooonana/ooonana-kindle/tree/f463c366d8f8109c6f118729559b9743dad8b719) has no tracked APK/AAB, and its [Releases](https://github.com/Ooonana/ooonana-kindle/releases) page does not supply production APKs. The original Readom user apps are mostly API 27. VeraDroid Legacy 0.9.88 is API 25. The two useful candidates below were rebuilt from source; this branch does not ship binaries.

| Candidate | PW4 decision |
| --- | --- |
| [Ooonana English Keyboard](keyboard/README.md) | Optional API 25 port: monochrome keys, icon backspace, no network permission. VeraIME remains installed. |
| [Ooonana Reader Hub](reader-hub/README.md) | Optional API 25 port: Open once via VeraHome picker and a compatible installed reader. Saving a persistent library is disabled without the standard DocumentsUI picker. |
| [E Ink Center](https://github.com/Ooonana/ooonana-kindle/tree/f463c366d8f8109c6f118729559b9743dad8b719/apps/eink-center) | Do not bring across the inactive Readom-specific service. Keep VeraDroid's existing front light and refresh controls, and consider a UI-only redesign there instead. |
| Ooonana Launcher | Do not replace the tested VeraHome. Its existing library, quick controls, and Kindle exit path are part of the value of this base. |
| Readom BrowserName, PinyinIME, WeReadInstaller | Not useful side-loads: a system overlay, redundant input method, and Readom-specific privileged app provisioning, respectively. Not bundled. |

The companion builds passed host and packaging checks, not an Android runtime or Kindle test. Try them individually before considering any preinstall. In particular, Reader Hub is a handoff utility, not a reading engine, and file opening requires a reader that accepts Android content URIs.
