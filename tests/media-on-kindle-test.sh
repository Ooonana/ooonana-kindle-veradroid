#!/bin/sh
# 书和媒体放在 Kindle 空间（host/*/boot/lib/media.sh，docs/media-on-kindle.md）的测试。不碰真机、不起模拟器。
#   1. 静态：三条线同一份 media.sh（只有 legacy 的 VM_STYLE=link 不同）、都 source 了它、各个挂钩都在、卸载 / 回收 / 备份不碰 VeraDroid-Media；
#   2. 功能（任何有 GNU stat / find 的 Linux，Mac 上跳过）：假目录树里跑迁移 —— 非法 / 重名 / 大文件 / 链接、打断后接着做、空间不够、核对不过、
#      迁回、开关校验、老用户默认不动、建议开启、哨兵检查；
#   3. 真挂载（root + unshare + mkfs.vfat + loop，Linux 构建机上）：真的 vfat 镜像上迁移（vfat 自己拒绝非法名 / 不分大小写），私有挂载命名空间里真 bind：
#      只读绑、可写层、掉盘盖只读 tmpfs（镜像里的目录一个字节不变）、残留目录挪开、legacy 符号链接风格。
# 用法：sh tests/media-on-kindle-test.sh        BBPATH=<放着 busybox 小程序链接的目录> 时用它们代替系统工具（模拟 Kindle 的 busybox）
cd "$(dirname "$0")/.." || exit 2
REPO=$(pwd)
T=$(mktemp -d /tmp/media-test.XXXXXX 2>/dev/null || mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0; n=0
bad() { echo "FAIL $*"; fail=1; }
ck() { n=$((n + 1)); if [ "$2" != "$3" ]; then bad "$1: want [$2] got [$3]"; fi; }
MEDIA=$REPO/host/pw6/boot/lib/media.sh

# ---------- 1. 静态 ----------
for l in k49 legacy; do cmp -s $MEDIA host/$l/boot/lib/media.sh || bad "host/$l/boot/lib/media.sh differs from host/pw6"; done
for l in pw6 k49 legacy; do
    sh -n host/$l/boot/lib/media.sh || bad "$l media.sh syntax"
    grep -q 'boot/lib/media.sh' host/$l/boot/lib/common.sh || bad "$l common.sh does not source media.sh"
    grep -q 'type media_mkmp' host/$l/boot/lib/container.sh && grep -q 'type media_mount' host/$l/boot/lib/container.sh || bad "$l container.sh: media_mkmp / media_mount hooks missing"
    grep -q 'type media_snapshot' host/$l/boot/lib/container.sh || bad "$l container.sh: media_snapshot missing"
    grep -q 'media_verify' host/$l/boot/lib/afterboot.sh || bad "$l afterboot.sh: media_verify missing"
    grep -q 'type media_prepare' host/$l/boot/veradroid.sh || bad "$l veradroid.sh: media_prepare missing"
    p=$(grep -n 'type media_prepare' host/$l/boot/veradroid.sh | head -1 | cut -d: -f1); c=$(grep -n '^container_start ||' host/$l/boot/veradroid.sh | head -1 | cut -d: -f1)
    [ -n "$p" ] && [ -n "$c" ] && [ "$p" -lt "$c" ] || bad "$l veradroid.sh: media_prepare must run before container_start"
    grep -q 'type media_guard' host/$l/boot/lib/watchdog.sh || bad "$l watchdog.sh: media_guard missing"
    grep -q '^        media) ' host/$l/boot/lib/cmd.sh || bad "$l cmd.sh has no media command"
    grep -q 'VeraDroid-Media' host/$l/boot/uninstall.sh || bad "$l uninstall.sh does not mention VeraDroid-Media"
done
# 开关只认 VeraHome 经 wa 发来的请求（命令 FIFO 谁都能写）；info（只读）除外
for l in pw6 k49 legacy; do
    grep -q '^    media)    wa_trusted media "\$arg"' host/$l/boot/lib/webadmin.sh || bad "$l webadmin.sh: media must be a wa-only verb"
    grep -q "case \"\$c\" in media) case \"\$a\" in info) ;; \*) \[ \$trusted = 1 \]" host/$l/boot/lib/cmd.sh || bad "$l cmd.sh: media set/cancel/dismiss must be refused from the FIFO"
done
grep -q 'w.equals("media")' android/packages/VeraHome/src/com/veradroid/home/HostLink.java || bad "HostLink: media must be a sensitive (wa) verb"
for l in pw6 k49 legacy; do grep -q 'type media_rw' host/$l/boot/lib/afterboot.sh || bad "$l afterboot.sh: media_rw missing"; done
for l in pw6 k49; do grep -q '^VM_STYLE=' host/$l/boot/lib/common.sh && bad "$l must use the bind style"; done
# legacy: the symlink style cannot be used on the old models (Android's /sdcard is the sdcard FUSE daemon, which answers ENOSYS for symlinks: apps see nothing in /sdcard/Books; r110 emulator gate)
grep -q '^VM_STYLE=bind' host/legacy/boot/lib/common.sh || bad "legacy common.sh must set VM_STYLE=bind"
grep -q '^VM_STYLE=link' host/legacy/boot/lib/common.sh && bad "legacy must not use the link style (sdcard FUSE does not follow symlinks)"
# 数据放在程序目录之外，卸载 / 回收 / 备份 / 安装器不删它
case $(sed -n 's/^VM_ROOT=//p' $MEDIA | head -1) in *'$VM_TOP/VeraDroid-Media'*) ;; *) bad "VM_ROOT must be /mnt/base-us/VeraDroid-Media (outside veradroid/)" ;; esac
for f in host/*/boot/uninstall.sh host/*/boot/lib/reclaim.sh host/*/boot/lib/tidy.sh host/*/boot/lib/backup.sh cloud/static/bootstrap.sh cloud/static/bootstrap-legacy.sh; do
    grep -n 'rm -rf[^#]*VeraDroid-Media\|rm -rf[^#]*VM_ROOT' "$f" | grep -v '^[0-9]*:[[:space:]]*#' | grep -q . && bad "$f deletes VeraDroid-Media"
