#!/bin/sh
# 屏保页删图（feat/saver-delete-1130）：用户问“不要的屏保壁纸能删吗”。
#  1. 宿主 saver.sh 的 saver_delete（pw6 / k49 / legacy 三份一样）：删 veradroid/screensaver 里的一张图 + 转换缓存 + 给桌面看的临时副本 +
#     .cached / .skipped 里的那一行；只认普通屏保图片名；软链、路径、default.png、说明文件不删；同名的 Android 那份（sd-）不碰；没有这个文件算已删。
#  2. webadmin.sh 的 wa 动词 saverdel（只有 VeraHome 私有目录里的请求才到这里，FIFO 是所有应用都能写的）。
#  3. VeraHome：SaverDelete（纯 Java）的 JVM 测试；有 API 25 的 android.jar 时（环境变量 VD_ANDROID_JAR）再把屏保页相关的类对 API 25 编译一遍。
#  4. 静态检查：Kindle 自带不能删、确认框、长按、批量、缩略图不再按 RGB_565 解码带透明的图。
# 宿主部分用的 stat -c 之类 Mac 上没有时自动跳过（只用了 rm / awk / tr / printf，Mac 上也能跑）。
cd "$(dirname "$0")/.." || exit 2
fail=0
F() { echo "FAIL $*"; fail=1; }
H=android/packages/VeraHome
J=$H/src/com/veradroid/home
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
for v in pw6 k49 legacy; do
    s=host/$v/boot/lib/saver.sh; w=host/$v/boot/lib/webadmin.sh
    sh -n $s || F "$s: syntax"
    grep -q '^saver_delete() {' $s || F "$s: no saver_delete"
    grep -q '^    saverdel) ' $w && grep -q 'saver_delete' $w || F "$w: no saverdel verb"
    sed -n '/^saver_delete() {/,/^}/p' $s | cmp -s - "$T/ref.fn" 2>/dev/null || { [ -f "$T/ref.fn" ] || sed -n '/^saver_delete() {/,/^}/p' $s > "$T/ref.fn"; sed -n '/^saver_delete() {/,/^}/p' $s | cmp -s - "$T/ref.fn" || F "$s: saver_delete differs from the other trees"; }
    # 宿主命令 FIFO 谁都能写：删图不能走 FIFO 的 saver 命令
    grep -q 'saver_delete\|saverdel' host/$v/boot/lib/cmd.sh && F "host/$v cmd.sh: deletion must not be reachable from the world-writable FIFO"
    # fake host tree
    D=$T/$v; VD=$D/vd; X=$D/x; SYS=$D/sys; SAVER_CACHE=$SYS/data/media/0/Screensaver/.vd-cache
    mkdir -p $VD/screensaver $X/saver $SAVER_CACHE $SYS/data/media/0/Screensaver
    for n in a.jpg "古风 1.PNG" keep.png default.png "两张.webp"; do printf 'fake' > "$VD/screensaver/$n"; printf 'fake' > "$X/saver/$n"; done
    printf 'note' > "$VD/screensaver/把屏保图片放这里.txt"; printf 'x' > "$VD/screensaver/.hidden.png"
    ln -s "$D/outside" "$VD/screensaver/link.png"; printf 'outside' > "$D/outside"
    printf 'c' > "$SAVER_CACHE/vd-a.jpg.png"; printf '1 2' > "$SAVER_CACHE/vd-a.jpg.png.src"
    printf 'c' > "$SAVER_CACHE/sd-a.jpg.png"; printf '1 2' > "$SAVER_CACHE/sd-a.jpg.png.src"      # Android 里同名的另一份
    printf 'c' > "$SAVER_CACHE/vd-古风 1.PNG.png"; printf 'c' > "$SAVER_CACHE/vd-keep.png.png"
    printf 'a.jpg\n古风 1.PNG\nkeep.png\n' > $X/saver/.cached; printf 'big.png\t99\tsize\na.jpg\t9\tcount\nkeep.png\t3\tcount\n' > $X/saver/.skipped
    printf 'x' > $SYS/data/media/0/Screensaver/a.jpg
    LOGF=$D/log; : > $LOGF
    { sed -n '/^SAVER_EXTS=/p;/^SAVER_CACHE=/d' $s; echo "SAVER_CACHE=$SAVER_CACHE"; sed -n '/^saver_is_img() {/,/^}/p;/^saver_delete() {/,/^}/p' $s; } > $T/fn.$v
    run() { ( t() { echo "$*" >> "$LOGF"; }; . "$T/fn.$v"; saver_delete "$1" ); }
    r=$(run a.jpg); [ "$r" = "ok=1" ] || F "$v: delete a.jpg -> $r"
    [ ! -e "$VD/screensaver/a.jpg" ] || F "$v: original not deleted"
    [ ! -e "$SAVER_CACHE/vd-a.jpg.png" ] && [ ! -e "$SAVER_CACHE/vd-a.jpg.png.src" ] || F "$v: usb cache not deleted"
    [ ! -e "$X/saver/a.jpg" ] || F "$v: preview copy not deleted"
    [ -f "$SAVER_CACHE/sd-a.jpg.png" ] && [ -f "$SAVER_CACHE/sd-a.jpg.png.src" ] && [ -f $SYS/data/media/0/Screensaver/a.jpg ] || F "$v: same-name Android picture / cache was touched"
    grep -q '^a.jpg' $X/saver/.cached $X/saver/.skipped && F "$v: a.jpg still in .cached / .skipped"
    grep -q '^keep.png' $X/saver/.cached && grep -q '^big.png' $X/saver/.skipped && grep -q '^keep.png' $X/saver/.skipped || F "$v: other lines lost in .cached / .skipped"
    [ -f "$VD/screensaver/keep.png" ] && [ -f "$SAVER_CACHE/vd-keep.png.png" ] || F "$v: other picture touched"
    grep -q 'deleted' $LOGF || F "$v: no log line"
    r=$(run a.jpg); [ "$r" = "ok=1" ] || F "$v: second delete should be ok: $r"
    r=$(run "古风 1.PNG"); [ "$r" = "ok=1" ] && [ ! -e "$VD/screensaver/古风 1.PNG" ] && [ ! -e "$SAVER_CACHE/vd-古风 1.PNG.png" ] || F "$v: name with space / Chinese: $r"
    for bad in "../x.png" "a/b.png" ".hidden.png" "default.png" "default.PNG" "把屏保图片放这里.txt" "x.sh" "" "link.png"; do
        r=$(run "$bad"); case "$r" in error=name*) ;; *) F "$v: '$bad' should be refused, got: $r" ;; esac
    done
    [ -f "$VD/screensaver/default.png" ] && [ -f "$VD/screensaver/把屏保图片放这里.txt" ] && [ -f "$VD/screensaver/.hidden.png" ] && [ -L "$VD/screensaver/link.png" ] && [ -f "$D/outside" ] || F "$v: a refused name was deleted anyway"
    printf 'x' > "$VD/screensaver/a b.JPG"; r=$(run "a b.JPG"); [ "$r" = "ok=1" ] && [ ! -e "$VD/screensaver/a b.JPG" ] || F "$v: upper-case extension: $r"
    mkdir "$VD/screensaver/dir.png"; r=$(run dir.png); case "$r" in error=name*) ;; *) F "$v: directory named dir.png: $r" ;; esac
    # 删不掉：把文件放进只读目录（root 跑时 rm 总能成功，跳过）
    if [ "$(id -u)" != 0 ]; then
        mkdir -p $VD/ro && printf 'x' > $VD/ro/z.png && chmod 555 $VD/ro
        rodel() { ( VD=$D/ro-parent; t() { :; }; . "$T/fn.$v"; mkdir -p $VD; rm -rf $VD/screensaver; ln -s $D/vd/ro $VD/screensaver; saver_delete z.png ); }
        r=$(rodel); [ "$r" = "error=rm" ] || F "$v: read-only folder should give error=rm, got $r"
        chmod 755 $VD/ro
    fi
