#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# VeraDroid Mainline Unified Kindle Manager (BusyBox ash / POSIX sh compatible)
# Supports CLI flags, TTY interactive menu, and KUAL menu integration.
PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH; export PATH
set -u

MANAGER_VER="1.0.0"
VD_TOP="${VD_TOP:-/mnt/base-us}"
VD_US="${VD_US:-/mnt/us}"
VD_DIR="${VD_DIR:-$VD_TOP/veradroid}"
VD_SYS="${VD_SYS:-$VD_TOP/system/veradroid}"
VD_WORK="${VD_WORK:-/dev/shm/veradroid}"
VD_MINI_DIR="${VD_MINI_DIR:-$VD_TOP/veradroid-mini}"
VD_MINI_SYS="${VD_MINI_SYS:-$VD_TOP/system/veradroid-mini}"
VD_SYS_IMG="${VD_SYS_IMG:-$VD_TOP/veradroid-sys.img}"
VD_SWAP_FILE="${VD_SWAP_FILE:-$VD_TOP/veradroid-swap}"
VD_REPORT="${VD_REPORT:-$VD_US/veradroid-diag-report.txt}"
VD_BASE="${VD_BASE:-https://veradroid.wenjin.jp}"
VD_MIRROR="${VD_MIRROR:-https://dl.wenjin.jp}"
VD_DIAG_URL="${VD_DIAG_URL:-https://veradroid.wenjin.jp/api/diag/upload}"
VD_DRY_RUN="${VD_DRY_RUN:-${DRY_RUN:-0}}"
VD_YES="${VD_YES:-0}"
VD_FORCE="${VD_FORCE:-0}"
VD_CLEAN_MINI="${VD_CLEAN_MINI:-0}"
VD_RESIZE_MB="${VD_RESIZE_MB:-0}"
VD_NO_EIPS="${VD_NO_EIPS:-0}"
VD_CURL="${VD_CURL:-curl}"

EIPS_ROW=2
CURL_OPTS="-4 --http1.1"

