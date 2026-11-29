#!/bin/sh
# 时区手动选择（TZ_OVERRIDE，VeraHome 设置 → 应用与桌面 → 时区）：Kindle 没登录 / 没有时区信息时 Android 显示 UTC 的补救。
# 三个宿主里 settings.sh 都要有这个键（默认、发布、保存三处），tz.sh 里手动值优先于 Kindle 的时区；auto 时照旧跟 Kindle。
cd "$(dirname "$0")/.." || exit 2
fail=0
bad() { echo "FAIL $*"; fail=1; }
for h in pw6 k49 legacy; do
    f=host/$h/boot/lib/settings.sh
    [ "$(grep -c 'TZ_OVERRIDE' $f)" -ge 3 ] || bad "$f: TZ_OVERRIDE missing in default / publish / apply lists"
    grep -q '^    TZ_OVERRIDE=auto ' $f || bad "$f: default TZ_OVERRIDE=auto"
    grep -q 'tz_sync_live.*手动改了时区' $f || bad "$f: manual change is not pushed to Android"
    cmp -s host/$h/boot/lib/tz.sh host/pw6/boot/lib/tz.sh || bad "host/$h tz.sh differs from pw6"
done
T=${TMPDIR:-/tmp}/vd-tz.$$; rm -rf $T; mkdir -p $T/sys $T/w
run() { # TZ_OVERRIDE -> name
    ( R=$T SYS=$T/sys W=$T/w; TZ_OVERRIDE=$1; export R SYS W TZ_OVERRIDE
      t() { :; }
      . host/pw6/boot/lib/tz.sh
      tz_android_name ) 2>/dev/null
}
[ "$(run Asia,Shanghai)" = Asia/Shanghai ] || bad "Asia,Shanghai -> $(run Asia,Shanghai)"
[ "$(run America,Los_Angeles)" = America/Los_Angeles ] || bad "America,Los_Angeles -> $(run America,Los_Angeles)"
# 垃圾值不能当时区名用：回到 Kindle / 偏移那条路（偏移名里没有 Bad）
case "$(run 'Bad;rm')" in *Bad*|*rm*) bad "garbage override leaked: $(run 'Bad;rm')" ;; esac
case "$(run auto)" in ''|*[!A-Za-z0-9_/+-]*) bad "auto gives '$(run auto)'" ;; esac
rm -rf $T
[ $fail = 0 ] && echo "tz-override: ok"
exit $fail
