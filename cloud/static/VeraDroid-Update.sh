#!/bin/sh
# Name: VeraDroid 更新
# Author: ajie / wenjin.jp
# Icon: data:image/png;base64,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
# Tap this book to download and apply the latest full image (keeps all books, apps and settings).
# Supports ALL model families: PW6 / Colorsoft (5.x), PW5 / KT5 / KT6 / Scribe (4.9),
# and legacy 3.0 / 4.1 models (PW2 / PW3 / Voyage / PW4 / KT4 / Oasis 1·2·3).
trap '' PIPE   # 书库启动器把输出管道给 fbink；fbink 缺失/崩溃时管道断开，不能让 SIGPIPE 杀掉脚本
PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH; export PATH   # 系统自带的 curl/tar 优先：越狱工具或插件装的 curl 可能没有根证书（HTTPS 全部失败）
BASE=${VD_BASE:-https://veradroid.wenjin.jp}
# eips 只有 ASCII 字形：以前这里的中文提示画不出来，下载失败时屏幕上什么都没有。安装器（bootstrap.sh）自己会画中文进度和错误。
# 整个脚本包在 { } 里：安装过程中这个文件可能被改写，sh 先读完再执行。
{
LOG=/mnt/us/veradroid/logs/install.log; mkdir -p /mnt/us/veradroid/logs 2>/dev/null
echo "==== $(date) update entry tapped (kernel=$(uname -r))" >> "$LOG" 2>/dev/null
eips 1 2 "VeraDroid: checking for updates...                " >/dev/null 2>&1
BSF="/tmp/vd-bootstrap.$$.sh"
BS_URL="$BASE/bootstrap.sh"
case "$(uname -r)" in
    3.*|4.1.*)
        BS_URL="$BASE/static/bootstrap-legacy.sh"
        export VD_EXPERIMENTAL=1 VD_EMUONLY_OK=1
        ;;
    4.*)
        export VD_EXPERIMENTAL=1
        ;;
