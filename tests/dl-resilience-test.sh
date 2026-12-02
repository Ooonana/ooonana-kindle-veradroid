#!/bin/sh
# 下载稳定性（docs/download-speed.md 的“失败切换 / 续传 / 空间 / 日志”）。全部在本机，不用 QEMU、不碰设备：
#  1. 镜像列表：先向服务器要（5 秒超时）；要不到（404 / 超时 / 没写）用元数据里的，再没有用内置默认；VD_MIRROR 排第一。
#  2. 服务器 /api/mirrors（cloud/app.py）：没有 data/mirrors.json = 默认直链；有就按文件；[] = 关。
#  3. 排序：探测失败（死 / 404 / 无 Range）的排到后面，能用的镜像先于主站。
#  4. 中途卡住（低速超时）→ 换下一个镜像续传，结果和原文件一样；中途断线（curl 18）同理；坏镜像本次不再选。
#  5. 失败记录：dlfail 行里有镜像域名、curl 退出码、用时，没有路径 / 查询 / 用户信息。
#  6. 放弃时不留半截文件；剩余空间不够时明确提示（DL_RC=23，dl_fail_msg）、删掉半截文件、不开始下载。
#  7. 老安装器（bootstrap-legacy.sh）和新安装器（bootstrap.sh）的 vd_download 都跑一遍。
#  8. 入口脚本 VeraDroid-Update.sh 和三份 auto-update.sh（单文件分发，不能 source）：内联同一块 vd_mirrors，和安装器里的函数一字不差；服务器镜像列表 + 选源 + 换镜像 + 续传 + dlfail 日志都真跑一遍。
set -eu
cd "$(dirname "$0")/.."
fail() { echo "FAIL: $*"; exit 1; }
L=cloud/static/bootstrap-legacy.sh; N=cloud/static/bootstrap.sh
blk() { sed -n "/^# BEGIN $1\$/,/^# END $1\$/p" "$2"; }
fn() { awk -v n="$1" '$0 ~ "^" n "\\(\\) \\{" { p = 1 } p { print } p && /^}/ { exit }' "$2"; }
command -v python3 >/dev/null && command -v curl >/dev/null || { echo "dl-resilience-test SKIP (no python3 / curl)"; exit 0; }
SH=${TEST_SH:-sh}

W=$(mktemp -d "${TMPDIR:-/tmp}/vd-dlres.XXXXXX"); SRV=
trap '[ -z "$SRV" ] || { kill $SRV 2>/dev/null; wait $SRV 2>/dev/null || true; }; rm -rf "$W"' EXIT
mkdir -p "$W/root/bundles" "$W/tmp"
head -c 9437184 /dev/urandom > "$W/root/bundles/big.tar.gz"        # 9 MB：分段
head -c 3145728 /dev/urandom > "$W/root/bundles/mid.tar.gz"        # 3 MB：单连接
python3 tests/fixtures/dlres-srv.py "$W/root" "$W/port" & SRV=$!
i=0; while [ ! -s "$W/port" ]; do i=$((i + 1)); [ $i -lt 50 ] || fail "test server did not start"; sleep 0.1; done
P=$(cat "$W/port"); H=http://127.0.0.1:$P
sum() { if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -c1-64; else shasum -a 256 "$1" | cut -c1-64; fi; }
printf '{"ok":true,"mirrors":["%s/m-ok","https://extra.example/{name}"]}' "$H" > "$W/mirrors.json"

# ---- 2. 服务器接口（app.py 里的两个函数原样拿出来跑）----
python3 -I - "$W" <<'PY' || fail "app.py /api/mirrors"
import ast, json, pathlib, sys, tempfile
w = pathlib.Path(sys.argv[1])
src = open('cloud/app.py', encoding='utf-8').read()
tree = ast.parse(src)
keep = []
for n in tree.body:
    if isinstance(n, ast.FunctionDef) and n.name in ('download_mirrors', 'api_mirrors'):
        n.decorator_list = []; keep.append(n)
    elif isinstance(n, ast.Assign) and any(getattr(t, 'id', '') == 'DEFAULT_DIRECT_MIRROR' for t in n.targets):
        keep.append(n)