done
# 白名单不含系统自己用的目录
for d in Fonts KindleFonts KindleLibrary .upload Android Screensaver; do case " $(sed -n 's/^VM_DIRS="\(.*\)"/\1/p' $MEDIA) " in *" $d "*) bad "VM_DIRS contains $d" ;; esac; done
# VeraHome 存储页有开关、会发 media 命令
grep -q 'media set' android/packages/VeraHome/src/com/veradroid/home/StorageActivity.java && grep -q '书和媒体放在 Kindle 空间' android/packages/VeraHome/src/com/veradroid/home/StorageActivity.java || bad "StorageActivity has no media switch"
grep -q 'media dismiss' android/packages/VeraHome/src/com/veradroid/home/StorageActivity.java || bad "StorageActivity has no dismiss"
[ -f docs/media-on-kindle.md ] || bad "docs/media-on-kindle.md missing"
# 已有的存储相关块不能被碰：reclaim 块仍然一字不差
blk() { sed -n '/^# BEGIN vd_reclaim$/,/^# END vd_reclaim$/p' "$1"; }
for f in host/k49/boot/lib/reclaim.sh host/legacy/boot/lib/reclaim.sh cloud/static/bootstrap.sh; do [ "$(blk $f)" = "$(blk host/pw6/boot/lib/reclaim.sh)" ] || bad "$f: vd_reclaim block changed"; done

# ---------- 2. 功能 ----------
if [ "$(uname -s)" != Linux ]; then echo "media-on-kindle: static checks only (not Linux)"; [ $fail = 0 ] && echo "media-on-kindle: ok ($n checks, static only)"; exit $fail; fi
[ -z "${BBPATH:-}" ] || PATH=$BBPATH:$PATH
newenv() {
    E=$T/$1; rm -rf "$E"; mkdir -p $E/top/veradroid/state $E/top/veradroid/logs $E/top/system/veradroid/data/media/0 $E/w $E/x/ctl $E/R
    : > $E/top/veradroid-sys.img
    cat > $E/env.sh <<EOF
VM_TOP=$E/top; SYS=$E/top/system/veradroid; SYSTEM_IMG=$E/top/veradroid-sys.img; W=$E/w; X=$E/x; R=$E/R
: \${VM_TEST_FS:=vfat}; : \${VM_TEST_FREE_KB:=50000000}; : \${VM_TEST_IMGFREE_KB:=900000}; : \${VM_KEEP:=0}; : \${VM_IMGKEEP:=0}
export VM_TEST_FS VM_TEST_FREE_KB VM_TEST_IMGFREE_KB VM_KEEP VM_IMGKEEP VM_TOP SYS SYSTEM_IMG W X R
EOF
    MD=$E/top/system/veradroid/data/media/0; ROOT=$E/top/VeraDroid-Media; ST=$E/top/veradroid/state
}
vm() { ( while :; do case "$1" in [A-Z_]*=*) export "$1"; shift ;; *) break ;; esac; done; . $E/env.sh; . $MEDIA; "$@" ) </dev/null; }
lastv() { sed -n "s/^$1=//p" $ST/media.last 2>/dev/null; }
sums() { ( cd "$1" 2>/dev/null && find . -type f ! -name '.vd-*' ! -name README.txt ! -name '*.vdpart' -exec md5sum {} \; | cut -d' ' -f1 | sort ); }
mkbooks() { # 目录 -> 造一堆各种名字的书
    d=$1; mkdir -p "$d/dir/sub"
    echo "plain" > "$d/plain.epub"; echo "cjk" > "$d/中文 书名.epub"; echo "colon" > "$d/a:b.epub"; echo "star" > "$d/x?y*.pdf"
    echo "dot" > "$d/end."; echo "sp" > "$d/trail "; echo "Foo" > "$d/dir/Foo.epub"; echo "foo" > "$d/dir/foo.epub"; echo "deep" > "$d/dir/sub/deep.txt"
    : > "$d/empty.bin"; echo "pipe" > "$d/q|r<s>t\"u.txt"
    printf 'tab' > "$d/tab	name.txt"
}

