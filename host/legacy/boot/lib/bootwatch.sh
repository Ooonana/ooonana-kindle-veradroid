# SPDX-License-Identifier: GPL-3.0-or-later
# 看着 Android 开机：把它自己的 boot_progress 事件换成进度条和文字；开机完成（或超时）就放开显示桥。
boot_stage() {   # $1 = 最后一个 boot_progress 事件名（可为空）→ 设 PCT / TXT
    case "$1" in
    boot_progress_enable_screen)   PCT=92; TXT="正在显示桌面" ;;
    boot_progress_ams_ready)       PCT=86; TXT="准备桌面" ;;
    boot_progress_pms_ready)       PCT=78; TXT="准备桌面" ;;
    boot_progress_pms_scan_end)    PCT=72; TXT="应用已就绪" ;;
    boot_progress_pms_data_scan_start) PCT=64; TXT="扫描已安装的应用" ;;
    boot_progress_pms_system_scan_start) PCT=60; TXT="扫描系统应用" ;;
    boot_progress_pms_start)       PCT=57; TXT="启动包管理" ;;
    boot_progress_system_run)      PCT=52; TXT="启动系统服务" ;;
    boot_progress_preload_end)     PCT=48; TXT="启动系统服务" ;;
    boot_progress_preload_start)   PCT=34; TXT="加载常用类库" ;;
    boot_progress_start)           PCT=28; TXT="启动 Android" ;;
    *)                             PCT=20; TXT="正在启动 Android 内核服务" ;;
    esac
}