assert len(keep) == 3, 'functions not found: %d' % len(keep)
class JSONResponse:
    def __init__(self, body, headers=None): self.body, self.headers = body, headers
d = pathlib.Path(tempfile.mkdtemp())
g = {'json': json, 'DATA': d, 'JSONResponse': JSONResponse}
exec(compile(ast.Module(body=keep, type_ignores=[]), 'app', 'exec'), g)
r = g['api_mirrors']()
assert r.body == {'ok': True, 'mirrors': ['https://dl.wenjin.jp']}, r.body
assert r.headers['Cache-Control'] == 'no-store'
(d / 'mirrors.json').write_text(json.dumps({'mirrors': ['https://dl.wenjin.jp', 'http://insecure', 'https://github.example/{name}']}))
assert g['api_mirrors']().body['mirrors'] == ['https://dl.wenjin.jp', 'https://github.example/{name}'], g['api_mirrors']().body
(d / 'mirrors.json').write_text(json.dumps({'mirrors': []}))
assert g['api_mirrors']().body['mirrors'] == [], 'mirrors off'
PY
grep -q '^@app.get("/api/mirrors")' cloud/app.py || fail "route missing"

for INST in $L $N; do
echo "== $INST"
TMP=$W/tmp; rm -rf "$TMP"; mkdir -p "$TMP"
BASE=$H/main; VD_MIRROR=; unset VD_MIN_BPS VD_STALL_BPS VD_STALL_SEC VD_SEGS 2>/dev/null || true
curl_do() { curl "$@"; }
vlog() { echo "$*" >> "$W/vlog"; }
fsize() { { wc -c < "$1"; } 2>/dev/null | tr -d ' ' || true; }
vp_now() { date +%s; }
sleep() { command sleep 0.2; }
# vd_download 要的画面函数：空的就行
show() { :; }; progress_line() { :; }; vp_progress() { :; }; vp_upgrade() { :; }; vp_status() { :; }
vp_mb() { echo $(( ${1:-0} / 1048576 )); }; vp_rate() { echo "$(( ${1:-0} / 1024 )) KB/s"; }; vp_mmss() { echo "${1:-0}s"; }
VP_MODE=fb; NET_SUM=; VP_EN2=; DL_EARLY=1; DL_RC=0
eval "$(blk vd_dl $INST)"
eval "$(fn vd_download $INST)"
eval "$(fn dl_fail_msg $INST)"
# vd_download 的 15 / 60 秒卡住判断在测试里等不起：低速超时（curl）负责
: > "$W/vlog"

# ---- 1. 镜像列表 ----
BASE=$H/main; vd_mirrors_load '{"version":"1"}'
[ "$(echo $VD_MIRRORS)" = "$H/m-ok https://extra.example/{name}" ] || fail "list from the server not used: '$VD_MIRRORS'"
BASE=$H/nolist; vd_mirrors_load '{"mirrors": ["http://a.example/x"]}'
[ "$(echo $VD_MIRRORS)" = "http://a.example/x" ] || fail "404 list: metadata not used: '$VD_MIRRORS'"
BASE=$H/nolist; vd_mirrors_load '{"mirrors": []}'; [ -z "$VD_MIRRORS" ] || fail "metadata [] ignored: '$VD_MIRRORS'"
BASE=$H/empty-list; vd_mirrors_load '{"version":"1"}'
case "$VD_MIRRORS" in https://dl.wenjin.jp) ;; *) fail "server without list and metadata without mirrors: default expected, got '$VD_MIRRORS'" ;; esac
BASE=http://127.0.0.1:1; vd_mirrors_load '{"version":"1"}'
[ "$(echo $VD_MIRRORS)" = "https://dl.wenjin.jp" ] || fail "dead server: default expected: '$VD_MIRRORS'"
t0=$(date +%s); BASE=$H/slowlist; vd_mirrors_load '{"mirrors": ["http://s.example"]}'; t1=$(date +%s)
[ $((t1 - t0)) -le 7 ] || fail "list request not limited to ~5 s ($((t1 - t0)) s)"
[ "$(echo $VD_MIRRORS)" = "http://s.example" ] || fail "slow list server: metadata expected: '$VD_MIRRORS'"
BASE=$H/main; VD_MIRROR=http://first.example; vd_mirrors_load '{}'
[ "$(echo $VD_MIRRORS | cut -d' ' -f1)" = "http://first.example" ] || fail "VD_MIRROR not first: '$VD_MIRRORS'"
VD_MIRROR=
grep -q 'mirrors: list from the server' "$W/vlog" || fail "list source not logged"

