#!/bin/sh
# VeraHome 的数据目录主人和 packages.list 不一致时（installd 严格校验失败 → VeraHome 没有数据目录：备份关不掉、
# 上传日志“系统服务未响应”），开机前 appdata_owner_fix 把目录交还给正确的 uid。用假的 stat / chown 在 macOS 上也能跑。
cd "$(dirname "$0")/.." || exit 2
fail=0
bad() { echo "FAIL $*"; fail=1; }
for h in pw6 k49 legacy; do
    f=host/$h/boot/lib/container.sh
    grep -q '^appdata_owner_fix() {' $f || bad "$f: no appdata_owner_fix"
    awk '/^container_start\(\)/{c=1} c && /^    appdata_owner_fix/{ok=1} END{exit !ok}' $f || bad "$f: container_start does not call appdata_owner_fix"
    sh -n $f || bad "$f: syntax"
done
T=${TMPDIR:-/tmp}/vd-appdata.$$; rm -rf $T; mkdir -p $T/bin $T/sys/data/system $T/sys/data/data/com.veradroid.home/cache $T/sys/data/data/com.veradroid.home/files $T/sys/data/data/com.veradroid.ime
printf 'com.veradroid.home 10012 0 /data/data/com.veradroid.home default:privapp:targetSdkVersion=25 3003\ncom.veradroid.ime 10013 0 /data/data/com.veradroid.ime default 3003\n' > $T/sys/data/system/packages.list
cat > $T/bin/stat <<'EOS'
#!/bin/sh
# stat -c '%u:%g' DIR -> owner recorded in $FAKE_OWNERS (dir uid:gid), default 0:0 for the home dir, 10013:10013 for ime
d=$3
# cache dirs of the home app carry the same owner as the top dir here
case "$d" in *com.veradroid.home|*com.veradroid.home/*) echo "${HOME_OWNER:-0:0}" ;; *com.veradroid.ime) echo 10013:10013 ;; *) echo 0:0 ;; esac
EOS
cat > $T/bin/chown <<'EOS'
#!/bin/sh
echo "chown $*" >> "$CHOWN_LOG"
EOS
cat > $T/bin/chmod <<'EOS'
#!/bin/sh
echo "chmod $*" >> "$T_CHMOD_LOG"
EOS
cat > $T/bin/find <<'EOS'
#!/bin/sh
# find DIR -exec chown -h u:g {} +  -> chown on the dir itself (enough for the test)
d=$1; shift; [ "$1" = -exec ] || exit 0; shift; "$@" "$d" 2>/dev/null; :
EOS
chmod +x $T/bin/*
run() { ( PATH=$T/bin:$PATH; SYS=$T/sys; CHOWN_LOG=$T/chown.log; T_CHMOD_LOG=$T/chmod.log; HOME_OWNER=$1; export SYS CHOWN_LOG HOME_OWNER PATH T_CHMOD_LOG
          t() { echo "$*" >> $T/t.log; }
          sed -n '/^appdata_owner_fix() {/,/^}/p' host/pw6/boot/lib/container.sh > $T/fn.sh
          . $T/fn.sh; appdata_owner_fix ) 2>/dev/null; }
: > $T/chown.log; : > $T/t.log; : > $T/chmod.log
run 0:0
grep -q "chown -h 10012:10012 .*com.veradroid.home" $T/chown.log || bad "root-owned VeraHome data dir was not handed back to 10012 ($(cat $T/chown.log | tr '\n' ';'))"
grep -q "com.veradroid.ime" $T/chown.log && bad "VeraIME dir with the right owner must be left alone"
grep -q "0700 .*com.veradroid.home" $T/chmod.log || bad "chmod 0700 missing: $(cat $T/chmod.log | tr '\n' ';')"
grep -q "10012:20012" $T/chown.log && bad "cache dirs must be uid:uid for this installd (not the cache gid)"
: > $T/chown.log
run 10012:10012
grep -q "chown -h 10012:10012 .*com.veradroid.home$" $T/chown.log && bad "correctly owned VeraHome dir must not be chowned again"
rm -rf $T
[ $fail = 0 ] && echo "appdata-owner: ok"
exit $fail
