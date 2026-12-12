Ooonana Kindle Paperwhite 4 - Preview 13 R1 UI Update 1

This is a Windows-side updater for an existing, working Preview 13 R1 install.
It is NOT a clean installer and must NOT be copied to the Kindle update folder.
Requirements: PowerShell 7, an Ubuntu WSL distribution with loop-mount support
and e2fsck, and roughly 1.6 GB free on the Kindle and your PC's temp drive.

1. Quit Android completely to the regular Kindle home screen and connect USB.
2. Extract this ZIP on Windows. In PowerShell 7, run:
   .\Install-PW4-UI.ps1 -DriveLetter G
   Replace G with the Kindle drive letter. Use -WhatIf to check the target.
3. Wait for verification, then safely eject and launch Android normally.

The updater checks the exact Preview 13 R1 APK hashes, modifies a PC-side
copy, checks the ext4 filesystem, verifies a staged copy, and then replaces
only the existing VeraDroid Android image file. It does not touch Kindle
firmware, books, the nav bar, or refresh settings such as Mono Quiet.
Changes: single-line To Kindle, thicker Backspace and Shift icons, greater key
spacing, and no duplicate Hide buttons. Use the nav bar's existing down arrow.

This is a prerelease. If validation fails, stop rather than trying a fresh
install or uninstalling either replacement app.