# ---- 3. 排序 ----
BASE=$H/main; U=$H/main/bundles/big.tar.gz; want=$(sum "$W/root/bundles/big.tar.gz"); SZ=$(fsize "$W/root/bundles/big.tar.gz")
VD_MIRRORS="http://127.0.0.1:1 $H/m-ok "; rm -f "$TMP/dl.bad" "$TMP/dl.pick"
set -- $(vd_pick "$U"); [ "$1" = "$H/m-ok/main/bundles/big.tar.gz" ] || fail "dead mirror first, not skipped: $*"
vd_bad 127.0.0.1; VD_MIRRORS="$H/m-ok "
set -- $(vd_pick "$U"); [ "$1" = "$U" ] && [ "$2" = 0 ] || fail "all candidates bad: main site expected (nothing answered): $*"
[ ! -f "$TMP/dl.bad" ] || fail "bad list not cleared after 'nothing answered'"

# ---- 4. 中途卡住 / 断线 → 换镜像续传 ----
for MODE in m-stall m-cut; do
    rm -rf "$W/o" "$W/o.seg" "$TMP/dl.bad" "$TMP/dl.pick"; : > "$W/vlog"
    VD_MIRRORS="$H/$MODE "; VD_STALL_BPS=65536; VD_STALL_SEC=2
    t0=$(date +%s)
    vd_download "$U" "$W/o" "$SZ" || fail "$MODE: download failed (DL_RC=$DL_RC)"
    [ "$(sum "$W/o")" = "$want" ] || fail "$MODE: content differs after failover"
    [ ! -d "$W/o.seg" ] || fail "$MODE: segments left"
    [ $(( $(date +%s) - t0 )) -lt 40 ] || fail "$MODE: too slow (waited for the hanging mirror?)"
    grep -q "dlfail: mirror=127.0.0.1 curl=[0-9]* .*elapsed=[0-9]*s" "$W/vlog" || fail "$MODE: no dlfail line: $(cat "$W/vlog")"
    grep -q "marked bad" "$W/vlog" || fail "$MODE: mirror not marked bad"
    grep -q "dlok: mirror=127.0.0.1 elapsed=" "$W/vlog" || fail "$MODE: no dlok line"
    grep '^dlfail\|dlfail:' "$W/vlog" | grep -q '/bundles\|?\|big.tar' && fail "$MODE: dlfail line leaks path / query"
done
# 单连接（小于 8 MB）也一样
MU=$H/main/bundles/mid.tar.gz; wm=$(sum "$W/root/bundles/mid.tar.gz"); SM=$(fsize "$W/root/bundles/mid.tar.gz")
rm -rf "$W/o" "$W/o.seg" "$TMP/dl.bad" "$TMP/dl.pick"; : > "$W/vlog"
VD_MIRRORS="$H/m-stall "
vd_download "$MU" "$W/o" "$SM" || fail "single: download failed (DL_RC=$DL_RC)"
[ "$(sum "$W/o")" = "$wm" ] || fail "single: content differs after failover"
grep -q "dlfail: mirror=127.0.0.1 curl=28" "$W/vlog" || fail "single: stall not reported as curl 28: $(cat "$W/vlog")"