done
# --- VeraHome：纯 Java 部分的 JVM 测试 ---
if command -v javac >/dev/null 2>&1 && javac -version >/dev/null 2>&1 && java -version >/dev/null 2>&1; then
    o=$T/jvm; mkdir -p $o/src/com/veradroid/home $o/out
    cp $J/SaverDelete.java $J/SaverFormat.java $H/tests-jvm/com/veradroid/home/SaverDeleteTest.java $o/src/com/veradroid/home/
    javac -encoding UTF-8 -nowarn -d $o/out $o/src/com/veradroid/home/*.java 2>&1 | grep -v '^Note'
    java -Dfile.encoding=UTF-8 -Djava.io.tmpdir=$T -cp $o/out com.veradroid.home.SaverDeleteTest || fail=1
    # 屏保页相关的类对 API 25 编译（屏保页引用的别的类里有隐藏 API，只看屏保自己的文件有没有错）
    AJ=${VD_ANDROID_JAR:-}
    if [ -z "$AJ" ]; then for c in $AOSP_WORK/src/prebuilts/sdk/25/android.jar; do [ -f "$c" ] && AJ=$c; done; fi
    if [ -n "$AJ" ]; then
        e=$(javac -encoding UTF-8 -nowarn -Xmaxerrs 1000 -source 8 -target 8 -proc:none -bootclasspath "$AJ" -sourcepath $H/src -d $T/api25 \
            $J/ScreensaverActivity.java $J/SaverImage.java $J/SaverDelete.java $J/SaverFormat.java 2>&1 | grep 'error:' | grep -E '/(ScreensaverActivity|SaverImage|SaverDelete|SaverFormat)\.java' )
        [ -z "$e" ] || { F "API 25 compile errors in the saver classes:"; echo "$e"; }
    else echo "saver-delete: no API 25 android.jar here (set VD_ANDROID_JAR), compile check skipped"; fi
else echo "saver-delete: no working JDK here, JVM part skipped"; fi
# --- 静态检查 ---
S=$J/ScreensaverActivity.java
need() { grep -qE "$2" "$1" || F "$(basename "$1"): $3"; }
forbid() { grep -qE "$2" "$1" && F "$(basename "$1"): $3"; }
need $S 'SaverDelete\.deletable' 'selection must go through SaverDelete.deletable (Kindle 自带 cannot be picked)'
need $S 'confirmDelete\(\)' 'no confirm dialog'
need $S '删了不能恢复|SaverDelete\.confirmMessage' 'confirm text missing'
need $S 'setOnLongClickListener' 'no long press'
need $S 'HostReq\.run\(.*"saverdel"' 'USB pictures must be deleted through the wa request'
need $S 'SaverDelete\.choiceAfter' 'selection must be repaired after deleting the one in use'
need $S 'SaverDelete\.deleteCache' 'cache not deleted with the picture'
need $S 'onBackPressed' 'back should leave delete mode first'
forbid $S 'RGB_565 : ' 'thumbnails must not be RGB_565 for non-PNG (transparent webp / gif turn black)'
forbid $S 'startAnimation|ObjectAnimator|ViewPropertyAnimator|animate\(\)' 'e-ink: no animations'
forbid $J/SaverDelete.java 'import android\.' 'SaverDelete must stay plain Java'
grep -rn 'saver_tree_fix' host/*/boot/lib/container.sh >/dev/null || F "saver_tree_fix call lost (saver-perm fix must stay)"
[ $fail = 0 ] && echo "saver-delete: ok"
exit $fail
