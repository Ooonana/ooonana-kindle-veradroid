# Ooonana Audio Lab (desktop proof of concept)

This is a tested, standalone PCM volume filter, not an Android HAL or a Bluetooth driver. It does not pair earphones, open an audio device, change Kindle volume, or modify an installer. Feed it **raw** signed 16-bit little-endian interleaved samples, not a WAV header. The downstream audio player is responsible for rate, channel count, pacing and output selection.

```sh
python3 test_pcm_gain.py
cc -std=c99 -Wall -Wextra -O2 pcm_gain.c -o pcm_gain
./pcm_gain 15 < input.s16le > quiet.s16le
```

Volume is attenuation only, 0 to 100. The helper uses bounded memory and returns failure for a partial final sample or I/O error. It processes at fixed gain per invocation and does not yet implement live changes or ramping. No external dependencies beyond a C compiler and Python for tests.

## Plan for real PW4 Bluetooth media sound

1. First, verify that stock Kindle playback (VoiceView or an audiobook) actually comes out of paired earphones. Amazon documents [PW4 Bluetooth support](https://digprjsurvey.amazon.com/csad/help/node/GK33S847NN4V6Y83) and [the stock pairing steps](https://digprjsurvey.amazon.com/csad/help/node/TIHMXAou9Wm1q17sg5).
2. In a separately approved device session, identify the installed firmware/ABI and see if the **stock** GStreamer 0.10 registry exposes Amazon's `mixersink` (read-only check: `gst-inspect-0.10 mixersink` if the CLI exists). The [KOReader audiobook plugin's implementation](https://github.com/stradichenko/audiobook.koplugin/blob/master/docs/PLATFORM_AUDIO.md) and [KinAMP build](https://github.com/kbarni/KinAMP/blob/main/CMakeLists.txt) use raw PCM to `mixersink`. The plugin reports a soft-float loader for PW4 through 5.16.2.1.1 and hard-float from 5.16.3; determine the actual loader on the device rather than assuming. The inspection command's absence alone does not mean the sink is absent.
3. Use a short, quiet tone and a firmware-compatible host helper to prove that PCM plays through the already-paired earphones. Test only without replacing Kindle's Bluetooth stack. Do not ship the helper without reviewing its source and redistribution terms. A verified built-in `playermgr` route may also prove single-file playback, but is not a system-wide PCM stream.
4. Only after that passes, prototype a VeraDroid Android output HAL and policy that transmit playback over a restricted **local-only** endpoint to a small Kindle-side adapter. Use one output stream initially, use bounded buffering and start the host adapter only when needed. Route Android media volume to stream attenuation (not both a HAL gain and software gain); use a short ramp on changes and avoid changing global Kindle or headset volume on boot.
5. Demonstrate Android app sound, mute, volume changes, stop/standby, no-sink behavior, reconnect and sleep/wake on the actual device. Preserve the existing VeraDroid input bridge and its pairing controls. Disconnect must stop playback cleanly. Leave the experimental audio setting unavailable until those checks pass.

[VeraDroid pinned Bluetooth design](https://github.com/xyc0677/veradroid/blob/254e3bb60ac83956928581167f85d12bc825e855/docs/bluetooth.md#L7-L33) says Kindle owns the Bluetooth controller and the current bridge is for input. Both checked rootfs archives lack an installed Bluetooth APK and primary/A2DP audio HAL. The audio feature is not delivered by these files.