# ---- 6. 放弃不留半截文件；空间不够 ----
rm -rf "$W/o" "$W/o.seg" "$TMP/dl.bad" "$TMP/dl.pick"; : > "$W/vlog"
head -c 1000 "$W/root/bundles/mid.tar.gz" > "$W/o"
VD_MIRRORS=; DL=http://127.0.0.1:1/main/bundles/mid.tar.gz
vd_download "$DL" "$W/o" "$SM" && fail "download from a dead server succeeded"
[ ! -e "$W/o" ] && [ ! -e "$W/o.seg" ] && [ ! -e "$W/o.rc" ] || fail "partial file left after giving up"
grep -q "dlfail: mirror=127.0.0.1 curl=7" "$W/vlog" || fail "refused connection not logged: $(cat "$W/vlog")"
vd_freekb() { echo 100; }
mkdir -p "$W/o.seg"; echo x > "$W/o.seg/0"; : > "$W/vlog"; : > "$W/requests.log"
vd_download "$MU" "$W/o" "$SM" && fail "download started without room"
[ "$DL_RC" = 23 ] || fail "no-space DL_RC=$DL_RC"
[ ! -e "$W/o" ] && [ ! -e "$W/o.seg" ] || fail "partial left after no-space"
[ ! -s "$W/requests.log" ] || fail "something was requested although there was no room"
grep -q "dlfail: no space" "$W/vlog" || fail "no-space not logged"
case "$(dl_fail_msg 23)" in *存储空间不够*) ;; *) fail "no-space message" ;; esac
case "$(dl_fail_msg 7)" in *"curl 7"*) ;; *) fail "other message" ;; esac
eval "$(fn vd_freekb /dev/null)" 2>/dev/null || true
eval "$(blk vd_dl $INST)"; k=$(vd_freekb "$W"); [ "$k" -gt 0 ] 2>/dev/null || fail "vd_freekb on this system: '$k'"
done

# ---- 5/8. 入口脚本 / 自动更新：同一份镜像代码、失败记录、失败切换、续传 ----
# 入口脚本（VeraDroid-Update.sh）和三份 auto-update.sh 是单文件分发、不能 source bootstrap.sh：vd_mirrors 块内联在每个文件里，
# 这里保证 ① 四份一字不差；② 里面 vd_host … vd_pick 几个函数和两个安装器里的一字不差；③ 块里的代码真的能跑（失败切换 / 续传）。
AUS="host/pw6/boot/lib/auto-update.sh host/k49/boot/lib/auto-update.sh host/legacy/boot/lib/auto-update.sh"
ENTRIES="cloud/static/VeraDroid-Update.sh $AUS"
fn1() { awk -v n="$1" '$0 ~ "^" n "\\(\\) \\{" { p = 1; print; if ($0 ~ /\}[ \t]*$/) exit; next } p { print } p && /^}/ { exit }' "$2"; }   # 一行写完的函数（以 } 结尾）只取那一行
for f in $ENTRIES; do
    grep -q 'dlfail mirror=' $f || fail "$f: no dlfail log"
    [ -n "$(blk vd_mirrors $f)" ] || fail "$f: no vd_mirrors block"
    [ "$(blk vd_mirrors $f)" = "$(blk vd_mirrors cloud/static/VeraDroid-Update.sh)" ] || fail "$f: vd_mirrors block differs from VeraDroid-Update.sh"
    grep -q 'BS_ALT=' $f && fail "$f: hard-coded BS_ALT left"
    grep -q 'vd_mirrors_load' $f || fail "$f: mirror list never loaded"
    for n in vd_host vd_bad vd_isbad vd_mirrors_load vd_mirrors_from vd_cands vd_pick; do
        a=$(blk vd_mirrors $f | fn1 $n /dev/stdin); [ -n "$a" ] || fail "$f: no $n in the block"
        for inst in $L $N; do [ "$a" = "$(fn1 $n $inst)" ] || fail "$f: $n differs from $inst"; done
    done
