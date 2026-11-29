#!/bin/sh
# 屏保文件夹 / 转换缓存主人不对（用户反馈 2026-11-29：导入图片报 “转换失败：…/Screensaver/.vd-cache/sd-xxx.png.png.tmp (Permission denied)”，
# 以前导入的图也用不了）：开机前 container_start 调 saver_tree_fix，把 Screensaver、里面的文件、.vd-cache* 和里面的文件交给 media_rw（1023）。
# 用假的 stat / chown / chmod（记在文件里）在 macOS 上也能跑；检查：修了该修的、没动对的、不跟软链、不碰用户的子文件夹、什么都不删。
cd "$(dirname "$0")/.." || exit 2
fail=0
bad() { echo "FAIL $*"; fail=1; }
for h in pw6 k49 legacy; do
    s=host/$h/boot/lib/saver.sh; c=host/$h/boot/lib/container.sh
    grep -q '^saver_tree_fix() {' $s || bad "$s: no saver_tree_fix"
    sed -n '/^saver_dir_fix() {/,/^}/p' $s | grep -q '^    saver_tree_fix' || bad "$s: saver_dir_fix does not call saver_tree_fix"
    awk '/^container_start\(\)/{c=1} c && /saver_tree_fix/{ok=1} END{exit !ok}' $c || bad "$c: container_start does not call saver_tree_fix"
    sh -n $s || bad "$s: syntax"
done
V=android/packages/VeraHome/src/com/veradroid/home
grep -q 'ensureCache' $V/SaverImage.java && grep -q 'isIo' $V/ScreensaverActivity.java || bad "VeraHome: cache self-repair missing"
grep -q 'explain(' $V/ScreensaverActivity.java || bad "VeraHome: actionable error text missing"
T=${TMPDIR:-/tmp}/vd-saverperm.$$; rm -rf $T; mkdir -p $T/bin $T/db
S=$T/sys/data/media/0/Screensaver
mkdir -p $S/.vd-cache $S/.vd-cache.bad-1 $S/mine
: > $S/古风.png; : > $S/.vd-saver; : > $S/ok.png; : > $S/.vd-cache/sd-古风.png.png; : > $S/.vd-cache/sd-古风.png.png.src; : > $S/mine/user.png
: > $S/.vd-cache.bad-1/old.png; ln -s /etc/passwd $S/evil.png; ln -s $T/sys $S/.vd-cache.link
cat > $T/bin/stat <<'EOS'
#!/bin/sh
# stat -c '%u %a' PATH
k=$(printf '%s' "$3" | tr '/ ' '__'); [ -f "$DB/$k" ] && cat "$DB/$k" || echo "0 700"
EOS
cat > $T/bin/chown <<'EOS'
#!/bin/sh
k=$(printf '%s' "$2" | tr '/ ' '__'); m=$( [ -f "$DB/$k" ] && cut -d' ' -f2 "$DB/$k" || echo 700 ); echo "${1%%:*} $m" > "$DB/$k"; echo "chown $*" >> "$LOG"
EOS
cat > $T/bin/chmod <<'EOS'
#!/bin/sh
k=$(printf '%s' "$2" | tr '/ ' '__'); u=$( [ -f "$DB/$k" ] && cut -d' ' -f1 "$DB/$k" || echo 0 ); echo "$u $1" > "$DB/$k"; echo "chmod $*" >> "$LOG"
EOS
chmod +x $T/bin/*
setown() { k=$(printf '%s' "$1" | tr '/ ' '__'); echo "$2" > $T/db/$k; }
getown() { k=$(printf '%s' "$1" | tr '/ ' '__'); cat $T/db/$k 2>/dev/null || echo "0 700"; }
for p in $S $S/.vd-cache $S/.vd-cache.bad-1; do setown $p "0 755"; done
setown $S/.vd-cache/sd-古风.png.png "10012 600"; setown $S/古风.png "10012 600"; setown $S/.vd-saver "10012 600"
setown $S/ok.png "1023 664"; setown $S/mine "10012 700"; setown $S/mine/user.png "10012 600"; setown $S/.vd-cache.bad-1/old.png "0 600"
run() { ( PATH=$T/bin:$PATH; SYS=$T/sys; DB=$T/db; LOG=$T/log; export SYS DB LOG PATH
          t() { echo "$*" >> $T/t.log; }
          sed -n '/^saver_tree_fix() {/,/^}/p' host/$1/boot/lib/saver.sh > $T/fn.sh
          . $T/fn.sh; saver_tree_fix ) 2>/dev/null; }
: > $T/log; : > $T/t.log
run pw6
[ "$(getown $S)" = "1023 777" ] || bad "Screensaver dir not handed back: $(getown $S)"
[ "$(getown $S/.vd-cache)" = "1023 777" ] || bad ".vd-cache dir not fixed: $(getown $S/.vd-cache)"
[ "$(getown $S/.vd-cache.bad-1)" = "1023 777" ] || bad ".vd-cache.bad-1 dir not fixed"
[ "$(getown $S/.vd-cache/sd-古风.png.png)" = "1023 666" ] || bad "cache png not fixed: $(getown $S/.vd-cache/sd-古风.png.png)"
[ "$(getown $S/古风.png)" = "1023 666" ] || bad "previously imported picture not fixed: $(getown $S/古风.png)"
[ "$(getown $S/.vd-saver)" = "1023 666" ] || bad ".vd-saver not fixed"
[ "$(getown $S/.vd-cache.bad-1/old.png)" = "1023 666" ] || bad "file inside .vd-cache.bad-1 not fixed"
[ "$(getown $S/ok.png)" = "1023 664" ] || bad "correct file was touched: $(getown $S/ok.png)"
[ "$(getown $S/mine)" = "10012 700" ] && [ "$(getown $S/mine/user.png)" = "10012 600" ] || bad "user subfolder was touched"
grep -q "evil.png\|\.vd-cache.link" $T/log && bad "symlink followed: $(cat $T/log | tr '\n' ';')"
grep -q "gave" $T/t.log || bad "no log line"
# 第二遍：什么都不用改，不再 chown / chmod，不写日志
: > $T/log; : > $T/t.log; run k49
[ -s $T/log ] && bad "second run changed things again: $(cat $T/log | tr '\n' ';')"
[ -s $T/t.log ] && bad "second run logged: $(cat $T/t.log)"
for f in $S/古风.png $S/.vd-saver $S/.vd-cache/sd-古风.png.png $S/mine/user.png $S/.vd-cache.bad-1/old.png; do [ -e "$f" ] || bad "file vanished: $f"; done
rm -rf $T
[ $fail = 0 ] && echo "saver-perm: ok"
exit $fail
