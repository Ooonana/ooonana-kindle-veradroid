#!/bin/sh
# KUAL 菜单“卸载 VeraDroid”：Android 起不来（开机卡住）时也能卸载，不用先进 Android、不用 USB 拷文件。
# 和书库入口 veradroid/VeraDroid-Uninstall.sh 是同一个流程（先说明，10 秒后、2 分钟内再点一次才卸；Kindle 的书和设置不动，
# Android 里的书留在 veradroid/backup/media-keep）。卸载脚本自己会先结束还在启动的 Android，不等它。
PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH; export PATH
trap '' PIPE HUP
VD=/mnt/base-us/veradroid
if [ "$(id -u 2>/dev/null)" != 0 ]; then
    for su in /var/local/kmc/bin/su /usr/bin/su /bin/su; do
        [ -x "$su" ] || continue
        "$su" -c "sh '$0'" </dev/null && exit 0
    done
    eips 1 2 "VeraDroid: root needed (is the jailbreak active?)" >/dev/null 2>&1; sleep 6; exit 1
fi
if [ -f $VD/VeraDroid-Uninstall.sh ]; then
    cd / && exec sh $VD/VeraDroid-Uninstall.sh
fi
mkdir -p $VD/logs 2>/dev/null; echo "[$(date '+%F %T')] KUAL uninstall: no $VD/VeraDroid-Uninstall.sh" >> $VD/logs/start.log 2>/dev/null
eips -c >/dev/null 2>&1; eips 1 2 "VeraDroid is not installed (or already removed)." >/dev/null 2>&1; sleep 6
exit 0