done
for f in $AUS; do
    grep -q '^    au_mine$' $f && grep -A1 '^    au_mine$' $f | grep -q '^    vdm_start$' || fail "$f: vdm_start not at the top of the check loop"
    grep -q 'au_script "\$BASE/' $f || fail "$f: installer not via au_script"
    for n in au_meta au_script vdm_start; do [ "$(fn1 $n $f)" = "$(fn1 $n host/pw6/boot/lib/auto-update.sh)" ] || fail "$f: $n differs from pw6"; done
done
for f in $L $N $ENTRIES; do $SH -n $f || fail "syntax $f"; done

# 一个 ~600 KB 的合法 sh 脚本（比 256 KB 探测大，m-stall / m-cut 才会中途出问题），一个坏脚本，几份元数据
mkdir -p "$W/root/static"
{ printf '#!/bin/sh\necho installer-ok\n'; i=0; while [ $i -lt 9000 ]; do echo "# padding line $i xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"; i=$((i + 1)); done; } > "$W/root/static/bs.sh"
printf 'if then\n' > "$W/root/static/broken.sh"
printf '{"version":"9.9","url":"http://x/y.tar.gz","sha256":"00"}' > "$W/root/static/meta.json"
printf 'not json' > "$W/root/static/junk.json"
BSZ=$(fsize "$W/root/static/bs.sh"); bsw=$(sum "$W/root/static/bs.sh")
for f in $ENTRIES; do
echo "== $f"
(
    set -eu
    BASE=$H/main; TMP=$W/tmp-e; LOG=$W/e.log; VDM_WHAT=installer; VD_MIRROR=; DIRECT=https://dl.wenjin.jp
    unset VD_MIN_BPS VD_DIRECT 2>/dev/null || true
    curl_do() { curl "$@"; }
    vlog() { echo "$*" >> "$W/vlog"; }
    vp_now() { date +%s; }
    sleep() { command sleep 0.2; }
    eval "$(blk vd_mirrors $f)"
    case "$f" in */auto-update.sh) eval "$(fn1 vdm_start $f)"; eval "$(fn1 au_meta $f)"; eval "$(fn1 au_script $f)" ;; esac
    start() { rm -rf "$TMP"; mkdir -p "$TMP"; : > "$W/vlog"; : > "$W/requests.log"; rm -f "$W/o"; }
    bs="$H/main/static/bs.sh?t=1"
    # 服务器的镜像列表（/api/mirrors）：好镜像直接用、主站一次都不碰；日志里有列表来源
    start; vd_mirrors_load ""; [ "$(echo $VD_MIRRORS)" = "$H/m-ok https://extra.example/{name}" ] || fail "$f: list from the server not used: '$VD_MIRRORS'"
    vdm_get "$bs" "$W/o" vdm_sh_ok || fail "$f: download from the good mirror failed"
    [ "$(sum "$W/o")" = "$bsw" ] || fail "$f: content differs"
        grep -q '^/main/static/' "$W/requests.log" && fail "$f: main site requested although the mirror was good"
    grep -q 'mirrors: list from the server' "$W/vlog" || fail "$f: list source not logged"
    # 服务器要不到：用内置默认（dl.wenjin.jp，这里只看列表、不下载）
    start; BASE=$H/nolist; vd_mirrors_load ""; [ "$(echo $VD_MIRRORS)" = "https://dl.wenjin.jp" ] || fail "$f: built-in default expected: '$VD_MIRRORS'"
    BASE=http://127.0.0.1:1; vd_mirrors_load ""; [ "$(echo $VD_MIRRORS)" = "https://dl.wenjin.jp" ] || fail "$f: dead server: default expected"
    BASE=$H/slowlist; t0=$(date +%s); vd_mirrors_load ""; [ $(( $(date +%s) - t0 )) -le 7 ] || fail "$f: list request not limited to ~5 s"
    BASE=$H/main
    # 死镜像、404 镜像在前：换到好的；日志里没有路径 / 查询
    start; VD_MIRRORS="http://127.0.0.1:1 $H/m-none $H/m-ok "
    vdm_get "$bs" "$W/o" vdm_sh_ok || fail "$f: no failover past a dead / 404 mirror"
    [ "$(sum "$W/o")" = "$bsw" ] || fail "$f: content differs after skipping dead mirrors"
    # 中途断线（curl 18；中途卡住的低速超时在上面安装器的测试里跑过）：已下的部分留着，换镜像 / 主站接着下（Range 续传），结果和原文件一样
    for MODE in m-cut; do
        start; VD_MIRRORS="$H/$MODE "; VD_STALL_BPS=1
        t0=$(date +%s)
        vdm_get "$bs" "$W/o" vdm_sh_ok || fail "$f: $MODE: download failed"
        [ "$(sum "$W/o")" = "$bsw" ] || fail "$f: $MODE: content differs after failover"
        [ $(( $(date +%s) - t0 )) -lt 90 ] || fail "$f: $MODE: too slow"
        grep -q "dlfail mirror=127.0.0.1 curl=[0-9]* elapsed=[0-9]*s (installer)" "$W/vlog" || fail "$f: $MODE: no dlfail line: $(cat "$W/vlog")"
        grep 'dlfail' "$W/vlog" | grep -q '/static\|?\|bs.sh' && fail "$f: $MODE: dlfail line leaks path / query"
        grep -q '^/main/static/bs.sh bytes=[1-9][0-9]*-' "$W/requests.log" || fail "$f: $MODE: not resumed from the partial file: $(cat "$W/requests.log")"
    done
    # 已有半截文件：接着下（Range），不是重来
    start; VD_MIRRORS="$H/m-ok "; head -c 100000 "$W/root/static/bs.sh" > "$W/o"
    vdm_get "$bs" "$W/o" vdm_sh_ok || fail "$f: resume failed"
    [ "$(sum "$W/o")" = "$bsw" ] || fail "$f: content differs after resume"
    grep -q 'bytes=100000-' "$W/requests.log" || fail "$f: resume did not ask for the rest: $(cat "$W/requests.log")"
    # 内容不对（语法检查不过）：不留文件、返回失败；全部连不上：同样
    start; VD_MIRRORS="$H/m-ok "
    vdm_get "$H/main/static/broken.sh" "$W/o" vdm_sh_ok && fail "$f: broken script accepted"
    [ ! -e "$W/o" ] || fail "$f: broken script left behind"
    start; VD_MIRRORS="http://127.0.0.1:1 "
    vdm_get "http://127.0.0.1:1/main/static/bs.sh" "$W/o" vdm_sh_ok && fail "$f: dead servers succeeded"
    [ ! -e "$W/o" ] || fail "$f: partial file left after giving up"
    grep -q "dlfail mirror=127.0.0.1 curl=7 elapsed=" "$W/vlog" || fail "$f: refused connection not logged: $(cat "$W/vlog")"
    case "$f" in */auto-update.sh)
        # au_script / au_meta / vdm_start
        start; DIRECT=https://dl.wenjin.jp; vdm_start; [ "$(echo $VD_MIRRORS)" = "$H/m-ok https://extra.example/{name}" ] || fail "$f: vdm_start list: '$VD_MIRRORS'"
        au_script "$bs" "$W/o" || fail "$f: au_script"; [ "$(sum "$W/o")" = "$bsw" ] || fail "$f: au_script content"
        grep -q '^/main/static/' "$W/requests.log" && fail "$f: au_script used the main site although the mirror had it"
        au_script "$H/main/static/broken.sh" "$W/o" && fail "$f: au_script accepted a broken script"; [ ! -e "$W/o" ] || fail "$f: broken left"
        j=$(au_meta "$H/main/static/meta.json?t=1") || fail "$f: au_meta"; case "$j" in *'"9.9"'*) ;; *) fail "$f: au_meta: $j" ;; esac
        : > "$W/requests.log"; au_meta "$H/main/static/meta.json" >/dev/null; grep -q '^/main/static/' "$W/requests.log" && fail "$f: au_meta used the main site although the mirror had it"
        # 镜像回的不像元数据：跳过，用主站；镜像 404：用主站
        VD_MIRRORS="$H/m-ok "; j=$(au_meta "$H/main/static/junk.json") || fail "$f: au_meta junk"; [ "$j" = "not json" ] || fail "$f: junk: main site expected"
        VD_MIRRORS="$H/m-none "; j=$(au_meta "$H/main/static/meta.json") || fail "$f: au_meta 404 mirror"; case "$j" in *'"9.9"'*) ;; *) fail "$f: au_meta fallback" ;; esac
        # VD_DIRECT= 关掉：不问服务器、不用镜像；VD_DIRECT 写别的：排在最前
        start; DIRECT=; vdm_start; [ -z "$VD_MIRRORS" ] || fail "$f: VD_DIRECT= still uses mirrors: '$VD_MIRRORS'"
        [ ! -s "$W/requests.log" ] || fail "$f: asked the server although the direct link is off"
        au_script "$bs" "$W/o" && [ "$(sum "$W/o")" = "$bsw" ] || fail "$f: au_script without mirrors"
        DIRECT=http://custom.example/; vdm_start; [ "$(echo $VD_MIRRORS | cut -d' ' -f1)" = "http://custom.example" ] || fail "$f: custom VD_DIRECT not first: '$VD_MIRRORS'"
        ;;
    esac
) || exit 1
done