esac
# 安装器本身也走服务器下发的镜像列表（/api/mirrors，5 秒超时，要不到用内置默认）：选源 → 失败换镜像 → 断点续传；全部失败才报“连不上”。
# 下面这一块和 auto-update.sh、bootstrap.sh 里的是同一份代码（tests/dl-resilience-test.sh 逐个比对）。
TMP=/tmp/vd-update.$$; rm -rf "$TMP"; mkdir -p "$TMP" 2>/dev/null
trap 'rm -f "$BSF"; rm -rf "$TMP"' EXIT
curl_do() { curl -4 --http1.1 "$@"; }
vlog() { echo "$(date) update: $*" >> "$LOG" 2>/dev/null; }
vp_now() { date +%s; }
# BEGIN vd_mirrors
# ---- 镜像列表 + 选源 + 失败切换 + 续传（入口脚本 / 自动更新用的精简版；docs/download-speed.md）----
# 这一块在 VeraDroid-Update.sh 和各机型的 auto-update.sh 里一字不差，vd_host … vd_pick 这几个函数又和 bootstrap.sh / bootstrap-legacy.sh 里的一字不差
# （tests/dl-resilience-test.sh 逐个比对）：向服务器要镜像列表（/api/mirrors，5 秒超时，要不到用内置默认）、直链优先选源、坏镜像本次不再选。
# 要用到：curl_do、vlog（写日志）、vp_now、$TMP（临时目录，装 dl.bad / dl.pick）、$BASE、$VDM_WHAT（日志里写的文件名）。
VD_SEGS=1; VD_MIN_BPS=${VD_MIN_BPS:-51200}; case "$VD_MIN_BPS" in ''|*[!0-9]*) VD_MIN_BPS=51200 ;; esac
VD_DEF_MIRRORS='"https://dl.wenjin.jp"'; VD_MIRRORS=
vd_host() { v_h=${1#*://}; v_h=${v_h%%/*}; v_h=${v_h##*@}; printf '%s' "${v_h%%:*}"; }
vd_bad() { vd_isbad "$1" || echo "$1" >> "$TMP/dl.bad" 2>/dev/null; rm -f "$TMP/dl.pick"; return 0; }
vd_isbad() { grep -Fxq "$1" "$TMP/dl.bad" 2>/dev/null; }
vd_mirrors_load() { # 元数据 json
    l_j=$(curl_do -fsSL --connect-timeout 3 --max-time 5 "${BASE%/}/api/mirrors?t=$(vp_now)" 2>/dev/null) || l_j=
    if printf '%s' "$l_j" | grep -q '"mirrors"'; then vlog "mirrors: list from the server"; vd_mirrors_from "$l_j"
    else vlog "mirrors: no list from the server, using the metadata / built-in default"; vd_mirrors_from "$1"; fi
}
vd_mirrors_from() { # 元数据 json → VD_MIRRORS（空格分开）
    m_pat='https'; case "$BASE" in http://*) m_pat='https\{0,1\}' ;; esac
    VD_MIRRORS=$( { [ -z "${VD_MIRROR:-}" ] || printf '"%s",' "$VD_MIRROR"
        if printf '%s' "$1" | grep -q '"mirrors"'; then printf '%s' "$1" | tr -d '\n' | sed -n 's/.*"mirrors": *\[\([^]]*\)\].*/\1/p'
        else printf '%s' "$VD_DEF_MIRRORS"; fi; } | tr ',' '\n' \
        | sed -n "s/^[ ]*\"\\($m_pat:\\/\\/[^\" ]*\\)\"[ ]*\$/\\1/p" | head -n 6 | tr '\n' ' ')
    [ -z "$VD_MIRRORS" ] || vlog "mirrors: $VD_MIRRORS"
    return 0
}
vd_cands() { # 主站地址 → 候选地址（每行一个：镜像按顺序在前，主站最后）
    c_k=${1#*://}; c_k=${c_k#*/}; c_k=${c_k%%\?*}; c_n=${c_k##*/}
    for c_m in $VD_MIRRORS; do
        case "$c_m" in *'{name}'*) printf '%s\n' "$c_m" | sed "s|{name}|$c_n|" ;; *) printf '%s\n' "${c_m%/}/$c_k" ;; esac
    done
    printf '%s\n' "$1"
}
vd_pick() {
    p_o=$1; p_best=; p_bs=-1; p_seg=1; p_why=
    for p_u in $(vd_cands "$p_o"); do
        vd_isbad "$(vd_host "$p_u")" && { vlog "probe: $(vd_host "$p_u") skipped (failed earlier in this install)"; continue; }
        p_rc=0; p_w=$(curl_do -sL -o /dev/null -r 0-262143 --connect-timeout 8 --max-time 12 -w '%{http_code} %{size_download} %{time_total}' "$p_u" 2>/dev/null) || { p_rc=$?; p_w="000 0 0"; }
        set -- $p_w
        # 206 = 支持 Range；镜像必须支持（不然多半是错误页 / 跳转页），主站 200 也行（不分段）
        case "$1" in 206) ;; 200) [ "$p_u" = "$p_o" ] || { vlog "probe: $(vd_host "$p_u") -> HTTP 200 (no Range) curl=$p_rc"; continue; } ;; *) vlog "probe: $p_u -> HTTP $1 curl=$p_rc"; continue ;; esac
        p_sp=$(awk -v b="$2" -v t="$3" 'BEGIN { if (t > 0) printf "%d", b / t; else print 0 }')
        vlog "probe: $p_u -> HTTP $1, $2 bytes, $p_sp B/s"
        # 直链优先：镜像够快（或整个小文件都拿到了）就用它，后面的（主站）不测
        if [ "$p_u" != "$p_o" ] && [ "$1" = 206 ] && { [ "$p_sp" -ge "$VD_MIN_BPS" ] || [ "$2" -lt 262144 ]; } 2>/dev/null; then
            p_best=$p_u; p_bs=$p_sp; p_seg=$VD_SEGS; p_why="mirror first"; break
        fi
        if [ "$p_sp" -gt "$p_bs" ] 2>/dev/null; then p_best=$p_u; p_bs=$p_sp; p_seg=1; [ "$1" = 206 ] && p_seg=$VD_SEGS; p_why=fastest; fi
    done
    [ -n "$p_best" ] || { p_best=$p_o; p_seg=0; p_why="nothing answered"; rm -f "$TMP/dl.bad"; }   # 候选都试过了：清掉失败记录，下一轮重新来过   # 都测不通：分段数未知（0），交给真正的下载去报错
    vlog "source: $p_best ($p_why, $p_bs B/s, $p_seg segments)"
    # 记下选了哪个源（第几个候选），小文件（增量更新的部件）在 10 分钟内直接用它，不再一个个测
    p_i=0; for p_u in $(vd_cands "$p_o"); do p_i=$((p_i + 1)); [ "$p_u" = "$p_best" ] && break; done
    echo "$(vp_now) $p_i" > "$TMP/dl.pick" 2>/dev/null || true
    echo "$p_best $p_seg"
}
vdm_sh_ok() { sh -n "$1" 2>/dev/null; }
# vdm_get 主站地址 输出文件 [检查函数]：选源（vd_pick）后按“选中的 → 其余镜像 → 主站”的顺序下，每个源最多 2 次、接着已下好的部分续传（-C -）；
# 完整、非空、检查通过才算成功；某个源失败就记一行 dlfail（域名 / curl 退出码 / 用时，没有路径和用户信息）并换下一个。全部失败时不留半截文件。
vdm_get() {
    g_u=$1; g_o=$2; g_ck=${3:-}; g_first=$(vd_pick "$g_u" | cut -d' ' -f1)
    for g_c in $( { echo "$g_first"; vd_cands "$g_u"; } | awk '!s[$0]++'); do
        g_a=0
        while [ $g_a -lt 2 ]; do
            g_a=$((g_a + 1)); g_t0=$(date +%s); g_rc=0
            curl_do -fsSL --connect-timeout 10 --max-time 120 --speed-limit 2048 --speed-time 20 -C - -o "$g_o" "$g_c" 2>/dev/null || g_rc=$?
            if [ "$g_rc" = 0 ] && [ -s "$g_o" ] && { [ -z "$g_ck" ] || "$g_ck" "$g_o"; }; then
                [ "$g_c" = "$g_u" ] || vlog "$VDM_WHAT from the mirror $(vd_host "$g_c")"; return 0
            fi
            [ "$g_rc" != 0 ] || g_rc=22   # curl 说成功了但内容不对（不完整 / 不是脚本）：算失败，丢掉重来
            vlog "dlfail mirror=$(vd_host "$g_c") curl=$g_rc elapsed=$(( $(date +%s) - g_t0 ))s ($VDM_WHAT)"
            case "$g_rc" in 18|28|100|102|56|7|35|52|55) ;; 33) rm -f "$g_o" ;; 22) [ -s "$g_o" ] && rm -f "$g_o" || { rm -f "$g_o"; break; } ;; *) rm -f "$g_o"; break ;; esac   # 断线 / 超时 / 连不上：留着已下的部分接着下；416 清掉重来；其余的换源
            sleep 2
        done
        vd_bad "$(vd_host "$g_c")"
    done
    rm -f "$g_o"; return 1
}
# END vd_mirrors
VDM_WHAT=bootstrap.sh
vd_mirrors_load ""
ok=0; rc=1; rm -f "$BSF"
vdm_get "$BS_URL?t=$(date +%s)" "$BSF" vdm_sh_ok && ok=1
[ "$ok" = 1 ] || rc=1
if [ "$ok" = 1 ]; then
    VD_INSTALLER="$0" sh "$BSF"; rc=$?; rm -f "$BSF"; echo "update: bootstrap rc=$rc" >> "$LOG" 2>/dev/null
    [ "$rc" = 0 ] && eips 1 2 "VeraDroid: update finished                        " >/dev/null 2>&1 \
        || { eips 1 2 "VeraDroid: update failed (code $rc)               " >/dev/null 2>&1; eips 1 4 "log: veradroid/logs/install.log" >/dev/null 2>&1; sleep 10; }
else
    rm -f "$BSF"; echo "update: download of bootstrap.sh failed or truncated (rc $rc)" >> "$LOG" 2>/dev/null
    eips 1 2 "VeraDroid: cannot reach the server (rc $rc)       " >/dev/null 2>&1
    eips 1 4 "Check Wi-Fi, or tap VeraDroid.sh for details." >/dev/null 2>&1; sleep 10
fi
exit 0
}
