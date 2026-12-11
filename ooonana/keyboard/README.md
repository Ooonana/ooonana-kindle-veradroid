# Ooonana English Keyboard for VeraDroid

An optional, offline English keyboard for API 25+. The app does not replace VeraIME. The user chooses when to enable and switch keyboards in Android settings. No learning, logging, requested network/storage permissions, JNI, or background worker.

QWERTY, shift, two symbols pages, numeric/phone fields and editor actions are retained. Backspace and keyboard switching use high-contrast vector icons with accessible names. Action labels stay on a single line and fit available width.

See [UPSTREAM.md](UPSTREAM.md) for the exact source pin and license. This companion source does not contain a production signer.

Run `bash tests/run-host.sh` for upstream pure-Java layout tests. To build an **unsigned** APK, use `ANDROID_HOME=/path/to/sdk bash build.sh` with the API 25 platform installed, JDK 17+ and Android build tools 34.0.0. Review the APK manifest and sign with a project-managed developer key only if a runtime test is authorized. Test against VeraDroid before considering inclusion, especially password fields, symbol pages, small screen layouts, and switching back to VeraIME.