# 2.1 迁移：非法名 / 重名 / 大文件 / 链接
newenv s1; mkbooks $MD/Books; ln -s plain.epub $MD/Books/link.epub; truncate -s 5G $MD/Books/big.iso 2>/dev/null
precount=$(find $MD/Books -type f ! -name big.iso ! -name 'tab*' | wc -l | tr -d ' ')
echo "x" > $MD/KindleLibrary.keep 2>/dev/null
vm vm_move on Books; ck "move rc" 0 $?
ck "s1 result" partial "$(lastv result)"
ck "s1 left (big.iso + link + tab name)" 3 "$(lastv left)"
ck "s1 moved" $((precount)) "$(lastv moved)"
ck "s1 conf on" Books "$(sed -n 's/^on=//p' $ST/media.conf)"
[ -f $ROOT/.vd-media-id ] && [ "$(head -1 $ROOT/.vd-media-id)" = "$(sed -n 's/^id=//p' $ST/media.conf)" ] || bad "s1 sentinel / id"
for f in plain.epub "中文 书名.epub" a_b.epub x_y_.pdf end_ trail_ dir/sub/deep.txt empty.bin q_r_s_t_u.txt; do [ -f "$ROOT/Books/$f" ] || bad "s1: $f missing on vfat side"; done
[ "$(ls $ROOT/Books/dir | grep -c '~1')" = 1 ] && [ "$(ls $ROOT/Books/dir | grep -ic '^foo')" = 2 ] || bad "s1: Foo/foo collision must keep both files, one renamed with ~1: $(ls $ROOT/Books/dir | tr '\n' ' ')"
ck "s1 md5 of every moved file" "$(sums $ROOT/Books | wc -l | tr -d ' ')" "$precount"
[ -d $MD/Books ] && [ -z "$(ls -A $MD/Books)" ] || bad "s1: image Books must be an empty mount point"
[ -f $MD/Books_in_image/big.iso ] && [ -L $MD/Books_in_image/link.epub ] && [ -f "$MD/Books_in_image/tab	name.txt" ] || bad "s1: unmovable files must stay in Books_in_image"
[ ! -e $MD/Books_in_image/plain.epub ] || bad "s1: moved file still in the image"
grep -q 'a:b.epub' $ROOT/.vd-renames.txt && grep -q 'big.iso' $ROOT/.vd-renames.txt || bad "s1: renames / skipped list missing"
[ ! -f $ST/media.plan.Books ] && [ ! -f $ST/media.created ] || bad "s1: plan / created files left behind"
find $ROOT -name '*.vdpart' | grep -q . && bad "s1: .vdpart left"
ck "s1 KindleLibrary untouched" x "$(cat $MD/KindleLibrary.keep)"