# ---- Network overrides (network.conf) ----
# 诊断上传只发匿名 ID：保留前 6 位（机型代码，用来认机型），其余换成加盐哈希。以前直接发完整序列号（2026-12-07 审计）
vd_diag_anon_id() {
    _va_r=$1
    case "$_va_r" in ''|unknown|mini-unknown) printf '%s\n' "$_va_r"; return 0 ;; esac
    [ "${#_va_r}" -le 8 ] && { printf '%s\n' "$_va_r"; return 0; }
    _va_h=$(printf 'veradroid-diag:%s' "$_va_r" | sha256sum 2>/dev/null | cut -c1-10)
    [ -n "$_va_h" ] || _va_h=$(printf 'veradroid-diag:%s' "$_va_r" | md5sum 2>/dev/null | cut -c1-10)
    [ -n "$_va_h" ] || _va_h=x
    printf '%s%s\n' "$(printf '%s' "$_va_r" | cut -c1-6)" "$_va_h"
}
load_network_conf() {
    _nc="$VD_DIR/network.conf"
    [ -f "$_nc" ] && [ ! -L "$_nc" ] || return 0
    while IFS='=' read -r _k _v || [ -n "$_k" ]; do
        _k=$(printf '%s' "$_k" | tr -d '\r' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
        _v=$(printf '%s' "$_v" | tr -d '\r' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
        case "$_k" in ''|'#'*) continue ;; esac
        _k=${_k#export }
        case "$_v" in \"*\") _v=${_v#\"}; _v=${_v%\"} ;; \'*\') _v=${_v#\'}; _v=${_v%\'} ;; esac
        case "$_v" in *[\;\|\&\$\`\(\)\<\>\\\"\'\ ]*) continue ;; esac
        case "$_k" in
            VD_PROXY)  [ -n "$_v" ] && CURL_OPTS="$CURL_OPTS -x $_v" ;;
            VD_IP)     [ -n "$_v" ] && CURL_OPTS="$CURL_OPTS --resolve veradroid.wenjin.jp:443:$_v --resolve veradroid.wenjin.jp:80:$_v" ;;
            VD_DNS)    [ -n "$_v" ] && CURL_OPTS="$CURL_OPTS --dns-servers $_v" ;;
            VD_MIRROR) [ -n "$_v" ] && VD_MIRROR="$_v" ;;
            VD_BASE)   case "$_v" in http://*|https://*) VD_BASE="$_v" ;; esac ;;
        esac
    done < "$_nc"
}
load_network_conf

# ---- E-ink + TTY UI helpers ----
# 2026-12-08：屏幕输出改用 FBInk + Kindle 自带中文字体（同 Mini 管理工具）。以前只用 eips：没有中文字形、中文全被删掉，
# 每行一个 eips 行号、写到第 34 行就一直压在最后一行。现在：按屏宽算字号的中文大字、写满一屏自动翻页、每个操作结束在底部给出
# 「完成 / 出错 + 下一步」。没有 FBInk 或中文字体时退回 eips（只显示英文部分）。在终端（SSH）里运行时不画屏幕。
UI_FB=; UI_FONT=; UI_W=0; UI_H=0; UI_PX=30; UI_LH=45; UI_M=40; UI_Y=0; UI_STARTED=0; UI_TITLE=
has_eips() {
    [ "$VD_NO_EIPS" != 1 ] && [ -x /usr/sbin/eips ]
}
ui_screen() { [ "$VD_NO_EIPS" != 1 ] && [ ! -t 1 ]; }
ui_init() {
    [ "$UI_STARTED" = 1 ] && return 0
    UI_STARTED=1
    ui_screen || return 0
    # /mnt/base-us、/mnt/us 在 Kindle 上是 noexec 挂载：[ -x ] 照样成立，真跑却是 Permission denied（模拟器实测）。
    # 先试原地跑，跑不起来就拷到 /var/tmp（tmpfs，可执行；同 xjb 的做法）再试。
    for _c in "$VD_DIR/bin/fbink" /var/local/kmc/bin/fbink /var/local/kmc/kindlehf/bin/fbink /var/local/kmc/kindlepw2/bin/fbink /mnt/us/libkh/bin/fbink /mnt/us/koreader/fbink "$(command -v fbink 2>/dev/null || true)"; do
        [ -n "$_c" ] && [ -f "$_c" ] || continue
        if "$_c" -e >/dev/null 2>&1; then UI_FB=$_c; break; fi
        cp -f "$_c" /var/tmp/vd-mgr-fbink 2>/dev/null && chmod 755 /var/tmp/vd-mgr-fbink 2>/dev/null \
            && /var/tmp/vd-mgr-fbink -e >/dev/null 2>&1 && { UI_FB=/var/tmp/vd-mgr-fbink; break; }
    done
    for _f in /usr/java/lib/fonts/STHeitiMedium.ttf /usr/java/lib/fonts/STSongMedium.ttf /usr/java/lib/fonts/MYingHeiSMedium.ttf /usr/java/lib/fonts/MHeiM18030_E.ttf /usr/java/lib/fonts/MYingHei_18030_C-Medium.ttf; do
        [ -f "$_f" ] && { UI_FONT=$_f; break; }
    done
    if [ -n "$UI_FB" ] && [ -n "$UI_FONT" ]; then
        _st=$("$UI_FB" -e 2>/dev/null | tr ',;' '\n\n')
        UI_W=$(printf '%s\n' "$_st" | sed -n 's/.*viewWidth=\([0-9]*\).*/\1/p' | head -1)
        UI_H=$(printf '%s\n' "$_st" | sed -n 's/.*viewHeight=\([0-9]*\).*/\1/p' | head -1)
        case "$UI_W:$UI_H" in [0-9]*:[0-9]*) ;; *) UI_W=1072; UI_H=1448 ;; esac
        UI_PX=$((UI_W / 34)); [ "$UI_PX" -lt 24 ] && UI_PX=24; [ "$UI_PX" -gt 52 ] && UI_PX=52
        UI_LH=$((UI_PX * 3 / 2)); UI_M=$((UI_W / 28))
        sleep 1   # KUAL 关掉菜单、Kindle 重画主页要一点时间：先等它画完，否则会盖掉我们的字
    else
        UI_FB=
    fi
}
ui_draw() { # text px
    _t=$1; case "$_t" in -*) _t=" $_t" ;; esac
    "$UI_FB" -q -t regular="$UI_FONT",px="$2",top="$UI_Y",left="$UI_M",right="$UI_M" "$_t" >/dev/null 2>&1 || true
}
ui_clear() {
    EIPS_ROW=2
    ui_init
    if [ -n "$UI_FB" ]; then
        "$UI_FB" -q -c -f >/dev/null 2>&1 || true
        UI_Y=$((UI_LH))
    elif ui_screen && has_eips; then
        /usr/sbin/eips -c >/dev/null 2>&1 || true
    fi
}
ui_line() {
    printf '%s\n' "$1"
    ui_init
    if [ -n "$UI_FB" ]; then
        case "$1" in ====*|----*) return 0 ;; esac          # 终端用的分隔线，屏幕上不画
        if [ -z "$1" ]; then UI_Y=$((UI_Y + UI_LH / 2)); return 0; fi
        if [ $((UI_Y + UI_LH * 3)) -gt "$UI_H" ]; then      # 写满一屏：清屏，带着标题接着写
            "$UI_FB" -q -c >/dev/null 2>&1 || true
            UI_Y=$((UI_LH))
            [ -n "$UI_TITLE" ] && { ui_draw "$UI_TITLE（续）" "$UI_PX"; UI_Y=$((UI_Y + UI_LH * 3 / 2)); }
        fi
        ui_draw "$1" "$UI_PX"
        UI_Y=$((UI_Y + UI_LH))
    elif ui_screen && has_eips; then
        _ascii=$(printf '%s' "$1" | tr -cd '\040-\176' | cut -c1-48)
        if [ -n "$_ascii" ]; then
            /usr/sbin/eips 1 "$EIPS_ROW" "$_ascii" >/dev/null 2>&1 || true
        fi
        EIPS_ROW=$((EIPS_ROW + 1))
        if [ "$EIPS_ROW" -gt 34 ]; then EIPS_ROW=2; /usr/sbin/eips -c >/dev/null 2>&1 || true; fi
    fi
    return 0
}

ui_banner() {
    ui_clear
    UI_TITLE=$(printf '%s' "$1" | sed 's/^[0-9][0-9]*\. *//')   # 终端数字菜单的编号（"3. "），屏幕上不要
    if [ -n "$UI_FB" ]; then
        printf '%s\n' "================================================" "  VeraDroid 完整版管理工具 v$MANAGER_VER" "  $1" "================================================"
        ui_draw "VeraDroid 完整版管理工具" $((UI_PX * 4 / 3)); UI_Y=$((UI_Y + UI_LH * 3 / 2))
        ui_draw "$UI_TITLE" "$UI_PX"; UI_Y=$((UI_Y + UI_LH * 2))
        return 0
    fi
    ui_line "================================================"
    ui_line "  VeraDroid Manager v$MANAGER_VER / 完整版管理工具"
    ui_line "  $1"
    ui_line "================================================"
}
# 每个操作结束：屏幕底部写清楚结果和下一步（KUAL / 书库里运行时；终端里不画）
ui_finish() {
    _rc=$1
    [ "$UI_STARTED" = 1 ] || return 0
    if [ -n "$UI_FB" ]; then
        # 长操作期间 Kindle 主页可能重画过，盖掉顶部标题：结束时补画一次
        [ -n "$UI_TITLE" ] && { UI_Y=$((UI_LH)); ui_draw "VeraDroid 完整版管理工具" $((UI_PX * 4 / 3)); UI_Y=$((UI_Y + UI_LH * 3 / 2)); ui_draw "$UI_TITLE" "$UI_PX"; }   # 和 ui_banner 画的一模一样
        UI_Y=$((UI_H - UI_LH * 3))
        if [ "$_rc" = 0 ]; then ui_draw "【完成】按主页键返回 Kindle" "$UI_PX"
        else ui_draw "【出错】错误码 $_rc：请在 KUAL 里点「上传诊断日志」，把编号发给我们" "$UI_PX"; fi
    elif ui_screen && has_eips; then
        if [ "$_rc" = 0 ]; then /usr/sbin/eips 1 36 "Done. Press Home to return." >/dev/null 2>&1 || true
        else /usr/sbin/eips 1 36 "Error $_rc: KUAL -> Upload Log, send us the ID" >/dev/null 2>&1 || true; fi
    fi
    return 0
}

# ---- Curl with mirror-first & TLS -k fallback ----
curl_fetch() { # $1=url $2=out_file (or "-" for stdout)
    _url="$1"; _out="$2"; _insec=""; _rc=0
    for _try in 1 2; do
        _rc=0
        if [ "$_out" = "-" ]; then
            "$VD_CURL" $CURL_OPTS $_insec -fsSL --connect-timeout 15 --max-time 60 "$_url" && return 0 || _rc=$?
        else
            "$VD_CURL" $CURL_OPTS $_insec -fsSL --connect-timeout 15 --max-time 300 -C - -o "$_out" "$_url" && return 0 || _rc=$?
        fi
        if { [ "$_rc" = 60 ] || [ "$_rc" = 77 ]; } && [ -z "$_insec" ]; then
            _insec="-k"
            continue
        fi
        [ "$_try" -lt 2 ] && sleep 2
    done
    return "${_rc:-1}"
}

curl_mirror_fetch() { # $1=rel_path (e.g. /bootstrap.json) $2=out_file
    _rel="$1"; _out="$2"
    if [ -n "$VD_MIRROR" ]; then
        curl_fetch "${VD_MIRROR%/}$_rel" "$_out" 2>/dev/null && return 0
    fi
    curl_fetch "${VD_BASE%/}$_rel" "$_out"
}

sha256_file() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" 2>/dev/null | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" 2>/dev/null | awk '{print $1}'
    else
        echo ""
    fi
}

json_str() { # $1=json_text $2=key
    printf '%s' "$1" | sed -n "s/.*\"$2\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" | head -1
}

# ---- Device / Kernel / Family detection ----
detect_family() {
    _kr=$(uname -r 2>/dev/null || echo unknown)
    case "$_kr" in
        3.*|4.1.*) echo "legacy" ;;
        4.9.*)     echo "k49" ;;
        5.*|6.*)   echo "pw6" ;;
        *)
            if [ -r "$VD_SYS/family" ]; then
                tr -cd 'a-z0-9' < "$VD_SYS/family"
            else
                echo "pw6"
            fi ;;
    esac
}

detect_model() {
    if [ -r "$VD_SYS/model" ]; then
        _m=$(tr -cd 'A-Za-z0-9_.-' < "$VD_SYS/model" | cut -c1-32)
        [ -n "$_m" ] && { echo "$_m"; return 0; }
    fi
    _sn=""
    [ -r /proc/usid ] && _sn=$(tr -cd 'A-Za-z0-9' < /proc/usid 2>/dev/null || true)
    [ -z "$_sn" ] && command -v idme >/dev/null 2>&1 && _sn=$(idme -g serial 2>/dev/null | tr -cd 'A-Za-z0-9' || true)
    _u6=$(printf '%s' "$_sn" | cut -c1-6)
    _sn3=$(printf '%s' "$_sn" | cut -c4-6)
    case "$_sn3" in
        33W|33X) echo "pw6"; return 0 ;;
        5R0|5R1|5R2|5R3|5R4|5R5|65N|65P|65Q) echo "pw7"; return 0 ;;
        6HQ|6HR|6HN|6HP|5W6|5W5|56T|56S|56U|56V) echo "kt7"; return 0 ;;
        4PG|4PE|4PL|4F8|4FA|454) echo "ks3"; return 0 ;;
        4VX|4PF|4PH|4F9|4FB|46P) echo "ksc"; return 0 ;;
        27J|2BL|263|227|2BM|23L|23M|270) echo "ks"; return 0 ;;
        3V0|3V1|3X5|3UV|3X4|3X3|41E|410|3XE) echo "ks2"; return 0 ;;
    esac
    case "$_u6" in
        G000P1|G000S1|G000SA|G000S2) echo "oa2"; return 0 ;;
        G000PP) echo "pw4"; return 0 ;;
        G000WL|G000WM) echo "ko3"; return 0 ;;
        G090G1|G090LK|G090KB) echo "pw3"; return 0 ;;
        G000K9) echo "kt3"; return 0 ;;
        G0910L) echo "kt4"; return 0 ;;
        G0B0GC) echo "oa1"; return 0 ;;
        B01309) echo "kv"; return 0 ;;
        B05A22|901700) echo "pw2"; return 0 ;;
        90C606) echo "kt2"; return 0 ;;
        G001PX|G001LG) echo "pw5"; return 0 ;;
        G6G3KM) echo "kt6"; return 0 ;;
    esac
    _res=$(cat /sys/class/graphics/fb0/virtual_size 2>/dev/null || true)
    _bpp=$(cat /sys/class/graphics/fb0/bits_per_pixel 2>/dev/null || true)
    case "$(uname -r 2>/dev/null)" in
        3.*)
            case "$(cut -c1-3 /proc/board_id 2>/dev/null || true)" in
                027|02A|02E|02F) echo "pw2"; return 0 ;;
                01A|01B|025|026|047|048) echo "kv"; return 0 ;;
                051|052|053|054|055|056) echo "kt2"; return 0 ;;
                091|092|093|094|095|096) echo "kt3"; return 0 ;;
                067|068|13G) echo "pw3"; return 0 ;;
                078|079|07F) echo "oa1"; return 0 ;;
            esac ;;
        4.9.*)
            case "${_res%%,*}" in
                1236|1248) echo "pw5"; return 0 ;;
                1860|1872|2480) echo "ks"; return 0 ;;
                1072) case "$(stat -f -c %T /mnt/base-us 2>/dev/null || true)" in vfat|msdos) echo "kt5"; return 0 ;; *) echo "kt6"; return 0 ;; esac ;;
            esac ;;
        5.*|6.*)
            if [ "$_bpp" = 32 ]; then echo "cs"; return 0; fi
            case "${_res%%,*}" in
                1272) echo "pw6"; return 0 ;;
                1072|1088) echo "kt7"; return 0 ;;
                *) echo "pw7"; return 0 ;;
            esac ;;
    esac
    echo "unknown"
}

masked_serial() {
    _s=""
    [ -r /proc/usid ] && _s=$(tr -cd 'A-Za-z0-9' < /proc/usid | cut -c1-20)
    [ -z "$_s" ] && [ -r "$VD_SYS/device-id" ] && _s=$(tr -cd 'A-Za-z0-9' < "$VD_SYS/device-id" | cut -c1-20)
    if [ -n "$_s" ]; then
        _tail=$(printf '%s' "$_s" | awk '{n=length($0); print (n>4 ? substr($0,n-3,4) : $0)}')
        echo "****${_tail}"
    else
        echo "unknown"
    fi
}

firmware_ver() {
    if [ -r /etc/prettyversion.txt ]; then
        head -n 1 /etc/prettyversion.txt 2>/dev/null | tr -d '\r' | sed 's/ *(~~otaVersion~~)//'
    elif [ -r /etc/version.txt ]; then
        head -n 1 /etc/version.txt 2>/dev/null | tr -d '\r'
    else
        echo "unknown"
    fi
}

bootstrap_json_path() {
    case "$(detect_family)" in
        legacy) echo "/bootstrap-legacy.json" ;;
        k49)    echo "/bootstrap-k49.json" ;;
        *)      echo "/bootstrap.json" ;;
    esac
}

bootstrap_script_path() {
    case "$(detect_family)" in
        legacy) echo "/bootstrap-legacy.sh" ;;
        k49)    echo "/bootstrap-k49.sh" ;;
        *)      echo "/bootstrap.sh" ;;
    esac
}

local_version() {
    # 系统镜像只在 Android 运行时挂着：停着时 $VD_SYS/version 看不到，以前就显示“未安装”。安装器在 $VD_DIR/version 也写了一份
    if [ -r "$VD_SYS/version" ]; then
        tr -cd 'A-Za-z0-9._-' < "$VD_SYS/version" | cut -c1-32
    elif [ -r "$VD_DIR/version" ]; then
        tr -cd 'A-Za-z0-9._-' < "$VD_DIR/version" | cut -c1-32
    else
        echo "not installed / 未安装"
    fi
}

mini_coexists() {
    [ -d "$VD_MINI_DIR" ] || [ -d "$VD_MINI_SYS" ] || [ -f "$VD_TOP/veradroid-mini-sys.img" ]
}

stop_container_if_running() {
    if [ -x "$VD_DIR/boot/stop.sh" ]; then
        ui_line "[INFO] 停止运行中的 VeraDroid 容器..."
        [ "$VD_DRY_RUN" = 1 ] || sh "$VD_DIR/boot/stop.sh" >/dev/null 2>&1 || true
    fi
}

release_nested_loops() {
    if [ "$VD_DRY_RUN" = 1 ]; then
        ui_line "[DRY-RUN] 将释放嵌套 loop 设备、swap 与挂载点"
        return 0
    fi
    # Swap off any veradroid swap files
    if [ -r /proc/swaps ]; then
        # 只认完整版自己的（/veradroid/ 也会匹配到 veradroid-mini 的：会把正在运行的 Mini 一起拆掉；2026-12-07 审计）
        awk 'NR>1 && ($1 ~ /veradroid/) && ($1 !~ /veradroid-mini/) {print $1}' /proc/swaps 2>/dev/null | while IFS= read -r _sw; do
            swapoff "$_sw" 2>/dev/null || true
        done
    fi
    # Unmount anything mounted under $VD_SYS or $VD_DIR
    if [ -r /proc/mounts ]; then
        # 整段路径匹配（自己或子目录）：以前 "^"s 前缀匹配，/mnt/base-us/system/veradroid 会匹配到 .../veradroid-mini
        awk -v s="$VD_SYS" -v d="$VD_DIR" '$2 == s || $2 == d || index($2, s "/") == 1 || index($2, d "/") == 1 {print $2}' /proc/mounts 2>/dev/null | sort -r | while IFS= read -r _mp; do
            umount "$_mp" 2>/dev/null || umount -l "$_mp" 2>/dev/null || true
        done
    fi
    # Detach loop devices backing veradroid images
    if command -v losetup >/dev/null 2>&1; then
        losetup -a 2>/dev/null | awk -F: '/veradroid/ && !/veradroid-mini/ {print $1}' | while IFS= read -r _lp; do
            losetup -d "$_lp" 2>/dev/null || true
        done
    fi
}

# 清理共存的 Mini：优先用 Mini 自己的卸载器（先停 Mini、把书备份出来）；没有卸载器时至少先停掉、卸载挂载再删。
# 以前直接 rm -rf：Mini 正在运行时删进容器的 bind mount，Mini 里的书不备份就没了（2026-12-07 审计）
mini_purge() {
    if [ -f "$VD_MINI_DIR/boot/uninstall.sh" ]; then
        cp -f "$VD_MINI_DIR/boot/uninstall.sh" /tmp/vd-mini-uninstall.$$.sh 2>/dev/null \
            && sh /tmp/vd-mini-uninstall.$$.sh >/dev/null 2>&1; rm -f /tmp/vd-mini-uninstall.$$.sh
    else
        [ -f "$VD_MINI_DIR/boot/stop.sh" ] && VD="$VD_MINI_DIR" sh "$VD_MINI_DIR/boot/stop.sh" >/dev/null 2>&1
        awk -v s="$VD_MINI_SYS" '$2 == s || index($2, s "/") == 1 {print $2}' /proc/mounts 2>/dev/null | sort -r | while IFS= read -r _mp; do
            umount "$_mp" 2>/dev/null || umount -l "$_mp" 2>/dev/null || true
        done
        grep -q " $VD_MINI_SYS " /proc/mounts 2>/dev/null && { ui_line "[ERR] Mini 系统盘还挂着，未删除（请先在 Mini 里返回 Kindle）"; return 1; }
        rm -rf "$VD_MINI_DIR" "$VD_MINI_SYS" "$VD_TOP/veradroid-mini-sys.img" 2>/dev/null || true
    fi
    rm -rf "$VD_US/extensions/VeraDroidMini" 2>/dev/null || true
}

restore_kindle_state() {
    if [ "$VD_DRY_RUN" = 1 ]; then
        ui_line "[DRY-RUN] 将恢复 preventScreenSaver=0、Wi-Fi 与 Kindle framework"
        return 0
    fi
    if command -v lipc-set-prop >/dev/null 2>&1; then
        lipc-set-prop -i com.lab126.powerd preventScreenSaver 0 2>/dev/null || \
            lipc-set-prop com.lab126.powerd preventScreenSaver 0 2>/dev/null || true
        if [ ! -f "$VD_WORK/wifi.useroff" ]; then
            lipc-set-prop -i com.lab126.wifid enable 1 2>/dev/null || true
            lipc-set-prop -i com.lab126.cmd wirelessEnable 1 2>/dev/null || true
        fi
    fi
    rm -f "$VD_WORK/wifi.sleepoff" 2>/dev/null || true
    if command -v initctl >/dev/null 2>&1; then
        initctl status framework 2>/dev/null | grep -q "stop/" && initctl start framework >/dev/null 2>&1 || true
    fi
}

# ---- Module 1: install (preserve data.img & settings) ----
cmd_install() {
    ui_banner "1. 安装 VeraDroid 完整版（保留用户数据）"
    _fam=$(detect_family)
    _mod=$(detect_model)
    _kr=$(uname -r 2>/dev/null || echo unknown)
    ui_line "机型: $_mod | 架构家族: $_fam | 内核: $_kr"
    ui_line "固件: $(firmware_ver)"

    # Check binder
    if [ -e /dev/binder ] || [ -e /dev/vndbinder ]; then
        ui_line "[OK] 检测到原生 /dev/binder"
    elif [ -d "$VD_DIR/kmod/$_kr" ]; then
        ui_line "[OK] 检测到内核模块目录 kmod/$_kr"
    else
        ui_line "[WARN] 未检测到 /dev/binder（安装器将自动拉取匹配 binder.ko）"
    fi

    # Check free space (need >= 600 MB)
    _avail_kb=$(df -k "$VD_TOP" 2>/dev/null | awk 'NR==2{print $4}')
    _avail_mb=$(( ${_avail_kb:-0} / 1024 ))
    ui_line "可用空间 ($VD_TOP): ${_avail_mb} MB"
    if [ "$_avail_mb" -gt 0 ] && [ "$_avail_mb" -lt 600 ]; then
        ui_line "[ERR] 空间不足（需要至少 600 MB，当前 ${_avail_mb} MB）"
        return 1
    fi

    # Coexistence warning
    if mini_coexists; then
        ui_line "[WARN] 检测到 VeraDroid Mini 共存（${VD_MINI_DIR}）"
        ui_line "       建议同时仅保留一个版本以避免双份镜像占满存储。"
    fi

    if [ -f "$VD_SYS/settings.conf" ]; then
        ui_line "[OK] 检测到已有配置，安装过程将保留 data.img 与 settings.conf"
    fi

    _bs=$(bootstrap_script_path)
    if [ "$VD_DRY_RUN" = 1 ]; then
        ui_line "[DRY-RUN] 将拉取并执行 ${_bs}（保留用户 data.img 与 settings.conf）"
        return 0
    fi

    _tmp="/tmp/vd-bootstrap.$$.sh"
    ui_line "正在下载安装脚本 ${_bs}（优先国内镜像）..."
    if ! curl_mirror_fetch "$_bs" "$_tmp"; then
        rm -f "$_tmp"
        ui_line "[ERR] 下载 $_bs 失败，请检查 Wi-Fi 或网络配置"
        return 1
    fi
    sh -n "$_tmp" || { rm -f "$_tmp"; ui_line "[ERR] 安装脚本语法校验失败"; return 1; }
    ui_line "开始执行安装..."
    sh "$_tmp"
    _rc=$?
    rm -f "$_tmp"
    return "$_rc"
}

# ---- Module 2: clean-install ----
cmd_clean_install() {
    ui_banner "2. 完整重装 VeraDroid（清空旧镜像）"
    stop_container_if_running
    release_nested_loops

    if mini_coexists; then
        if [ "$VD_CLEAN_MINI" = 1 ]; then
            ui_line "[INFO] 清理共存的 VeraDroid Mini 残留..."
            if [ "$VD_DRY_RUN" = 1 ]; then
                ui_line "[DRY-RUN] rm -rf $VD_MINI_DIR $VD_MINI_SYS $VD_TOP/veradroid-mini-sys.img"
            else
                mini_purge
            fi
        else
            ui_line "[提示] 这台 Kindle 也装了 Mini，这次没有动它（终端里加 --clean-mini 才会一并清理）"
        fi
    fi

    if [ "$VD_DRY_RUN" = 1 ]; then
        ui_line "[DRY-RUN] 将清理 ${VD_SYS_IMG}、${VD_SWAP_FILE}、$VD_SYS 及旧程序目录后执行全新安装"
    else
        ui_line "[INFO] 清理旧系统镜像与状态..."
        rm -f "$VD_SYS_IMG" "$VD_SWAP_FILE" 2>/dev/null || true
        rm -rf "$VD_SYS" "$VD_WORK" 2>/dev/null || true
    fi
    cmd_install
}

# ---- Module 3: check-update (strictly read-only) ----
cmd_check_update() {
    ui_banner "3. 检查在线更新（只读）"
    _fam=$(detect_family)
    _loc=$(local_version)
    _jpath=$(bootstrap_json_path)
    ui_line "架构家族: $_fam | 本地版本: $_loc"

    _json=$(curl_mirror_fetch "$_jpath" "-" 2>/dev/null || true)
    if [ -z "$_json" ]; then
        ui_line "[ERR] 无法获取在线版本清单 ($_jpath)：请确认 Kindle 已连上 Wi-Fi，再试一次"
        return 1
    fi
    _ver=$(json_str "$_json" "version")
    _sha=$(json_str "$_json" "sha256")
    _url=$(json_str "$_json" "url")
    ui_line "在线版本: ${_ver:-unknown}"
    ui_line "SHA256  : $(printf '%s' "${_sha:-unknown}" | cut -c1-16)..."
    ui_line "下载地址: ${_url:-unknown}"

    if [ "$_loc" = "$_ver" ]; then
        ui_line "[OK] 当前已是最新版本 ($_loc)"
    else
        ui_line "[有新版本] ${_loc} -> ${_ver}：在 KUAL 里点「在线更新」即可升级"
    fi

    _cl=$(curl_mirror_fetch "/static/changelog.json" "-" 2>/dev/null || true)
    if [ -n "$_cl" ]; then
        _note=$(printf '%s' "$_cl" | sed -n 's/.*"title"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -3)
        if [ -n "$_note" ]; then
            ui_line "--- 最近更新摘要 ---"
            printf '%s\n' "$_note" | while IFS= read -r _ln; do ui_line "  * $_ln"; done
        fi
    fi
    return 0
}

# ---- Module 4: update (online OTA, preserve settings) ----
cmd_update() {
    ui_banner "4. 在线更新 VeraDroid（保留设置）"
    _fam=$(detect_family)
    _loc=$(local_version)
    _jpath=$(bootstrap_json_path)
    _json=$(curl_mirror_fetch "$_jpath" "-" 2>/dev/null || true)
    if [ -z "$_json" ]; then
        ui_line "[ERR] 无法获取在线版本清单 ($_jpath)：请确认 Kindle 已连上 Wi-Fi，再试一次"
        return 1
    fi
    _ver=$(json_str "$_json" "version")
    _sha=$(json_str "$_json" "sha256")
    _url=$(json_str "$_json" "url")
    if [ -z "$_ver" ] || [ -z "$_url" ]; then
        ui_line "[ERR] 版本清单格式异常"
        return 1
    fi
    ui_line "本地版本: $_loc -> 在线版本: $_ver"
    if [ "$_loc" = "$_ver" ] && [ "$VD_FORCE" != 1 ]; then
        ui_line "[已是最新] 不需要更新"
        return 0
    fi

    if [ "$VD_DRY_RUN" = 1 ]; then
        ui_line "[DRY-RUN] 将通过国内镜像优先下载 ${_url}，校验 SHA256=${_sha} 并保留设置升级"
        return 0
    fi

    # Backup user settings before updating
    _bak="$VD_DIR/backup"
    mkdir -p "$_bak" "$VD_DIR/state" 2>/dev/null || true
    for _sf in settings.conf settings.app network.conf; do
        [ -f "$VD_SYS/$_sf" ] && cp -f "$VD_SYS/$_sf" "$_bak/${_sf}.pre-ota" 2>/dev/null || true
    done

    # Download bundle (mirror-first) and verify SHA256
    _rel="/${_url#*://*/}"
    _pkg="$VD_DIR/state/ota-${_ver}.tar.gz"
    ui_line "正在下载更新包 ($_ver)..."
    if ! curl_mirror_fetch "$_rel" "$_pkg"; then
        ui_line "[ERR] 更新包下载失败"
        return 1
    fi
    if [ -n "$_sha" ]; then
        _got=$(sha256_file "$_pkg")
        if [ "$_got" != "$_sha" ]; then
            rm -f "$_pkg"
            ui_line "[ERR] SHA256 校验失败! 期望=$_sha 实际=$_got"
            return 1
        fi
        ui_line "[OK] SHA256 校验通过 ($(printf '%s' "$_got" | cut -c1-12)...)"
    fi

    stop_container_if_running
    release_nested_loops
    _applied=0
    if [ -x "$VD_DIR/boot/lib/auto-update.sh" ]; then
        ui_line "[INFO] 使用内置安全更新器应用已校验的本地更新包..."
        if VD_LOCAL_PKG="$_pkg" sh "$VD_DIR/boot/lib/auto-update.sh" apply "$_pkg"; then
            _applied=1
        else
            ui_line "[WARN] 内置更新器失败，直接解包应用已校验的本地更新包（无需重复下载）..."
        fi
    fi
    if [ "$_applied" != 1 ]; then
        _ustg="$VD_DIR/state/ota-stage.$$"
        rm -rf "$_ustg" 2>/dev/null || true
        mkdir -p "$_ustg" "$VD_DIR" 2>/dev/null || true
        if tar -xzf "$_pkg" -C "$_ustg" 2>/dev/null; then
            _src="$_ustg"
            [ -d "$_ustg/veradroid" ] && _src="$_ustg/veradroid"
            for _sub in boot bin models; do
                if [ -d "$_src/$_sub" ]; then
                    rm -rf "$VD_DIR/${_sub}.old" 2>/dev/null || true
                    [ -d "$VD_DIR/$_sub" ] && mv "$VD_DIR/$_sub" "$VD_DIR/${_sub}.old" 2>/dev/null || true
                    if cp -r "$_src/$_sub" "$VD_DIR/$_sub" 2>/dev/null; then
                        rm -rf "$VD_DIR/${_sub}.old" 2>/dev/null || true
                    else
                        rm -rf "$VD_DIR/$_sub" 2>/dev/null || true
                        [ -d "$VD_DIR/${_sub}.old" ] && mv "$VD_DIR/${_sub}.old" "$VD_DIR/$_sub" 2>/dev/null || true
                    fi
                fi
            done
            chmod 755 "$VD_DIR/boot/"*.sh "$VD_DIR/bin/"* 2>/dev/null || true
            [ -n "$_ver" ] && printf '%s\n' "$_ver" > "$VD_DIR/version" 2>/dev/null || true
            rm -rf "$_ustg" 2>/dev/null || true
            _applied=1
        else
            rm -rf "$_ustg" 2>/dev/null || true
            ui_line "[ERR] 解包本地更新包失败，回退至 bootstrap 覆盖安装..."
            VD_LOCAL_PKG="$_pkg" cmd_install
        fi
    fi
    # Restore settings if overwritten
    for _sf in settings.conf settings.app network.conf; do
        if [ -f "$_bak/${_sf}.pre-ota" ] && [ ! -f "$VD_SYS/$_sf" ]; then
            cp -f "$_bak/${_sf}.pre-ota" "$VD_SYS/$_sf" 2>/dev/null || true
        fi
    done
    rm -f "$_pkg" 2>/dev/null || true
    ui_line "[OK] 更新完成：$_ver"
}

# ---- Module 5: uninstall ----
cmd_uninstall() {
    ui_banner "5. 卸载 VeraDroid 完整版"
    stop_container_if_running
    release_nested_loops
    restore_kindle_state

    if [ "$VD_DRY_RUN" = 1 ]; then
        ui_line "[DRY-RUN] 将删除以下路径："
        ui_line "  - $VD_SYS_IMG"
        ui_line "  - $VD_SWAP_FILE"
        ui_line "  - $VD_SYS"
        ui_line "  - $VD_DIR"
        ui_line "  - $VD_WORK"
        ui_line "  - $VD_US/extensions/VeraDroid"
        ui_line "  - $VD_US/documents/VeraDroid*.sh"
        ui_line "[DRY-RUN] 卸载预演完成（未修改任何文件）"
        return 0
    fi

    # 用 VeraDroid 自己的卸载器：它先把 Android 里的书 / 微信读书下载 / 账号（data/media）留到 backup/media-keep，再删系统盘。
    # 以前这里直接 rm -rf 系统盘和 $VD_DIR：书和上次留下的 media-keep 一起没了（2026-12-07 审计）。它会删掉 $VD，所以先拷到 /tmp 再跑（同 cmd.sh）。
    if [ -f "$VD_DIR/boot/uninstall.sh" ]; then
        cp -f "$VD_DIR/boot/uninstall.sh" /tmp/vd-uninstall.$$.sh && sh /tmp/vd-uninstall.$$.sh >/dev/null 2>&1
        rm -f /tmp/vd-uninstall.$$.sh
    else
        ui_line "[WARN] 没有找到 $VD_DIR/boot/uninstall.sh，按旧方式删除（Android 里的书不会保留）"
        rm -f "$VD_SYS_IMG" "$VD_SWAP_FILE" 2>/dev/null || true
        rm -rf "$VD_SYS" "$VD_WORK" 2>/dev/null || true
        find "$VD_DIR" -mindepth 1 -maxdepth 1 ! -name backup -exec rm -rf {} + 2>/dev/null || true   # backup/media-keep 是上次卸载留下的书
    fi
    rm -rf "$VD_US/extensions/VeraDroid" 2>/dev/null || true
    # 只删完整版自己的入口：VeraDroid-Mini*.sh 是 Mini 的，VeraDroid-WeRead.sh 指向 Mini 时也是 Mini 的
    for _e in "$VD_US/documents/VeraDroid"*.sh; do
        [ -f "$_e" ] || continue
        case "${_e##*/}" in VeraDroid-Mini*) continue ;; esac
        grep -q '/mnt/base-us/veradroid-mini/' "$_e" 2>/dev/null && continue
        rm -f "$_e"; rm -rf "${_e%.sh}.sdr" "$_e.sdr" 2>/dev/null
    done
    ui_line "[OK] VeraDroid 完整版已完全卸载，Kindle 原系统状态已恢复"
}

# ---- Module 6: diagnose (ULTRA-DETAILED) ----
cmd_diagnose() {
    ui_banner "6. 深度系统诊断"
    _rep="$VD_REPORT"
    mkdir -p "$(dirname "$_rep")" 2>/dev/null || true
    _n_ok=0; _n_warn=0; _n_err=0

    diag_log() { printf '%s\n' "$1" >> "$_rep"; }
    diag_ok()   { _n_ok=$((_n_ok + 1));     diag_log "[OK]   $1"; }
    diag_warn() { _n_warn=$((_n_warn + 1)); diag_log "[WARN] $1"; }
    diag_err()  { _n_err=$((_n_err + 1));   diag_log "[ERR]  $1"; }

    : > "$_rep"
    diag_log "============================================================"
    diag_log "VeraDroid 完整版深度诊断报告 (v$MANAGER_VER)"
    diag_log "生成时间: $(date 2>/dev/null || echo unknown)"
    diag_log "============================================================"

    # 1. Hardware & OS
    _mod=$(detect_model)
    _fam=$(detect_family)
    _ser=$(masked_serial)
    _fw=$(firmware_ver)
    _ur=$(uname -r 2>/dev/null || echo unknown)
    _uv=$(uname -v 2>/dev/null || echo unknown)
    _cpus=$(grep -c '^processor' /proc/cpuinfo 2>/dev/null || echo 1)
    _mem_tot=$(awk '/^MemTotal:/{printf "%d MB", $2/1024}' /proc/meminfo 2>/dev/null || echo unknown)
    _mem_avl=$(awk '/^MemAvailable:/{printf "%d MB", $2/1024}' /proc/meminfo 2>/dev/null || echo unknown)
    _ver=$(local_version)
    diag_log ""
    diag_log "[1. 设备与系统信息]"
    diag_log "  机型/家族 : $_mod / $_fam | VeraDroid 版本: $_ver"
    diag_log "  序列号    : $_ser | 固件: $_fw"
    diag_log "  内核      : $_ur ($_uv)"
    diag_log "  CPU / RAM : ${_cpus} 核 | 总内存: $_mem_tot | 可用: $_mem_avl"

    # 2. Binder & Mini coexistence
    diag_log ""
    diag_log "[2. 内核 Binder 与 Mini 共存检查]"
    if [ -e /dev/binder ] || [ -e /dev/vndbinder ]; then
        diag_ok "Binder 节点就绪 ($(ls -1 /dev/*binder* 2>/dev/null | tr '\n' ' '))"
    elif [ -d "$VD_DIR/kmod/$_ur" ]; then
        diag_ok "已备齐离线内核模块目录 kmod/$_ur"
    else
        diag_warn "当前未检测到 /dev/binder 且缺少 kmod/$_ur"
    fi
    if mini_coexists; then
        diag_warn "检测到 VeraDroid Mini 共存（$VD_MINI_DIR / ${VD_MINI_SYS}），注意磁盘占用与配置隔离"
    else
        diag_ok "无 Mini 共存冲突"
    fi

    # 3. Storage, mounts, inodes, loops, images
    diag_log ""
    diag_log "[3. 存储空间、Inode、挂载与 Loop 设备]"
    _avail_mb=$(df -k "$VD_TOP" 2>/dev/null | awk 'NR==2{printf "%d", $4/1024}' || echo 0)
    if [ "${_avail_mb:-0}" -ge 500 ]; then
        diag_ok "$VD_TOP 可用空间 ${_avail_mb} MB"
    else
        diag_warn "$VD_TOP 可用空间偏低: ${_avail_mb} MB"
    fi
    diag_log "--- df -h ---"
    df -h 2>/dev/null >> "$_rep" || true
    diag_log "--- df -i ---"
    df -i 2>/dev/null >> "$_rep" || true
    diag_log "--- veradroid 挂载与 loop ---"
    grep -i veradroid /proc/mounts 2>/dev/null >> "$_rep" || diag_log "  (无活跃 veradroid 挂载)"
    if command -v losetup >/dev/null 2>&1; then
        losetup -a 2>/dev/null | grep -i veradroid >> "$_rep" || diag_log "  (无活跃 veradroid loop)"
    fi
    for _img in "$VD_SYS_IMG" "$VD_SYS/data.img"; do
        if [ -f "$_img" ]; then
            _isz=$(wc -c < "$_img" 2>/dev/null | tr -d ' ')
            diag_ok "镜像存在: $_img (${_isz:-0} bytes)"
        else
            diag_log "  镜像不存在: $_img"
        fi
    done

    # 4. Wi-Fi, IP, DNS, Mirror latency
    diag_log ""
    diag_log "[4. 网络与镜像延迟]"
    _wstat="unknown"; _ssid="unknown"
    if command -v lipc-get-prop >/dev/null 2>&1; then
        _wstat=$(lipc-get-prop com.lab126.wifid cmState 2>/dev/null || echo unknown)
        _ssid=$(lipc-get-prop com.lab126.wifid currentEssid 2>/dev/null || echo unknown)
    fi
    diag_log "  Wi-Fi 状态: $_wstat | SSID: $_ssid"
    diag_log "  IP 地址   : $(ip -4 addr show 2>/dev/null | awk '/inet /{print $2}' | grep -v '^127\.' | tr '\n' ' ' || echo unknown)"
    diag_log "  DNS       : $(awk '/^nameserver/{print $2}' /etc/resolv.conf 2>/dev/null | tr '\n' ' ' || echo unknown)"
    if command -v curl >/dev/null 2>&1 && [ "$VD_DRY_RUN" != 1 ]; then
        for _ep in "$VD_MIRROR" "$VD_BASE"; do
            _lat=$(curl $CURL_OPTS -k -s -o /dev/null --connect-timeout 5 --max-time 8 -w '%{http_code} %{time_total}s' "${_ep%/}/bootstrap.json" 2>/dev/null || echo "FAIL")
            diag_log "  探测 $_ep -> $_lat"
        done
    fi

    # 5. Timezone, battery, powerd, preventScreenSaver, wakeup_sources
    diag_log ""
    diag_log "[5. 时区、电量与待机功耗状态]"
    diag_log "  当前时间  : $(date 2>/dev/null || echo unknown) | TZ=${TZ:-unset} | /etc/localtime=$(readlink /etc/localtime 2>/dev/null || echo none)"
    _bat_cap=$(cat /sys/class/power_supply/*/capacity 2>/dev/null | head -1 || echo unknown)
    _bat_st=$(cat /sys/class/power_supply/*/status 2>/dev/null | head -1 || echo unknown)
    diag_log "  电池      : ${_bat_cap}% ($_bat_st)"
    if command -v lipc-get-prop >/dev/null 2>&1; then
        _pss=$(lipc-get-prop com.lab126.powerd preventScreenSaver 2>/dev/null || echo unknown)
        diag_log "  preventScreenSaver: $_pss"
        [ "$_pss" = "1" ] && diag_warn "preventScreenSaver=1 被卡住（将导致电源键无法锁屏，可用 --optimize 修复）"
    fi
    if command -v powerd_test >/dev/null 2>&1; then
        diag_log "--- powerd_test -s ---"
        powerd_test -s 2>/dev/null | head -n 20 >> "$_rep" || true
    fi
    if [ -r /sys/kernel/debug/wakeup_sources ]; then
        diag_log "--- wakeup_sources (active) ---"
        awk 'NR==1 || $6+0 > 0' /sys/kernel/debug/wakeup_sources 2>/dev/null | head -n 15 >> "$_rep" || true
    fi

    # 6. Core binaries SHA256 & live ps
    diag_log ""
    diag_log "[6. 核心二进制 SHA256 与进程]"
    for _bin in veradroid-epd veradroid-input hwcomposer.kindle.so libvdshim.so; do
        _bp="$VD_DIR/bin/$_bin"
        if [ -f "$_bp" ]; then
            diag_ok "$_bin SHA256=$(sha256_file "$_bp")"
        else
            diag_log "  未找到 $_bp"
        fi
    done
    ps 2>/dev/null | grep -E 'veradroid|epd|vinput|system_server|weread' | grep -v grep >> "$_rep" || diag_log "  (无运行中的 VeraDroid 进程)"

    # 7. Effective settings
    diag_log ""
    diag_log "[7. 生效配置 (KFB_* / SLEEP_WIFI_OFF / VDMEMD)]"
    for _cf in "$VD_SYS/settings.conf" "$VD_SYS/settings.app"; do
        if [ -r "$_cf" ]; then
            diag_log "--- $_cf ---"
            grep -E '^(KFB_|SLEEP_WIFI_OFF|VDMEMD|ZRAM_MB|BOOST_MS|INPUT_RT|EPD_RT|APP_COMPILE)' "$_cf" 2>/dev/null >> "$_rep" || true
        fi
    done

    # 8. Installed APKs, AOT coverage, WeRead files dir UID/perms
    diag_log ""
    diag_log "[8. 应用 AOT 覆盖率与微信读书目录权限]"
    if [ -d "$VD_SYS/data/app" ]; then
        _apk_n=0; _oat_n=0
        for _ad in "$VD_SYS/data/app"/*; do
            [ -d "$_ad" ] || continue
            _apk_n=$((_apk_n + 1))
            if [ -s "$_ad/oat/arm/base.odex" ]; then
                _oat_n=$((_oat_n + 1))
                diag_log "  [AOT] ${_ad##*/} ($(wc -c < "$_ad/oat/arm/base.odex" | tr -d ' ') B)"
            else
                diag_log "  [NO-AOT] ${_ad##*/}"
            fi
        done
        diag_log "  AOT 覆盖: $_oat_n / $_apk_n"
    fi
    for _wr in "$VD_SYS/data/data/com.tencent.weread.eink" "$VD_SYS/data/user/0/com.tencent.weread.eink" "$VD_SYS/data/data/com.tencent.weread" "$VD_SYS/data/user/0/com.tencent.weread"; do
        [ -d "$_wr" ] || continue
        _duid=$(stat -c '%u:%g %a' "$_wr" 2>/dev/null || echo unknown)
        _fuid=$(stat -c '%u:%g %a' "$_wr/files" 2>/dev/null || echo missing)
        diag_log "  WeRead 目录: ${_wr} (${_duid}) | files=(${_fuid})"
        if [ "$_fuid" != "missing" ] && [ "${_fuid%%:*}" = "0" ] && [ "${_duid%%:*}" != "0" ]; then
            diag_err "WeRead files 目录属主为 root ($_fuid) 而非 app UID ($_duid)，请运行 --optimize 修复！"
        fi
    done

    # 9. Recent OOM / ANR / FATAL / dmesg errors
    diag_log ""
    diag_log "[9. 近期异常 (OOM / ANR / FATAL / dmesg)]"
    _logf="$VD_DIR/logs/veradroid.log"
    [ -r "$_logf" ] || _logf="$VD_SYS/veradroid.log"
    if [ -r "$_logf" ]; then
        _errs=$(grep -iE 'FATAL|ANR |OutOfMemory|OOM|EROFS|crash' "$_logf" 2>/dev/null | tail -n 20 || true)
        if [ -n "$_errs" ]; then
            diag_warn "在 $_logf 中发现近期异常日志:"
            printf '%s\n' "$_errs" >> "$_rep"
        else
            diag_ok "veradroid.log 未发现 FATAL/ANR/OOM/EROFS"
        fi
    else
        diag_log "  (未找到 veradroid.log)"
    fi
    if command -v dmesg >/dev/null 2>&1; then
        _dme=$(dmesg 2>/dev/null | grep -iE 'Out of memory|Killed process|EXT4-fs error|I/O error|binder:' | tail -n 15 || true)
        [ -n "$_dme" ] && { diag_warn "dmesg 发现内核告警:"; printf '%s\n' "$_dme" >> "$_rep"; }
    fi

    diag_log ""
    diag_log "=== 诊断汇总: OK=$_n_ok WARN=$_n_warn ERR=$_n_err ==="
    ui_line "诊断完成！报告已写入: $_rep"
    ui_line "汇总: [绿 OK=$_n_ok] [黄 WARN=$_n_warn] [红 ERR=$_n_err]"
    if [ "$_n_err" -gt 0 ]; then
        ui_line "有红灯项：可以在 KUAL 里点「一键修复」，或点「上传诊断日志」把编号发给我们"
    fi
    return 0
}

# ---- Module 7: upload-log (PRIVACY-SAFE) ----
cmd_upload_log() {
    ui_banner "7. 隐私安全诊断日志上传"
    cmd_diagnose || true

    _stage="/tmp/vd-diag-upload.$$"
    _tgz="/tmp/vd-diag-upload.$$.tgz"
    rm -rf "$_stage" "$_tgz"
    mkdir -p "$_stage"

    # Strictly allowlisted diagnostic files ONLY (NEVER books, NEVER Wi-Fi PSK, NEVER WeRead cookies/DBs/accounts)
    [ -f "$VD_REPORT" ] && cp -f "$VD_REPORT" "$_stage/veradroid-diag-report.txt"
    for _lf in "$VD_DIR/logs/veradroid.log" "$VD_DIR/logs/veradroid.log.prev" "$VD_SYS/veradroid.log" "$VD_SYS/veradroid.log.prev"; do
        [ -f "$_lf" ] && cp -f "$_lf" "$_stage/$(basename "$_lf")" 2>/dev/null || true
    done
    # 安装日志：安装失败时屏幕上只有“错误码 N”，原因只在这里（12-08 #89：KPW6 报“错误码 1”，诊断包里没有它，查不下去）
    for _lf in "$VD_DIR/logs/install.log" "$VD_DIR/logs/install.log.prev" /mnt/us/veradroid/logs/install.log; do
        [ -f "$_lf" ] && [ ! -f "$_stage/$(basename "$_lf")" ] && tail -n 2000 "$_lf" > "$_stage/$(basename "$_lf")" 2>/dev/null || true
    done
    for _cf in "$VD_SYS/settings.conf" "$VD_SYS/settings.app"; do
        [ -f "$_cf" ] && cp -f "$_cf" "$_stage/$(basename "$_cf")" 2>/dev/null || true
    done
    [ -f "$VD_SYS/data/system/packages.list" ] && cp -f "$VD_SYS/data/system/packages.list" "$_stage/packages.list" 2>/dev/null || true

    dmesg 2>/dev/null | tail -n 500 > "$_stage/dmesg.txt" || true
    ps 2>/dev/null > "$_stage/ps.txt" || true
    free 2>/dev/null > "$_stage/free.txt" || true
    df -h 2>/dev/null > "$_stage/df.txt" || true
    cat /proc/mounts 2>/dev/null > "$_stage/mounts.txt" || true
    if command -v powerd_test >/dev/null 2>&1; then
        powerd_test -s 2>/dev/null > "$_stage/powerd.txt" || true
    fi
    if [ -r /sys/kernel/debug/wakeup_sources ]; then
        cat /sys/kernel/debug/wakeup_sources 2>/dev/null > "$_stage/wakeup_sources.txt" || true
    fi
    if command -v lipc-get-prop >/dev/null 2>&1; then
        {
            echo "cmState=$(lipc-get-prop com.lab126.wifid cmState 2>/dev/null || true)"
            echo "currentEssid=$(lipc-get-prop com.lab126.wifid currentEssid 2>/dev/null || true)"
            echo "preventScreenSaver=$(lipc-get-prop com.lab126.powerd preventScreenSaver 2>/dev/null || true)"
        } > "$_stage/lipc.txt"
    fi
    # Container logcat if running
    if [ -r "$VD_WORK/pid" ]; then
        _cpid=$(cat "$VD_WORK/pid" 2>/dev/null || true)
        if [ -n "$_cpid" ] && [ -d "/proc/$_cpid" ] && command -v nsenter >/dev/null 2>&1; then
            nsenter -t "$_cpid" -m -u -i -n -p /system/bin/logcat -d -b main -b crash -b events -t 400 > "$_stage/logcat.txt" 2>/dev/null || true
        fi
    fi

    tar -czf "$_tgz" -C "$_stage" . 2>/dev/null || { rm -rf "$_stage" "$_tgz"; ui_line "[ERR] 打包诊断归档失败"; return 1; }
    _sz=$(wc -c < "$_tgz" | tr -d ' ')
    ui_line "已打包隐私安全归档 (${_sz} B，不含电子书/Wi-Fi密码/账号Cookie)"

    if [ "$VD_DRY_RUN" = 1 ]; then
        ui_line "[DRY-RUN] 将上传 $_tgz (${_sz} B) 至 $VD_DIAG_URL"
        rm -rf "$_stage" "$_tgz"
        return 0
    fi

    _id=$(cat "$VD_SYS/device-id" 2>/dev/null | tr -cd '0-9A-Za-z' | cut -c1-40 || true)
    [ -n "$_id" ] || _id="mgr-$(masked_serial | tr -cd '0-9A-Za-z')"
    _id=$(vd_diag_anon_id "$_id")
    _hw=$(detect_model)
    _ver=$(local_version)
    _insec=""; _file=""; _r=""
    for _try in 1 2; do
        _rc=0
        _r=$("$VD_CURL" $CURL_OPTS $_insec -sS --connect-timeout 20 --max-time 180 -H "Expect:" \
            -F "device_id=$_id" -F "model=$_hw" -F "version=$_ver" -F "file=@$_tgz" \
            "$VD_DIAG_URL" 2>&1) || _rc=$?
        _file=$(json_str "$_r" "file")
        [ -n "$_file" ] && break
        if { [ "$_rc" = 60 ] || [ "$_rc" = 77 ]; } && [ -z "$_insec" ]; then
            _insec="-k"
            continue
        fi
        [ "$_try" -lt 2 ] && sleep 2
    done
    rm -rf "$_stage" "$_tgz"
    if [ -n "$_file" ]; then
        ui_line "[OK] 上传成功！诊断编号: $_file"
        ui_line "请将此编号发给开发者用于精准排查。"
        return 0
    else
        ui_line "[ERR] 上传失败: $(printf '%s' "$_r" | tr '\n' ' ' | cut -c1-100)"
        return 1
    fi
}

# ---- Module 8: optimize (one-click repair & tune) ----
cmd_optimize() {
    ui_banner "8. 一键修复与性能优化"
    _fixed=0

    # 1. app_files_dir_fix for WeRead
    for _wr in "$VD_SYS/data/data/com.tencent.weread.eink" "$VD_SYS/data/user/0/com.tencent.weread.eink" "$VD_SYS/data/data/com.tencent.weread" "$VD_SYS/data/user/0/com.tencent.weread"; do
        [ -d "$_wr" ] || continue
        _ug=$(stat -c '%u:%g' "$_wr" 2>/dev/null || true)
        [ -n "$_ug" ] && [ "${_ug%%:*}" != "0" ] || continue
        for _sub in files cache code_cache databases shared_prefs; do
            [ -d "$_wr/$_sub" ] || continue
            _sug=$(stat -c '%u:%g' "$_wr/$_sub" 2>/dev/null || true)
            if [ "$_sug" != "$_ug" ]; then
                if [ "$VD_DRY_RUN" = 1 ]; then
                    ui_line "[DRY-RUN] chown -R $_ug $_wr/$_sub"
                else
                    chown -R "$_ug" "$_wr/$_sub" 2>/dev/null || true
                    chmod 771 "$_wr/$_sub" 2>/dev/null || true
                    ui_line "[FIX] 修复目录权限: $_wr/$_sub -> $_ug"
                fi
                _fixed=$((_fixed + 1))
            fi
        done
    done

    # 2. Clean stale vmdl*.tmp & OTA/Android temp staging files
    if [ -d "$VD_SYS/data/app" ]; then
        for _vt in "$VD_SYS/data/app"/vmdl*.tmp; do
            [ -e "$_vt" ] || continue
            if [ "$VD_DRY_RUN" = 1 ]; then
                ui_line "[DRY-RUN] rm -rf $_vt"
            else
                rm -rf "$_vt" 2>/dev/null || true
                ui_line "[FIX] 清理残留安装临时目录: ${_vt##*/}"
            fi
            _fixed=$((_fixed + 1))
        done
    fi
    for _ot in "$VD_SYS/data/local/tmp"/*.apk "$VD_SYS/data/local/tmp"/*.tar.gz "$VD_SYS/data/local/tmp"/aot-*.tar.gz "$VD_DIR/state"/ota-*.tar.gz "$VD_DIR/tmp"/*; do
        [ -e "$_ot" ] || continue
        if [ "$VD_DRY_RUN" = 1 ]; then
            ui_line "[DRY-RUN] rm -rf $_ot"
        else
            rm -rf "$_ot" 2>/dev/null || true
            ui_line "[FIX] 清理临时缓存: ${_ot##*/}"
        fi
        _fixed=$((_fixed + 1))
    done

    # 3. Clear stuck wifi.sleepoff / wifi.useroff & preventScreenSaver=0
    for _wf in "$VD_WORK/wifi.sleepoff" "$VD_WORK/wifi.useroff"; do
        if [ -f "$_wf" ]; then
            if [ "$VD_DRY_RUN" = 1 ]; then
                ui_line "[DRY-RUN] rm -f $_wf"
            else
                rm -f "$_wf" 2>/dev/null || true
                ui_line "[FIX] 清除卡住的 Wi-Fi 状态标记: ${_wf##*/}"
            fi
            _fixed=$((_fixed + 1))
        fi
    done
    if command -v lipc-set-prop >/dev/null 2>&1; then
        if [ "$VD_DRY_RUN" = 1 ]; then
            ui_line "[DRY-RUN] lipc-set-prop -i com.lab126.powerd preventScreenSaver 0"
        else
            lipc-set-prop -i com.lab126.powerd preventScreenSaver 0 2>/dev/null || \
                lipc-set-prop com.lab126.powerd preventScreenSaver 0 2>/dev/null || true
            ui_line "[OK] 已重置 preventScreenSaver=0"
        fi
    fi

    # 4. Sync shared Kindle fonts RO mount if container data/media/0 exists
    if [ -d "$VD_TOP/fonts" ] && [ -d "$VD_SYS/data/media/0" ]; then
        for _fd in "$VD_SYS/data/media/0/KindleUserFonts" "$VD_SYS/data/media/0/WeRead/Fonts/KindleFonts"; do
            if [ "$VD_DRY_RUN" = 1 ]; then
                ui_line "[DRY-RUN] 确保只读共享字体目录 $_fd"
            else
                mkdir -p "$_fd" 2>/dev/null || true
                if ! grep -q " $_fd " /proc/mounts 2>/dev/null; then
                    mount -o bind "$VD_TOP/fonts" "$_fd" 2>/dev/null && \
                        mount -o remount,ro,bind "$_fd" 2>/dev/null && \
                        ui_line "[FIX] 已挂载共享 Kindle 字体 -> $_fd" && _fixed=$((_fixed + 1)) || true
                fi
            fi
        done
    fi

    # 5. Fetch missing cloud offline AOTs via aot_fetch_pkg (if slim.sh present)
    if [ -r "$VD_DIR/boot/lib/slim.sh" ] && [ -d "$VD_SYS/data/app" ]; then
        if [ "$VD_DRY_RUN" = 1 ]; then
            ui_line "[DRY-RUN] 将检查缺失 base.odex 的商店应用并调用 aot_fetch_pkg"
        else
            (
                SYS="$VD_SYS"; VD="$VD_DIR"; W="$VD_WORK"
                # shellcheck disable=SC1090
                . "$VD_DIR/boot/lib/slim.sh" 2>/dev/null || exit 0
                type aot_fetch_pkg >/dev/null 2>&1 || exit 0
                for _ad in "$VD_SYS/data/app"/*-1; do
                    [ -d "$_ad" ] || continue
                    [ -s "$_ad/oat/arm/base.odex" ] && continue
                    _pkg="${_ad##*/}"; _pkg="${_pkg%-1}"
                    aot_fetch_pkg "$_pkg" >/dev/null 2>&1 && echo "AOT_OK:$_pkg" || true
                done
            ) | while IFS= read -r _al; do
                case "$_al" in AOT_OK:*) ui_line "[FIX] 已获取云端离线 AOT: ${_al#AOT_OK:}"; _fixed=$((_fixed + 1)) ;; esac
            done
        fi
    fi

    # 6. Optional Mini coexistence cleanup
    if mini_coexists && [ "$VD_CLEAN_MINI" = 1 ]; then
        if [ "$VD_DRY_RUN" = 1 ]; then
            ui_line "[DRY-RUN] 将清理共存的 VeraDroid Mini"
        else
            mini_purge && ui_line "[FIX] 已清理共存的 VeraDroid Mini"
        fi
        _fixed=$((_fixed + 1))
    fi

    # 7. Optional safe data.img resize
    if [ "${VD_RESIZE_MB:-0}" -ge 512 ] 2>/dev/null && [ -f "$VD_SYS/data.img" ]; then
        if [ "$VD_DRY_RUN" = 1 ]; then
            ui_line "[DRY-RUN] 将安全扩容 $VD_SYS/data.img 至 ${VD_RESIZE_MB} MB (e2fsck + resize2fs)"
        else
            stop_container_if_running
            release_nested_loops
            if command -v resize2fs >/dev/null 2>&1 && command -v e2fsck >/dev/null 2>&1; then
                truncate -s "${VD_RESIZE_MB}M" "$VD_SYS/data.img" 2>/dev/null && \
                    e2fsck -f -p "$VD_SYS/data.img" >/dev/null 2>&1 || true
                resize2fs "$VD_SYS/data.img" >/dev/null 2>&1 && \
                    ui_line "[FIX] data.img 已扩容至 ${VD_RESIZE_MB} MB" && _fixed=$((_fixed + 1)) || \
                    ui_line "[ERR] resize2fs 扩容失败"
            else
                ui_line "[WARN] 系统缺少 e2fsck/resize2fs，跳过 data.img 扩容"
            fi
        fi
    fi

    ui_line "[OK] 一键修复与优化完成（处理项: ${_fixed}）"
}

cmd_status() {
    ui_banner "当前状态 / Status"
    ui_line "机型 Model：$(detect_model) / $(detect_family)"
    ui_line "版本 Version：$(local_version)"
    ui_line "固件 Firmware：$(firmware_ver)"
    _run="未运行 stopped"
    if [ -r "$VD_WORK/pid" ] && [ -d "/proc/$(cat "$VD_WORK/pid" 2>/dev/null || echo 0)" ]; then
        _run="运行中 running"
    fi
    ui_line "安卓 Android：$_run"
    if mini_coexists; then ui_line "Mini：同时装了 Mini（also installed）"; else ui_line "Mini：未安装（no）"; fi
}

show_help() {
    cat << 'EOF'
VeraDroid Manager (veradroid-manager.sh) / 完整版管理工具
On the Kindle: open KUAL -> "VeraDroid 完整版管理" and tap an action.
Tapping this script in the Library only shows the status.
在 Kindle 上请从 KUAL 菜单选操作；在书库里点本脚本只显示状态。

Usage: sh veradroid-manager.sh [options] <command>
  --status          show install / run status          查看状态
  --install         install, keep data.img + settings  安装（保留数据）
  --clean-install   wipe old image, fresh install      完整重装（可加 --clean-mini）
  --check-update    check online update (read-only)    检查更新
  --update          online OTA update, keep settings   在线更新
  --uninstall       uninstall, keep Android books      卸载（保留书）
  --diagnose        write /mnt/us/veradroid-diag-report.txt  深度诊断
  --upload-log      upload anonymised diagnostics      上传诊断日志
  --optimize        repair perms / leftovers / Wi-Fi   一键修复优化
  --dry-run         rehearse, change nothing           预演
  --clean-mini      with --clean-install / --optimize: remove a coexisting Mini
  --resize-mb <N>   with --optimize: grow data.img to N MB (>=512)
  --force           force the update                   强制更新
  -h, --help        this help                          帮助
No arguments in a terminal: numbered menu.  终端里不带参数：数字菜单。
EOF
}

interactive_menu() {
    while :; do
        ui_banner "主菜单 — 请选择操作"
        printf '%s\n' \
            "  1) 安装 VeraDroid 完整版（保留用户数据）" \
            "  2) 完整重装（清空旧镜像）" \
            "  3) 检查在线更新（只读）" \
            "  4) 在线更新（保留设置）" \
            "  5) 卸载 VeraDroid 完整版" \
            "  6) 深度系统诊断" \
            "  7) 上传隐私安全诊断日志" \
            "  8) 一键修复与性能优化" \
            "  9) 查看当前状态" \
            "  0) 退出"
        printf '请输入编号 [0-9]: '
        IFS= read -r _ch || break
        case "$_ch" in
            1) cmd_install ;;
            2) cmd_clean_install ;;
            3) cmd_check_update ;;
            4) cmd_update ;;
            5) cmd_uninstall ;;
            6) cmd_diagnose ;;
            7) cmd_upload_log ;;
            8) cmd_optimize ;;
            9) cmd_status ;;
            0|q|Q) break ;;
            *) printf '无效输入: %s\n' "$_ch" ;;
        esac
    done
}

# ---- CLI argument parser ----
ACTION=""
while [ $# -gt 0 ]; do
    case "$1" in
        --install|install)             ACTION="install" ;;
        --clean-install|clean-install) ACTION="clean-install" ;;
        --check-update|check-update)   ACTION="check-update" ;;
        --update|update)               ACTION="update" ;;
        --uninstall|uninstall)         ACTION="uninstall" ;;
        --diagnose|diagnose)           ACTION="diagnose" ;;
        --upload-log|upload-log)       ACTION="upload-log" ;;
        --optimize|optimize)           ACTION="optimize" ;;
        --status|status)               ACTION="status" ;;
        --dry-run)                     VD_DRY_RUN=1 ;;
        --yes|-y)                      VD_YES=1 ;;
        --force)                       VD_FORCE=1 ;;
        --clean-mini)                  VD_CLEAN_MINI=1 ;;
        --resize-mb)                   shift; VD_RESIZE_MB="${1:-0}" ;;
        -h|--help|help)                show_help; exit 0 ;;
        *)                             printf '未知参数: %s\n' "$1" >&2; show_help >&2; exit 2 ;;
    esac
    shift
done

if [ -z "$ACTION" ]; then
    if [ -t 0 ]; then
        interactive_menu
        exit 0
    else
        # 不是终端（书库里点了本脚本 / 没带参数的启动器）：以前只打印一屏中文帮助，屏幕字体没有中文字形，用户看到的是一堆空白
        # （2026-12-08 真机照片）。改成只读显示状态，并告诉用户去 KUAL 菜单做操作。
        cmd_status
        ui_line ""
        ui_line "要安装、更新、修复、上传日志或卸载："
        ui_line "打开 KUAL → VeraDroid 完整版管理，点对应的项"
        ui_line "(Actions: KUAL -> VeraDroid manager)"
        ui_finish 0
        exit 0
    fi
fi

trap 'ui_finish $?' EXIT
case "$ACTION" in
    install)       cmd_install ;;
    clean-install) cmd_clean_install ;;
    check-update)  cmd_check_update ;;
    update)        cmd_update ;;
    uninstall)     cmd_uninstall ;;
    diagnose)      cmd_diagnose ;;
    upload-log)    cmd_upload_log ;;
    optimize)      cmd_optimize ;;
    status)        cmd_status ;;
esac