# VeraDroid-Update.sh 整个跑一遍（本机：服务器给镜像列表，装一个假的 bootstrap）
printf '#!/bin/sh\necho ran > "%s/ran"\nexit 0\n' "$W" > "$W/root/bootstrap.sh"
rm -f "$W/ran"; : > "$W/requests.log"
VD_BASE=$H/main $SH cloud/static/VeraDroid-Update.sh >/dev/null 2>&1 || fail "VeraDroid-Update.sh exit code"
[ "$(cat "$W/ran" 2>/dev/null)" = ran ] || fail "VeraDroid-Update.sh did not run the downloaded installer"
grep -q '^/m-ok/main/bootstrap.sh' "$W/requests.log" || fail "VeraDroid-Update.sh did not take the installer from the server's mirror: $(cat "$W/requests.log")"
grep -q '^/main/bootstrap.sh' "$W/requests.log" && fail "VeraDroid-Update.sh touched the main site although the mirror was good"
# ---- 9. the curl of the 5.19 / 5.20 firmwares ends a --speed-limit abort with 100 / 102 ("Operation too slow"), not 28: the stalled mirror must still be marked bad and the partial file kept (found on the emulators) ----
for f in $N $L; do
    grep -q '"\$DL_RC" = 102' "$f" && grep -q '"\$DL_RC" = 100' "$f" && grep -q "grep -qi 'too slow'" "$f" || fail "$f: a curl 100 / 102 / 'too slow' round does not mark the mirror bad"
done
for f in cloud/static/VeraDroid-Update.sh host/pw6/boot/lib/auto-update.sh host/k49/boot/lib/auto-update.sh host/legacy/boot/lib/auto-update.sh; do
    grep -q 'case "\$g_rc" in 18|28|100|102|' "$f" || fail "$f: curl 100 / 102 is not treated as a resumable stall"
done
for f in $N $L; do
    grep -q 'dl.fc.' "$f" && grep -q '_nf -ge 2' "$f" || fail "$f: a mirror that fails two rounds in a row is not marked bad (a dropping mirror was retried 5 times, the next sources never tried: r110 emulator, curl 18 after 512 KB per round)"
done
echo "dl-resilience-test OK"