# 2.2 打断后接着做：拷贝中途、核对中途各死一次，最后什么都不丢
for phase in COPY VERIFY; do
    newenv s2$phase; mkbooks $MD/Books; rm -f "$MD/Books/tab	name.txt"; for i in 1 2 3 4 5 6; do echo "book $i" > $MD/Books/b$i.epub; done
    before=$(sums $MD/Books); vm media_cmd "set Books on"; [ -f $ST/media.want ] || bad "s2$phase: want not recorded"
    ( . $E/env.sh; eval "VM_TEST_DIE_$phase=3"; export VM_TEST_DIE_$phase; . $MEDIA; media_prepare ) </dev/null
    [ -f $ST/media.want ] || bad "s2$phase: want must stay after an interrupted run"
    [ -z "$(sed -n 's/^on=//p' $ST/media.conf 2>/dev/null)" ] || bad "s2$phase: must not be enabled after an interrupted run"
    union=$( { sums $MD/Books; sums $ROOT/Books; } | sort -u ); [ "$union" = "$(echo "$before" | sort -u)" ] || bad "s2$phase: a file is missing after the interruption"
    vm media_prepare; [ ! -f $ST/media.want ] || bad "s2$phase: want not cleared after the second run"
    ck "s2$phase on" Books "$(sed -n 's/^on=//p' $ST/media.conf)"
    ck "s2$phase every file arrived exactly once" "$(echo "$before" | sort)" "$(sums $ROOT/Books)"
    [ "$(sums $MD/Books | wc -l | tr -d ' ')" = 0 ] || bad "s2$phase: originals not deleted after the second run"
done

# 2.3 空间不够：什么都不动
newenv s3; mkbooks $MD/Books; rm -f "$MD/Books/tab	name.txt"; before=$(sums $MD/Books); vm media_cmd "set Books on"
vm VM_TEST_FREE_KB=1 media_prepare
ck "s3 result" refused "$(lastv result)"; ck "s3 reason" nospace "$(lastv reason)"
ck "s3 nothing moved" "$before" "$(sums $MD/Books)"; [ ! -f $ST/media.want ] || bad "s3: refused request must be cleared"
[ -z "$(sed -n 's/^on=//p' $ST/media.conf 2>/dev/null)" ] || bad "s3: not enabled"; [ ! -f $ST/media.plan.Books ] || bad "s3: plan left"

# 2.4 核对不过：原件留着，只删我们自己建的坏拷贝
newenv s4; mkdir -p $MD/Books; echo "good1" > $MD/Books/good1.epub; echo "will be corrupted" > $MD/Books/bad.epub
vm VM_TEST_CORRUPT=bad.epub vm_move on Books
ck "s4 result" partial "$(lastv result)"; [ -f $MD/Books_in_image/bad.epub ] || bad "s4: original bad.epub must stay"
[ ! -e $ROOT/Books/bad.epub ] || bad "s4: corrupted copy must be removed"; [ -f $ROOT/Books/good1.epub ] || bad "s4: good file must move"
ck "s4 original intact" "will be corrupted" "$(cat $MD/Books_in_image/bad.epub)"

# 2.5 迁回：空间不够拒绝、够了搬回来
newenv s5b; mkbooks $E/src; rm -f "$E/src/tab	name.txt"; mkdir -p $MD/Books; cp -R $E/src/. $MD/Books/; before=$(sums $MD/Books); vm vm_move on Books
ck "s5b on" ok "$(lastv result)"; ck "s5b on list" Books "$(sed -n 's/^on=//p' $ST/media.conf)"
vm VM_TEST_IMGFREE_KB=1 vm_move off Books; ck "s5b off refused" refused "$(lastv result)"; ck "s5b off reason" noroom "$(lastv reason)"
ck "s5b data still on vfat" "$before" "$(sums $ROOT/Books)"; ck "s5b still on" Books "$(sed -n 's/^on=//p' $ST/media.conf)"
vm vm_move off Books; ck "s5b off result" ok "$(lastv result)"; ck "s5b off list" "" "$(sed -n 's/^on=//p' $ST/media.conf)"
ck "s5b files back in the image (names are vfat-safe now)" "$(echo "$before" | sort)" "$(sums $MD/Books)"
[ ! -d $ROOT/Books ] || bad "s5b: vfat Books dir must be gone after moving back"
ck "s5b rolled-back dir mode" "777" "$(stat -c %a "$MD/Books")"
ck "s5b rolled-back file mode" "666" "$(stat -c %a "$MD/Books/plain.epub")"
if [ "$(id -u)" = 0 ]; then
    ck "s5b rolled-back dir owner" "1023:1023" "$(stat -c %u:%g "$MD/Books")"
    ck "s5b rolled-back file owner" "1023:1023" "$(stat -c %u:%g "$MD/Books/plain.epub")"
fi

