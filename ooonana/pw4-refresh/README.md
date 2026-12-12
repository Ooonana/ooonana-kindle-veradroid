# Paperwhite 4: Mono Quiet refresh update

This source-only patch is for the existing Ooonana Kindle Preview 13 R1 installation (VeraDroid Legacy 0.9.88, Paperwhite 4). The maintainer tested Mono Quiet on a physical PW4 running Kindle firmware 5.14.3 and confirmed it removed the extra flash in their screen-switching scenario. This is not a guarantee against all flashes or ghosting.

This update changes only the display settings and host display startup scripts. It does not change the kernel, e-ink driver binary, firmware, Android image, books, nav bar, or Return to Kindle button. No reinstall is needed.

## Refresh profiles

The profile is read from `veradroid/state/display-refresh.txt` on the Kindle USB volume. Put exactly one of the following values in the file, safely eject, and start Android normally.

| Profile | Behavior |
| --- | --- |
| `mono-quiet` | Fast/A2 monochrome, with the delayed grayscale cleanup disabled. Manual Refresh still works. May leave more ghosting. |
| `mono` | Fast/A2 monochrome, with delayed grayscale cleanup. |
| `mono-adaptive` | Use A2 for monochrome fast updates and allow the driver to choose grayscale for larger changes. |
| `adaptive` | Use A2 for fast interaction and allow grayscale on larger changes, without the monochrome override. |
| `fast` | No monochrome override; automatic idle cleanup on PW4 Fast/A2. This is also the fallback if the profile file is absent. |
| `full` | Opt back into Preview 13's automatic full refresh on launcher transitions. |

The monochrome profiles apply to Fast or A2, not Balanced or Quality. Explicit per-app mode or preset selections can override the profile. Use A2 for the adaptive hybrid. This update does not disable explicit or independently configured full refreshes.

## Patch and verification

Apply [the source patch](preview13-refresh.patch) to a PC-side copy of the **unmodified Preview 13 R1** `veradroid/boot/lib` scripts, not to an already patched copy. From that working copy, use `git -c core.autocrlf=false apply --check -- /path/to/preview13-refresh.patch`, then the same command without `--check`. Verify both hashes before copying the scripts back. Copy settings.sh before container.sh, with Android fully exited. Skip copying any file that already matches the patched hash.

| File | Original SHA-256 | Patched SHA-256 |
| --- | --- | --- |
| settings.sh | `5919b53ef7d5c009635b853434d8539a061c27417f529f8e2cb17b27f21d1ec3` | `d2f4a2232f97b029ea4942126fbba8f7e1b45585fdcc5c541f26271356bfdd8a` |
| container.sh | `eb32a5c8bb6c7c0d30bd5a1def60e39fc334f935033a9099f5e2414ac40c500f` | `a13337f2a58c0282956bd071fc360a14b78f7d8fde5c2c463430efbb7e700b98` |

Shell syntax and profile selection were checked for all six profiles, both fast presets, per-app cleanup overrides, and non-PW4 behavior. The patch was reapplied to the original pair and reproduced the verified device script hashes.