# 开机画面上“已用时间”每 5 秒走一次；PackageManager 在优化（dexopt）应用时写出是第几个、哪个应用
# （logcat 里 PackageManager.DexOptimizer 的 "Running dexopt … pkg=…"；只在包管理阶段看，过滤到这一个标签，很便宜）
boot_tick() {
    type splash_tick >/dev/null 2>&1 || return 0
    if [ "${PCT:-0}" -ge 57 ] 2>/dev/null && [ "${PCT:-0}" -lt 86 ] 2>/dev/null; then
        dx=$($(vd_in) /system/bin/sh -c 'export PATH=/system/bin; logcat -d -s PackageManager.DexOptimizer 2>/dev/null' 2>/dev/null | grep "Running dexopt")
        if [ -n "$dx" ]; then
            dn=$(printf '%s\n' "$dx" | grep -c .); dp=$(printf '%s\n' "$dx" | tail -n 1 | sed -n 's/.* pkg=\([A-Za-z0-9._]*\).*/\1/p')
            echo "正在优化应用 第 $dn 个 · ${dp:-?}" > $W/splash.dexopt
        fi
    fi
    splash_tick
}
# 开机失败的记录（社区报告：第二次卡住时静默回到书库，屏幕上、USB 能看到的地方都没有原因）。
# veradroid/state/boot-fail.log 每次失败一行（电脑上 USB 打开就能看），boot-fail.count 是连续失败次数（开机成功清零，
# 以后做安全模式可以用）。bw_fail 最后进度% 已等秒数 最后的开机事件
# 检查容器内 dex2oat 是否仍在运行，或 /data/dalvik-cache 体积仍在增长（首启优化阶段，老机型耗时可达数分钟）
bw_dex2oat_busy() {
    $(vd_in) /system/bin/sh -c 'export PATH=/system/bin; ps 2>/dev/null | grep -q "[d]ex2oat"' 2>/dev/null && return 0
    dc_sz=$($(vd_in) /system/bin/sh -c 'export PATH=/system/bin; set -- $(du -sk /data/dalvik-cache 2>/dev/null); echo "${1:-0}"' 2>/dev/null)
    case "$dc_sz" in ''|*[!0-9]*) dc_sz=0 ;; esac
    case "${bw_dc_sz:-}" in
        ''|*[!0-9]*) bw_dc_sz=$dc_sz ;;
        *) [ "$dc_sz" -gt "$bw_dc_sz" ] && { bw_dc_sz=$dc_sz; return 0; } ;;
    esac
    return 1
}
# 容器内关键进程存活摘要（写入 boot-fail.log 便于排查）
bw_proc_summary() {
    $(vd_in) /system/bin/sh -c '
        export PATH=/system/bin
        p=$(ps 2>/dev/null)
        s=0; d=0; z=0
        printf "%s\n" "$p" | grep -q "[s]ystem_server" && s=1
        printf "%s\n" "$p" | grep -q "[d]ex2oat" && d=1
        printf "%s\n" "$p" | grep -q "[z]ygote" && z=1
        echo "system_server=$s dex2oat=$d zygote=$z"
    ' 2>/dev/null || echo "system_server=? dex2oat=? zygote=?"
}
BW_STATE=/mnt/base-us/veradroid/state
bw_fail() {
    mkdir -p $BW_STATE 2>/dev/null
    bf_n=$(cat $BW_STATE/boot-fail.count 2>/dev/null); case "$bf_n" in ''|*[!0-9]*) bf_n=0 ;; esac
    bf_n=$((bf_n + 1)); echo $bf_n > $BW_STATE/boot-fail.count 2>/dev/null
    [ "$(wc -l 2>/dev/null < $BW_STATE/boot-fail.log || echo 0)" -gt 200 ] && { tail -n 100 $BW_STATE/boot-fail.log > $BW_STATE/boot-fail.log.tmp 2>/dev/null && mv -f $BW_STATE/boot-fail.log.tmp $BW_STATE/boot-fail.log; }
    bf_ts=$(date '+%Y-%m-%d %H:%M:%S')
    echo "$bf_ts boot stalled at $1% after $2 checks (about 2 s each), last event ${3:-none}, failures in a row $bf_n; version $(cat $VD/version 2>/dev/null) model $(cat $VD/model 2>/dev/null) kernel $(uname -r)" >> $BW_STATE/boot-fail.log 2>/dev/null
    echo "$bf_ts boot-fail procs: $(bw_proc_summary)" >> $BW_STATE/boot-fail.log 2>/dev/null
    return 0
}
bw_ok() { rm -f $BW_STATE/boot-fail.count 2>/dev/null; return 0; }
# 第二次也失败、已经回到 Kindle：在书库上写清楚发生了什么、记录在哪（Kindle 界面刚恢复，可能重画一次：15 秒里补画几遍）
bw_notice() {
    ( i=0
      while [ $i -lt 4 ]; do
          sleep 4
          if ! { [ -x "$FBINK" ] && "$FBINK" -q -c -m -M -t regular=$KFONT,px=34 "VeraDroid 没能启动
Android 开机两次都停在 $1% 左右，已回到 Kindle。

再点一次“VeraDroid 启动”可以重试；
一直这样的话，请把 veradroid/state/boot-fail.log 发给我们

VeraDroid did not start (boot stalled at $1% twice).
Details: veradroid/state/boot-fail.log" 2>/dev/null; }; then
              eips 1 3 "VeraDroid did not start: boot stalled at $1% twice" >/dev/null 2>&1
              eips 1 5 "details: veradroid/state/boot-fail.log" >/dev/null 2>&1
          fi
          i=$((i + 1))
      done ) </dev/null >/dev/null 2>&1 &
}
boot_watch() {
    rm -f $W/splash.dexopt
    last=0; n=0; lastev=; forced=; es=0; dex_grace=0; dex_grace_max=150; dex_shown=; dex_chk_at=60; bw_dc_sz=
    # TCG/older-PW5 boots are much slower than PW6 hardware; do not abort at 45 s.
    stall=${KFB_BOOT_TIMEOUT:-150}
    max_n=$((stall + 30))
    while [ $n -lt $max_n ]; do
        n=$((n + 1))
        kill -0 "$P" 2>/dev/null || break
        # 首启 dalvik-cache 基线采样：便于后续检测持续写入增长
        if [ $n -eq 30 ]; then
            bw_dc_sz=$($(vd_in) /system/bin/sh -c 'export PATH=/system/bin; set -- $(du -sk /data/dalvik-cache 2>/dev/null); echo "${1:-0}"' 2>/dev/null)
            case "$bw_dc_sz" in ''|*[!0-9]*) bw_dc_sz=0 ;; esac
        fi
        # tail / sed 在宿主这边做：kindle32 系统镜像的 toybox 没有可用的 tail（PW3 实测 `tail -1` 原样输出全部行），
        # 结果 ev 永远是第一条事件（preload_start），进度卡在 28–34%
        out=$($(vd_in) /system/bin/sh -c 'export PATH=/system/bin; logcat -b events -d 2>/dev/null | grep boot_progress; echo "BC=$(getprop sys.boot_completed)"' 2>/dev/null)
        done_flag=$(echo "$out" | sed -n 's/^BC=//p' | tail -1)
        ev=$(echo "$out" | grep boot_progress | tail -1 | sed "s/.* I \(boot_progress[a-z_]*\).*/\1/")
        case "$ev" in boot_progress*) ;; *) ev= ;; esac
        if [ "$done_flag" = 1 ]; then splash_update 100 "启动完成"; rm -f $W/boot.retry; bw_ok; break; fi
        # 桌面已经亮了（enable_screen），sys.boot_completed 却一直没有（没有 SELinux 的 3.0 内核 + 没打 property_service
        # 补丁的旧系统镜像：setprop 全被 init 拒绝）。亮屏后再等 60 轮还没完成就放开显示，不再干等。
        if [ "$ev" = boot_progress_enable_screen ] && [ -z "$forced" ]; then
            es=$((${es:-0} + 1))
            [ $es -ge 60 ] && { t "boot watch: screen enabled but sys.boot_completed never set: releasing the display"; rm -f $W/boot.retry; bw_ok; break; }
        fi
        boot_stage "$ev"
        # No boot_progress event yet: keep crawling, but never park at 27%
        # forever (the old clamp made a slow/quiet boot look frozen).
        [ -z "$ev" ] && { PCT=$((20 + n / 2)); [ $PCT -gt 45 ] && PCT=45; }
        [ "$PCT" -gt "$last" ] && { [ -n "$forced" ] || splash_update $PCT "$TXT"; last=$PCT; }
        # A quiet/slow boot must not leave the splash stuck forever. If we
        # still have no boot_completed and no late events after 120s, release
        # the display bridge so the user can see Android or the error screen.
        # 放开画面后继续盯着：以前这里直接 break，下面“卡住就重试 / 回 Kindle”的分支永远走不到，
        # 开机失败的设备会停在暂停了 Kindle 界面的空白画面上，只能强制重启。
        if [ -z "$forced" ] && [ $n -ge "$dex_chk_at" ] && [ $last -lt 60 ]; then
            if [ $dex_grace -lt $dex_grace_max ] && bw_dex2oat_busy; then
                dex_chk_at=$((n + 10))
                [ -n "$dex_shown" ] || { splash_update "$last" "首次开机优化应用中…"; dex_shown=1; }
            else
                splash_update 90 "正在显示桌面"
                splash_end
                forced=1
                t "boot watch: forced splash end after ${n}s (last=$last%)"
            fi
        fi
        # 卡在 early boot（27%/48% 左右）时：若 dex2oat 仍在活跃优化则自动宽限，否则回 Kindle 并重试一次；第二次仍失败就停在 Kindle
        if [ $n -ge "$stall" ] && [ $last -lt 60 ]; then
            if [ $dex_grace -lt $dex_grace_max ] && bw_dex2oat_busy; then
                dex_grace=$((dex_grace + 15))
                [ $dex_grace -gt $dex_grace_max ] && dex_grace=$dex_grace_max
                stall=$((n + 15))
                [ $((stall + 30)) -gt $max_n ] && max_n=$((stall + 30))
                [ -n "$forced" ] || splash_update "$last" "首次开机优化应用中…"
                dex_shown=1
                t "boot watch: dex2oat active at ${last}%, extending stall to $stall (grace $dex_grace/$dex_grace_max)"
            else
                bw_fail "$last" "$n" "$ev"
                if [ -f $W/boot.retry ]; then
                    t "boot stalled again at ${last}%: return to kindle"
                    log_release
                    sh $VD/boot/stop.sh >/dev/null 2>&1
                    bw_notice "$last"
                else
                    touch $W/boot.retry
                    t "boot stalled at ${last}% after ${n}s: retry"
                    ( log_release; VD_KEEP_RETRY=1 sh $VD/boot/stop.sh >/dev/null 2>&1; setsid sh $VD/boot/veradroid.sh home </dev/null >/tmp/vdretry.out 2>&1 & ) &
                fi
                return
            fi
        fi
        [ -n "$forced" ] || boot_tick
        sleep 2
    done
    [ -n "$forced" ] || splash_end
    t "boot watch: done after ${n}s (last=$last%)"
}