# 2.6 开关校验
newenv s6
vm media_cmd "set ../x on"; vm media_cmd "set Fonts on"; vm media_cmd "set KindleLibrary on"; vm media_cmd "set Books Download on"; vm media_cmd 'set Books on;rm'; vm media_cmd "set Books maybe"; vm media_cmd "set .upload on"
[ ! -f $ST/media.want ] || bad "s6: invalid requests must not leave a pending change: $(cat $ST/media.want)"
vm media_cmd "set Books on"; vm media_cmd "set Movies on"; ck "s6 want" "Books=on
Movies=on" "$(sort $ST/media.want)"
vm media_cmd "cancel Movies"; ck "s6 cancel one" "Books=on" "$(cat $ST/media.want)"
vm media_cmd "cancel all"; [ ! -f $ST/media.want ] || bad "s6: cancel all"
vm media_cmd "set Books off"; [ ! -f $ST/media.want ] || bad "s6: turning off a dir that is not on is a no-op"
# 不适用的机型（ext4 用户盘 / 没有镜像）：什么都不做
vm VM_TEST_FS=ext4 media_cmd "set Books on"; [ ! -f $ST/media.want ] || bad "s6: ext4 user store must not accept a request"
ck "s6 info ext4" "m.applicable=0" "$(vm VM_TEST_FS=ext4 vm_info | head -1)"
rm -f $E/top/veradroid-sys.img; ck "s6 info shared" "m.applicable=0
m.reason=shared" "$(vm vm_info | head -2)"; : > $E/top/veradroid-sys.img
# 3.0 内核机型（hostns：Android 在宿主进不去的私有挂载命名空间里，开机后叠不了可写层）：不提供；有命名空间的机型和 pw6 / k49 照旧
printf 'hostns() { return ${VM_TEST_HOSTNS:-1}; }\n' >> $E/env.sh
vm VM_NEEDS_NS=1 VM_TEST_HOSTNS=0 vm_applicable && bad "s6: a hostns (3.0) model must not offer the feature"
ck "s6 info nons" "m.applicable=0
m.reason=nons" "$(vm VM_NEEDS_NS=1 VM_TEST_HOSTNS=0 vm_info | head -2)"
vm VM_NEEDS_NS=1 VM_TEST_HOSTNS=0 media_cmd "set Books on"; [ ! -f $ST/media.want ] || bad "s6: a hostns model must not accept a request"
vm VM_NEEDS_NS=1 VM_TEST_HOSTNS=1 vm_applicable || bad "s6: a model with namespaces stays applicable"
vm vm_applicable || bad "s6: pw6 / k49 (VM_NEEDS_NS unset) stay applicable"
grep -q '^VM_NEEDS_NS=1' host/legacy/boot/lib/common.sh || bad "legacy common.sh must set VM_NEEDS_NS=1"
mkdir -p $MD/Books; echo keep > $MD/Books/k.epub; echo "Books=on" > $ST/media.want; vm VM_TEST_FS=ext4 media_prepare
[ -f $MD/Books/k.epub ] && [ ! -f $ST/media.want ] || bad "s6: stale want on an ext4 machine must be dropped without touching files"

# 2.7 老用户默认不动 / 建议开启
newenv s7; mkdir -p $MD/Books; echo old > $MD/Books/old.epub; dd if=/dev/zero of=$MD/Books/old.bin bs=1M count=70 2>/dev/null
vm media_prepare; ck "s7 no want, no change" old "$(cat $MD/Books/old.epub)"; [ ! -d $ROOT ] || bad "s7: nothing may be created without the user's request"
[ ! -f $ST/media.conf ] || bad "s7: no conf without the user's decision"
ck "s7 existing user (70 MB of books) not suggested" "m.suggest=0" "$(vm vm_info | grep '^m.suggest')"
newenv s7b; ck "s7b fresh install with plenty of space: suggest" "m.suggest=1" "$(vm vm_info | grep '^m.suggest')"
vm VM_TEST_FREE_KB=1000000 vm_info | grep -q '^m.suggest=0' || bad "s7b: no suggestion without space"
vm media_cmd dismiss; ck "s7b dismissed" "m.suggest=0" "$(vm vm_info | grep '^m.suggest')"
ck "s7b suggestion does not enable anything" "" "$(sed -n 's/^on=//p' $ST/media.conf)"
dd if=/dev/zero of=$T/big70 bs=1M count=70 2>/dev/null; newenv s7c; mkdir -p $MD/Books; cp $T/big70 $MD/Books/x.bin; ck "s7c 70 MB of existing books: no suggestion" "m.suggest=0" "$(vm vm_info | grep '^m.suggest')"; rm -f $T/big70

