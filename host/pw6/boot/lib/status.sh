# SPDX-License-Identifier: GPL-3.0-or-later
# 状态：桌面和面板要显示的东西（电量、前光、色温、Wi-Fi、反色），写进 $X/ctl/status。只在被问时写，不定时轮询（省电）。
# 电量：桌面 / 面板显示的是 Android 的电量（HostLink.status 用 ACTION_BATTERY_CHANGED，盖掉这里的 battery=），而 Android 的电量
# 只在电池 uevent 时更新，平时靠看门狗每 3 分钟写一次 change（bat_poke_tick）。看门狗不在时（Scribe 诊断 2026-11-25：SAVER_EXIT_H
# 的自杀 bug 把看门狗杀了，Android 留着，电量停在 83 %，Kindle 已经 62 %）就一直不动。桌面 / 面板每次要状态时这里也写一次
# change：healthd 马上重读，面板 700 ms / 2.5 s 的复查就拿到新值。冻结时不写；uevent 属性太多的驱动（max77796，见 watchdog.sh）不写。
status_bat_poke() {
    { [ -f "$W/saver_frozen" ] || [ -f "$W/frozen" ]; } && return 0
    # KS3 / KSC (bd718xx-power / Linux 6.6): writing 'change' to power_supply/*/uevent crashes powerd with SIGSEGV (2ms later),
    # causing Upstart respawn -> FL_Open(0) -> brightness ramp loop on every panel pull-down! healthd updates natively on KS3.
    # 只有 KS3 / KSC 跳过：PW6 / PW7 也有 fp9967-bl0，以前按背光节点判断，把它们的电池 uevent 也停了，Android 里电量不动（2026-12-07 审计）
    case "$(cat "$SYS/model" 2>/dev/null)" in ks3|ksc) return 0 ;; esac
    _sbp_st=
    for sbp_d in ${BAT_PS_DIR:-/sys/class/power_supply}/*; do
        [ "$(cat $sbp_d/type 2>/dev/null)" = Battery ] && [ -r $sbp_d/status ] && { _sbp_st=1; break; }
    done
    for sbp_d in ${BAT_PS_DIR:-/sys/class/power_supply}/*; do
        [ "$(cat $sbp_d/type 2>/dev/null)" = Battery ] && [ -w $sbp_d/uevent ] || continue
        [ "$(wc -l < $sbp_d/uevent 2>/dev/null | tr -d " ")" -ge 28 ] 2>/dev/null && continue
        _sbp_c=$(cat $sbp_d/capacity 2>/dev/null)
        case "$_sbp_c" in ''|*[!0-9]*) _sbp_c= ;; esac
        [ -n "$_sbp_c" ] && [ "$_sbp_c" -gt 100 ] 2>/dev/null && continue
        [ -n "$_sbp_st" ] && [ ! -r $sbp_d/status ] && continue
        echo change > $sbp_d/uevent 2>/dev/null
    done
    return 0
}
status_batt_write() {
    case "$1" in ''|*[!0-9]*) return 0 ;; esac
    [ "$1" -ge 0 ] && [ "$1" -le 100 ] 2>/dev/null || return 0
    _sb_chg=0; [ "$2" = 1 ] && _sb_chg=1
    _sb_p=$$; read -r _sb_p _ < /proc/self/stat 2>/dev/null || true
    { echo "battery=$1"; echo "charging=$_sb_chg"; } > "$X/ctl/batt.tmp.$_sb_p" 2>/dev/null \
        && chmod 0644 "$X/ctl/batt.tmp.$_sb_p" 2>/dev/null \
        && mv -f "$X/ctl/batt.tmp.$_sb_p" "$X/ctl/batt" 2>/dev/null \
        || rm -f "$X/ctl/batt.tmp.$_sb_p" 2>/dev/null
}
status_write() {
    status_bat_poke
    p=com.lab126.powerd
    _vt=; type vd_timeout >/dev/null 2>&1 && _vt="vd_timeout 5"
    _is_fp9967=0
    # Only KS3 / KSC bypass powerd LIPC (KPW6 also has fp9967-bl0 but relies on powerd LIPC for accurate cool/warm mixing)
    case "$(cat "$SYS/model" 2>/dev/null)" in ks3|ksc) _is_fp9967=1 ;; esac
    if [ "$_is_fp9967" = 1 ]; then
        # KS3 / KSC (5.18+ / Linux 6.6): ANY legacy lipc-get-prop to com.lab126.powerd (battLevel/isCharging/flIntensity/screenSaverTimeout)
        # can trigger powerd SIGSEGV & Upstart respawn (which resets fp9967 to 0 and ramps brightness up in a loop!).
        # Read battery, charging, and 4-channel frontlight 100% from sysfs with ZERO powerd LIPC calls.
        bat=; chg=0
        for _ps in ${BAT_PS_DIR:-/sys/class/power_supply}/*; do
            [ "$(cat "$_ps/type" 2>/dev/null)" = Battery ] || continue
            _bc=$(cat "$_ps/capacity" 2>/dev/null)
            case "$_bc" in [0-9]*) [ "$_bc" -le 100 ] && bat="$_bc" ;; esac
            case "$(cat "$_ps/status" 2>/dev/null)" in Charging|Full) chg=1 ;; esac
            [ -n "$bat" ] && break
        done
        fl=; flmax=24; warm=
        # cmd.sh fl_fp9967_apply 记下的逻辑亮度 / 暖光优先（通道值是混合过的，不能直接当 light / warmth）；
        # 硬件已经全灭而记录还亮着 = 别处改过（Kindle 那边），不用记录
        if [ -r "$W/fp9967.logical" ]; then
            read -r _lg_l _lg_w < "$W/fp9967.logical" 2>/dev/null
            _lg_b=$(cat /sys/class/backlight/fp9967-bl0/brightness 2>/dev/null)
            case "$_lg_l:$_lg_w" in [0-9]*:[0-9]*)
                if [ "$_lg_l" = 0 ] || [ "${_lg_b:-0}" != 0 ]; then fl=$_lg_l; warm=$_lg_w; fi ;;
            esac
        fi
    else
        bat=$(lipc-get-prop $p battLevel 2>/dev/null)
        chg=$(lipc-get-prop $p isCharging 2>/dev/null)
        fl=$($_vt lipc-get-prop $p flIntensity 2>/dev/null)
        flmax=$($_vt lipc-get-prop $p flMaxIntensity 2>/dev/null)
        warm=$($_vt lipc-get-prop $p currentAmberLevel 2>/dev/null)
    fi
    _has_fl=0
    if [ -n "$fl" ]; then
        _has_fl=1
    elif [ -r /sys/class/backlight/fp9967-bl0/brightness ]; then
        _has_fl=1
        _fb=$(cat /sys/class/backlight/fp9967-bl0/brightness 2>/dev/null)
        _fm=$(cat /sys/class/backlight/fp9967-bl0/max_brightness 2>/dev/null)
        case "$_fb:$_fm" in [0-9]*:[1-9]*) fl=$(( (_fb * ${flmax:-24} + _fm / 2) / _fm )) ;; esac
    else
        case "$(cat "$SYS/model" 2>/dev/null)" in
        ks3) ;;
        *)
            for _bld in /sys/class/backlight/*; do
                [ -r "$_bld/brightness" ] || continue
                _fb=$(cat "$_bld/brightness" 2>/dev/null)
                case "$_fb" in [0-9]*)
                    _has_fl=1
                    _fm=$(cat "$_bld/max_brightness" 2>/dev/null)
                    case "$_fm" in [1-9]*) fl=$(( (_fb * ${flmax:-24} + _fm / 2) / _fm )) ;; esac
                    break ;;
                esac
            done ;;
        esac
    fi
    _has_warm=0
    if [ "${HAS_WARMTH:-1}" = 0 ]; then
        warm=
    elif [ -n "$warm" ]; then
        _has_warm=1
    elif [ -r /sys/class/backlight/fp9967-bl1/brightness ]; then
        _has_warm=1
        _wb=$(cat /sys/class/backlight/fp9967-bl1/brightness 2>/dev/null)
        _wm=$(cat /sys/class/backlight/fp9967-bl1/max_brightness 2>/dev/null)
        case "$_wb:$_wm" in [0-9]*:[1-9]*) warm=$(( (_wb * 24 + _wm / 2) / _wm )) ;; esac
    fi
    wifi=$(wifi_state)
    ssid=
    if [ "$wifi" = 1 ]; then
        ssid=$(iwgetid -r 2>/dev/null | tr -d '\r\n')
        [ -n "$ssid" ] || ssid=$(vd_timeout 2 lipc-get-prop com.lab126.wifid currentEssid 2>/dev/null | tr -d '\r\n')
        case "$ssid" in ''|none|null) ssid= ;; esac
    fi
    if [ "$_is_fp9967" = 1 ]; then
        slp=
    else
        slp=$(lipc-get-prop $p screenSaverTimeout 2>/dev/null)
    fi
    lan=$(ifconfig wlan0 2>/dev/null | sed -n 's/.*inet addr:\([0-9.]*\).*/\1/p')
    [ -n "$lan" ] || lan=$(ifconfig mlan0 2>/dev/null | sed -n 's/.*inet addr:\([0-9.]*\).*/\1/p')
    [ -n "$lan" ] || lan=$(ifconfig mlan0 2>/dev/null | sed -n 's/.*inet \([0-9.]*\).*/\1/p')
    # QEMU/USB-net and some jailbreaks expose eth0 instead of wlan0.
    [ -n "$lan" ] || lan=$(ifconfig eth0 2>/dev/null | sed -n 's/.*inet addr:\([0-9.]*\).*/\1/p')
    [ -n "$lan" ] || lan=$(ifconfig eth0 2>/dev/null | sed -n 's/.*inet \([0-9.]*\).*/\1/p')
    inv=$(sed -n 's/^KFB_INVERT=//p' $X/settings 2>/dev/null)
    _sp=$$; read -r _sp _ < /proc/self/stat 2>/dev/null || true
    {
        echo "battery=${bat:-0}"; echo "charging=${chg:-0}"
        echo "light=${fl:-0}"; echo "lightmax=${flmax:-24}"; echo "warmth=${warm:-0}"
        echo "wifi=${wifi:-1}"; echo "ssid=$ssid"; echo "invert=${inv:-0}"; echo "sleep=${slp:-600}"; echo "lanip=$lan"
        # 机型 / 固件能力（vd-fwcheck 实测）：只有 PW6 有暖光（currentAmberLevel）；5.16 及更老的固件没有
        # screenSaverTimeout，自动休眠时间改不了。桌面据此隐藏色温、自动休眠设置。
        # 低内存模式（lib/settings.sh）：lowmem = 现在是否生效，lowmem_setting = 用户的选择（auto / on / off），
        # kindleui = Android 在前台时 Kindle 界面的处置（keep 只暂停 / freeze 后台进程冻住 / stop 框架停掉：返回 Kindle 要约一分钟）
        lowmem && echo "lowmem=1" || echo "lowmem=0"
        echo "lowmem_setting=${LOWMEM:-auto}"; echo "kindleui=$(kindle_ui_mode)"
        # 系统更新（桌面的“检查系统更新”和“自动更新”设置用；容器里看不到 $VD）：装的版本、按类别编的系统、
        # 自动更新方式（1 自动安装 / notify 只提醒 / 0 关闭）、只提醒时宿主发现的新版本
        echo "sysversion=$(head -1 $VD/version 2>/dev/null | tr -cd '0-9.')"; echo "imageclass=$(head -1 $VD/image-class 2>/dev/null | tr -cd 'A-Za-z0-9_-')"
        case "$(cat $VD/autoupdate 2>/dev/null)" in 0) echo "autoupdate=0" ;; notify) echo "autoupdate=notify" ;; *) echo "autoupdate=1" ;; esac
        echo "update_available=$(sed -n 's/^version=//p' $VD/update.available 2>/dev/null | head -1 | tr -cd '0-9.')"
        echo "memtotal_mb=$(awk '/^MemTotal:/{print int($2/1024)}' /proc/meminfo)"; echo "memavail_mb=$(awk '/^MemAvailable:/{print int($2/1024)}' /proc/meminfo)"
        echo "haswarmth=$_has_warm"
        [ -n "$slp" ] && echo "hassleeptime=1" || echo "hassleeptime=0"
        echo "haslight=$_has_fl"
        if [ "$(cat "$SYS/model" 2>/dev/null)" = cs ] || [ "$(cat "$SYS/model" 2>/dev/null)" = ksc ] || [ "$(cat /sys/class/graphics/fb0/bits_per_pixel 2>/dev/null)" = 32 ]; then echo "hascolor=1"; else echo "hascolor=0"; fi
        # 自动亮度：powerd 有 flAuto，而且机器上真有光线传感器才显示这个开关。
        # 传感器的判断：iio 设备里有 in_illuminance*，或者输入设备 / sensors 类里有名字带 als / lux / light 的。
        # （PW6 普通版实测没有传感器：flAuto 属性在，但没有任何这类设备。签名版 / Scribe 没有真机验证过。）
        if [ "$_is_fp9967" = 1 ]; then
            echo "haslightauto=0"
        else
            fla=$(lipc-get-prop $p flAuto 2>/dev/null); als=
            [ "$fla" = 1 ] && [ -n "${W:-}" ] && rm -f "$W/fl.auto_off"
            ls /sys/bus/iio/devices/*/in_illuminance* >/dev/null 2>&1 && als=1
            # powerd 自己的读数：alsLux >= 0 = 有传感器（没有传感器时是 -1，PW5 5.16.2 模拟器实测）
            [ -z "$als" ] && ls_l=$(lipc-get-prop $p alsLux 2>/dev/null) && [ "$ls_l" -ge 0 ] 2>/dev/null && als=1
            [ -z "$als" ] && cat /sys/class/input/*/device/name /sys/class/sensors/*/name /sys/bus/iio/devices/*/name 2>/dev/null | grep -qiE "(^|[^a-z])(als|lux|light)" && als=1
            if [ -n "$fla" ] && [ -n "$als" ]; then echo "haslightauto=1"; echo "lightauto=$fla"; else echo "haslightauto=0"; fi
        fi
        # 蓝牙翻页器桥（bt.sh）：bt=1 桥在跑，btdev=当前接管的设备
        type bt_status_lines >/dev/null 2>&1 && bt_status_lines
        # 电量统计（energy.sh）：batstart=Android 启动时 / 上次充电后的电量，batmins=过了几分钟，batdrain=每小时掉几 %
        type bat_status_lines >/dev/null 2>&1 && bat_status_lines
        # Wi-Fi 省电现在的状态（on / off，读不到就不写）和设置
        ps=$(type wifi_ps_state >/dev/null 2>&1 && wifi_ps_state); [ -n "$ps" ] && echo "wifips=$ps"
        echo "wifipsmode=${WIFI_PS:-auto}"
        if [ -e /lib/ld-linux-armhf.so.3 ]; then _vdk="$VD/bin/vdkaf"; else _vdk="$VD/bin/vdkaf-sf"; fi
        if [ -f /etc/upstart/framework.conf ] && [ -f "$VD/boot/direct-boot/enable-direct-boot.sh" ] && [ -x "$_vdk" ]; then echo "hasdirectboot=1"; else echo "hasdirectboot=0"
            # 不支持的原因给桌面看（以前开关直接不显示，用户以为找错了地方：#105 PW5 2.10.68）
            if [ ! -f /etc/upstart/framework.conf ]; then echo "directbootwhy=noframework"
            elif [ ! -f "$VD/boot/direct-boot/enable-direct-boot.sh" ]; then echo "directbootwhy=noscript"
            else echo "directbootwhy=nokaf"; fi
        fi
        if [ -f "$VD/state/direct-boot.on" ] && [ -f /etc/upstart/veradroid-boot.conf ]; then echo "directboot=1"; else echo "directboot=0"; fi
    } > "$X/ctl/status.tmp.$_sp" && mv -f "$X/ctl/status.tmp.$_sp" $X/ctl/status
    status_batt_write "$bat" "$chg"
}
