#!/bin/sh
# 2026-11-29 website feedback fixes (static checks; JVM / emulator evidence is in the commit messages).
cd "$(dirname "$0")/.." || exit 2
S=android/packages/VeraHome/src/com/veradroid/home
fail=0
need()   { grep -qE "$2" "$1" || { echo "FAIL $(basename "$1"): $3"; fail=1; }; }
forbid() { grep -qE "$2" "$1" && { echo "FAIL $(basename "$1"): $3"; fail=1; } || true; }

# (3) the top-left "back to Kindle" button asks first (setting confirm_exit, default on)
need   $S/HomeActivity.java 'void exitToKindle\(\)' 'no exitToKindle()'
need   $S/HomeActivity.java 'getBoolean\(EXIT_CONFIRM_KEY, true\)' 'confirmation must default to on'
need   $S/HomeActivity.java 'Kind\.EXIT, 28, [^;]*\n?' 'exit icon'
awk '/Icons.Kind.EXIT, 28/{f=1} f&&/onClick/{print; exit}' $S/HomeActivity.java | grep -q 'exitToKindle()' || { echo "FAIL HomeActivity: EXIT icon must call exitToKindle()"; fail=1; }
need   $S/HomeActivity.java '"回到 Kindle 前确认"' 'settings switch for the confirmation'

# (4) time zone can be picked by hand (host key TZ_OVERRIDE, see also tests/tz-override-test.sh)
need   $S/HomeActivity.java 'TZ_OVERRIDE=' 'settings page cannot set TZ_OVERRIDE'
need   $S/HomeActivity.java 'private void tzChoice' 'no tzChoice row'
need   $S/HomeActivity.java '"TIME_12_24", "TZ_OVERRIDE"' 'TZ_OVERRIDE is not reset with the other host keys'
need   $S/BlocksSettings.java 'TZ_OVERRIDE=' 'blocks settings cannot set TZ_OVERRIDE'
forbid $S/BlocksSettings.java '要改请回到 Kindle 的“设置／设备选项／设备时间”' 'old text that sends the user away is back'
# (5) home cards: a visible ⋯ band above each card (both UI modes) opens the card menu; a row at the bottom brings removed cards back
need   $S/BlocksHome.java 'CARD_MORE_TAG' 'cards have no corner menu button'
need   $S/BlocksHome.java 'Icons\.Kind\.MORE, 18' '⋯ icon'
need   $S/BlocksHome.java '"添加 / 管理卡片"' 'no way back to the card list on the home page'
awk '/private View card\(final String id\)/{f=1} f&&/cardMenu\(id\)/{c++} f&&/^    }/{exit} END{exit !(c>=2)}' $S/BlocksHome.java || { echo "FAIL BlocksHome: card() needs the long press and the corner button"; fail=1; }

# (9)(10) backup: the toggle and the list are reachable from the blocks settings (small-white mode too); a broken VeraHome data dir says so
need   $S/BlocksSettings.java 'private void backupRows' 'no backupRows in the blocks settings'
[ "$(grep -c 'backupRows(' $S/BlocksSettings.java)" -ge 3 ] || { echo "FAIL BlocksSettings: backupRows must be on the simple system page and on the expert maintenance page"; fail=1; }
need   $S/BlocksSettings.java 'BackupActivity\.choose' 'blocks row does not open the backup mode chooser'
need   $S/BlocksSettings.java 'new Intent\(a, BackupActivity\.class\)' 'blocks row does not open the backup list'
need   $S/HostReq.java 'static volatile boolean dirBroken' 'dirBroken flag'
need   $S/HostLink.java 'HostReq\.dirBroken' 'HostLink must not blame the system service when the app data dir is broken'
sh tests/appdata-owner-test.sh || fail=1

# (1) a settings row cut by the page bottom is not drawn (it is the first row of the next page) in every style, not only the blocks style
awk '/protected void dispatchDraw/{f=1} f&&/Blocks\.on\(getContext\(\)\)/{bad=1} f&&/^    }/{exit} END{exit bad}' $S/PageScrollView.java || { echo "FAIL PageScrollView: the cut-row clip is blocks-only again"; fail=1; }

# (6) feedback history on the website shows the visitor's local time, not the raw UTC string
need   cloud/templates/feedback.html 'created_at|localtime' 'feedback history time is not converted to local time'
forbid cloud/templates/feedback.html "style=\"margin-left:auto\">\{\{ r\.created_at\[:16\]" 'raw UTC time is back'
sh tests/tz-override-test.sh || fail=1

[ $fail = 0 ] && echo "fb-ux-1129: ok"
exit $fail