# 2.8 源检查：哨兵 / id / 文件系统 / 目录 / 链接
newenv s8; mkdir -p $MD/Books; echo b > $MD/Books/b.epub; vm vm_move on Books
vm vm_src_ok Books || bad "s8: good source rejected"
mv $ROOT/.vd-media-id $T/sent; vm vm_src_ok Books && bad "s8: missing sentinel accepted"; mv $T/sent $ROOT/.vd-media-id
echo other > $ROOT/.vd-media-id.x; cp $ROOT/.vd-media-id $T/sent; echo other > $ROOT/.vd-media-id; vm vm_src_ok Books && bad "s8: id mismatch accepted"; cp $T/sent $ROOT/.vd-media-id; rm -f $ROOT/.vd-media-id.x
vm VM_TEST_FS=ext4 vm_src_ok Books && bad "s8: non-vfat accepted"
mv $ROOT/Books $T/sb; vm vm_src_ok Books && bad "s8: missing dir accepted"; ln -s $T/sb $ROOT/Books; vm vm_src_ok Books && bad "s8: symlinked dir accepted"; rm -f $ROOT/Books; mv $T/sb $ROOT/Books
vm vm_src_ok Fonts && bad "s8: non-whitelisted dir accepted"; vm vm_src_ok "../x" && bad "s8: bad name accepted"; vm vm_src_ok "Books Download" && bad "s8: two names accepted"
rm -rf $ROOT; vm vm_src_ok Books && bad "s8: an empty / missing VeraDroid-Media must never count as user data"

# 2.9 目标已有同名文件：内容一样不重复、不一样不覆盖
newenv s9; mkdir -p $MD/Books $ROOT/Books; echo same > $MD/Books/same.epub; echo mine > $MD/Books/diff.epub
echo same > $ROOT/Books/same.epub; echo theirs > $ROOT/Books/diff.epub; echo abc > $ROOT/.vd-media-id; ( . $E/env.sh; . $MEDIA; vm_conf_set id abc )
vm vm_move on Books; ck "s9 result" ok "$(lastv result)"
ck "s9 foreign file untouched" theirs "$(cat $ROOT/Books/diff.epub)"; ck "s9 ours renamed" mine "$(cat $ROOT/Books/diff~1.epub)"
[ ! -e $ROOT/Books/same~1.epub ] || bad "s9: identical file must not be duplicated"; [ ! -e $MD/Books/same.epub ] || bad "s9: identical original must be removed"

# 2.10 legacy 符号链接风格：开着时镜像里是悬空链接，关闭要换回真目录再搬回
newenv s10; mkdir -p $ROOT/Books; echo abc > $ROOT/.vd-media-id; echo kept > $ROOT/Books/l.epub; ( . $E/env.sh; . $MEDIA; vm_conf_set id abc; vm_conf_set on Books )
ln -s /vdmedia/Books $MD/Books; vm vm_move off Books; ck "s10 off result" ok "$(lastv result)"; [ -d $MD/Books ] && [ ! -L $MD/Books ] && [ "$(cat $MD/Books/l.epub)" = kept ] || bad "s10: legacy link not replaced by a real directory with the files"
newenv s10b; mkdir -p $MD; ln -s /somewhere/else $MD/Books; vm vm_move on Books; ck "s10b foreign symlink refused" refused "$(lastv result)"; [ -L $MD/Books ] || bad "s10b: foreign symlink must not be touched"

# 2.11 info 内容 + 卸载 / 更新安装器路径不碰
newenv s11; mkdir -p $MD/Books; echo b > $MD/Books/b.epub; vm vm_move on Books; vm media_cmd "set Books off"
info=$(vm vm_info); echo "$info" | grep -q '^m.dir.Books=pending-off$' || bad "s11: info should show pending-off"; echo "$info" | grep -q '^m.last.result=ok$' || bad "s11: info should carry the last result"
vm media_cmd info; [ -f $E/x/ctl/media ] || bad "s11: media info must write ctl/media"
# tidy.sh：vd_prog_rm 只删程序，不碰 VeraDroid-Media、logs / state / backup
mkdir -p $E/top/veradroid/bin $E/top/veradroid/backup; echo p > $E/top/veradroid/bin/x
( VD_TOP=$E/top; export VD_TOP; . $REPO/host/pw6/boot/lib/tidy.sh; vd_prog_rm $E/top/veradroid ) 2>/dev/null
[ ! -e $E/top/veradroid/bin ] && [ -f $ST/media.conf ] && [ -f $ROOT/Books/b.epub ] && [ -d $E/top/veradroid/backup ] || bad "s11: vd_prog_rm must keep state/backup and never reach VeraDroid-Media"

