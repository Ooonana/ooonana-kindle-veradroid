# Ooonana Reader Hub for VeraDroid

Optional source port of the independently authored [Reader Hub](https://github.com/Ooonana/ooonana-kindle/tree/4385997291d79468986a396321b8f6a0c9c6cd0f/apps/reader-hub) from Ooonana Kindle's Readom project. Apache-2.0, see [LICENSE](LICENSE) and original SPDX headers. No third-party APKs included.

This port targets Android 7.1 (API 25) and preserves the original private index format, read-only local provider allowlist, and a single-document grant obtained through Android’s system file picker. It does not bypass the picker, request broad media access, install APKs, ship a reading engine, or alter Kindle or launcher settings.

**Persistent library on 0.9.88:** The inspected image does not include Android DocumentsUI or ExternalStorageProvider. VeraHome’s picker returns a temporary read grant; it cannot populate a persistent library. Reader Hub therefore offers a separate **Open once** action on images with VeraHome’s picker. It explicitly starts VeraHome’s picker, only accepts the selected content URI when a temporary read grant is present, checks the type, and launches the Android chooser with read access only. It does not retain the URI or the book. Standard saved library records still require a compatible DocumentsUI and persistable read grants. Both flows require an installed reader that handles the selected content URI and format. Neither flow has been runtime-tested on a Kindle.

The API 25 backport replaces API 26 classes with a format-compatible bounded Base64 codec and a same-directory, fail-closed Android/Linux rename. `bash tests/run-host.sh` covers the pure model and verifies the manifest. Build the unsigned app using `ANDROID_HOME=/path/to/sdk bash build.sh` with API 25, Build Tools 34.0.0, and a Java compiler. There is no release signing key.


The separately delivered test APK was built from a scratch copy: replace the dot-form package name with `org.ooonana.readerhub.pw4preview` in the manifest, Java sources, and host test assertions, keeping source paths unchanged, and change the display label and activity heading to Ooonana Reader Hub (Test). It is signed with a disposable test key: the same package cannot be updated in place with a different signing key. The key is not retained or published.