# ---------- 3. 真 vfat + 真 bind ----------
real=
if [ "$(id -u)" = 0 ] && command -v unshare >/dev/null && command -v mkfs.vfat >/dev/null && command -v losetup >/dev/null && unshare -m true 2>/dev/null && [ -e /dev/loop-control -o -e /dev/loop0 ]; then real=1; fi
if [ -z "$real" ]; then echo "media-on-kindle: real vfat / mount checks skipped (need root, unshare, mkfs.vfat, loop)"
else
cat > $T/tier3.sh <<'EOS'
#!/bin/sh
# 在 unshare -m 里跑：这里的挂载只在这个命名空间里，退出就没了
T=$1; MEDIA=$2; REPO=$3; BBPATH=$4
[ -z "$BBPATH" ] || PATH=$BBPATH:$PATH
mount --make-rprivate / 2>/dev/null
fail=0; bad() { echo "FAIL(real) $*"; fail=1; }
IMG=$T/vfat.img; TOP=$T/rtop; mkdir -p $TOP
dd if=/dev/zero of=$IMG bs=1M count=160 2>/dev/null
mkfs.vfat -F 32 $IMG >/dev/null 2>&1 || mkfs.vfat $IMG >/dev/null 2>&1 || { echo "FAIL(real) mkfs.vfat"; exit 1; }
mount -t vfat -o loop,iocharset=utf8,shortname=mixed $IMG $TOP 2>/dev/null || mount -o loop $IMG $TOP || { echo "SKIP(real) cannot mount vfat loop"; exit 0; }
grep -q " $TOP vfat " /proc/mounts || { echo "FAIL(real) $TOP is not a vfat mount"; fail=1; }
SYSD=$T/rsys; mkdir -p $SYSD/data/media/0 $TOP/veradroid/state $TOP/veradroid/logs; : > $TOP/veradroid-sys.img
MD=$SYSD/data/media/0
RR=$T/rR; W=$T/rw; X=$T/rx; mkdir -p $RR/data/media/0 $W $X/ctl
export VM_TOP=$TOP SYS=$SYSD SYSTEM_IMG=$TOP/veradroid-sys.img W X R=$RR VM_KEEP=2 VM_IMGKEEP=0
. $MEDIA
teardown() { grep " $RR/" /proc/mounts | awk '{ print $2 }' | sort -r | while read -r m; do umount -l "$m" 2>/dev/null; done; rm -rf $W; mkdir -p $W; }
mountvfat() { mount -t vfat -o loop,iocharset=utf8,shortname=mixed $IMG $TOP 2>/dev/null || mount -o loop $IMG $TOP; }
# 3.1 真 vfat 上迁移：非法名、不分大小写
mkdir -p $MD/Books/dir
echo p > "$MD/Books/plain.epub"; echo a > "$MD/Books/a:b.epub"; echo s > "$MD/Books/x?y*.pdf"; echo d > "$MD/Books/end."; echo F > "$MD/Books/dir/Foo.epub"; echo f > "$MD/Books/dir/foo.epub"; echo c > "$MD/Books/中文.epub"
truncate -s 5G "$MD/Books/big.iso" 2>/dev/null
( vm_move on Books )
[ "$(sed -n 's/^result=//p' $VM_LAST)" = partial ] || bad "vfat: expected partial (big.iso stays), got $(cat $VM_LAST | tr '\n' ' ')"
for f in plain.epub a_b.epub x_y_.pdf end_ 中文.epub; do [ -f "$VM_ROOT/Books/$f" ] || bad "vfat: $f missing"; done
[ "$(ls $VM_ROOT/Books/dir | wc -l | tr -d ' ')" = 2 ] || bad "vfat: Foo/foo must both survive on the case-insensitive filesystem: $(ls $VM_ROOT/Books/dir | tr '\n' ' ')"
[ -f $MD/Books_in_image/big.iso ] || bad "vfat: >4GB file must stay in the image dir"
[ -z "$(find $TOP -name '*.vdpart')" ] || bad "vfat: .vdpart left"
vm_src_ok Books || bad "vfat: src_ok on a real vfat with sentinel"
# 3.2 真 bind：开机只读、可写层、写进去的东西在 vfat 上
( media_mkmp; media_mount )
[ -f $W/media.ok.Books ] || bad "mount: media.ok flag missing"
grep -q " $RR/data/media/0/Books " /proc/mounts || bad "mount: target not mounted"
[ "$(cat $RR/data/media/0/Books/plain.epub 2>/dev/null)" = p ] || bad "mount: files not visible through the bind"
( echo x > $RR/data/media/0/Books/new.txt ) 2>/dev/null && bad "mount: boot-time bind must be read-only"
echo chroot > $W/mode; echo $$ > $W/pid
media_rw
echo hello > $RR/data/media/0/Books/new.txt 2>/dev/null || bad "rw: writable layer not writable"
[ "$(cat $VM_ROOT/Books/new.txt 2>/dev/null)" = hello ] || bad "rw: write did not land on the vfat side"
rm -f $RR/data/media/0/Books/new.txt; [ ! -f $VM_ROOT/Books/new.txt ] || bad "rw: delete did not reach vfat"
# 3.3a 运行中哨兵没了：盖只读 tmpfs，vfat 上的文件不动
mv $VM_ROOT/.vd-media-id $T/sentinel.bak
media_guard
[ -f $W/media.drop.Books ] || bad "guard: drop not recorded"
( echo z > $RR/data/media/0/Books/z.txt ) 2>/dev/null && bad "guard: write after drop must fail"
[ -z "$(ls -A $RR/data/media/0/Books)" ] || bad "guard: dropped dir must look empty"
mv $T/sentinel.bak $VM_ROOT/.vd-media-id
[ "$(cat $VM_ROOT/Books/plain.epub)" = p ] || bad "guard: vfat files must be untouched"
teardown
# 3.3b 运行中 vfat 整个掉线（卸载）：绑定还抓着旧的文件系统，必须盖只读 tmpfs，不能继续往里写
( media_mkmp; media_mount ); echo chroot > $W/mode; echo $$ > $W/pid; media_rw
echo before > $RR/data/media/0/Books/before.txt
umount -l $TOP
media_guard
[ -f $W/media.drop.Books ] || bad "drop: vfat gone, drop not recorded"
( echo z > $RR/data/media/0/Books/z.txt ) 2>/dev/null && bad "drop: write after the vfat went away must fail"
[ -z "$(ls -A $RR/data/media/0/Books)" ] || bad "drop: dropped dir must look empty"
teardown
mountvfat
[ "$(cat $VM_ROOT/Books/before.txt)" = before ] || bad "drop: file written before the drop must be on the vfat"
[ ! -e $VM_ROOT/Books/z.txt ] || bad "drop: file written after the drop must not exist"
[ -z "$(ls -A $MD/Books)" ] || bad "drop: the image directory underneath got data written"
# 3.4 开机时 VeraDroid-Media/Books 被人（USB 上）删了：不绑、不把空目录当成用户数据，目录盖只读空 tmpfs，镜像里的目录不被写
mv $VM_ROOT/Books $T/Books.moved
( media_mkmp; media_mount ) 2>/dev/null
[ ! -f $W/media.ok.Books ] || bad "gone: must not be flagged ok when the source dir is gone"
grep " $RR/data/media/0/Books " /proc/mounts | tail -1 | grep -q tmpfs || bad "gone: target must be covered by a tmpfs"
( echo z > $RR/data/media/0/Books/z.txt ) 2>/dev/null && bad "gone: write into the guarded dir must fail"
teardown
[ -z "$(ls -A $RR/data/media/0/Books)" ] || bad "gone: the image directory underneath got data written"
mv $T/Books.moved $VM_ROOT/Books
# 3.5 残留：镜像里目标目录非空（以前写过东西）原样挪开，不删
echo stray > $RR/data/media/0/Books/stray.txt
( media_mkmp; media_mount ) 2>/dev/null
ls $RR/data/media/0 | grep -q '^Books.stray-' || bad "stray: non-empty target must be set aside"
[ "$(cat $RR/data/media/0/Books.stray-*/stray.txt)" = stray ] || bad "stray: data lost"
teardown
# 3.6 legacy 风格：符号链接
rm -rf $RR/data/media/0/*; mkdir -p $RR/data/media/0
VM_STYLE=link
( media_mkmp; media_mount ) 2>/dev/null
[ "$(readlink $RR/data/media/0/Books)" = "$VM_MP/Books" ] || bad "link: target must be a symlink to $VM_MP/Books"
[ -f $W/media.ok.Books ] || bad "link: ok flag"
[ "$(cat $RR$VM_MP/Books/plain.epub)" = p ] || bad "link: mount point does not show the vfat files"
teardown
umount $TOP 2>/dev/null
exit $fail
EOS
unshare -m sh $T/tier3.sh "$T" "$MEDIA" "$REPO" "${BBPATH:-}" || fail=1
losetup -a 2>/dev/null | grep -q "$T" && { bad "loop device leaked: $(losetup -a | grep "$T")"; for l in $(losetup -a | grep "$T" | cut -d: -f1); do losetup -d $l; done; }
fi
[ $fail = 0 ] && echo "media-on-kindle: ok ($n checks)"
exit $fail
