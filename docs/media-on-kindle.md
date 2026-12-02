# 书和媒体放在 Kindle 的大空间里（feat/media-on-kindle）

## 问题
vfat 用户分区上的机型，Android 系统盘是单个 ext4 镜像 `/mnt/base-us/veradroid-sys.img`，FAT32 单文件 ≤ 4 GB，镜像最大约 3.9 GB。
书、下载、媒体放进去就塞满（用户报告 Android 存储 91% 满、无法再扩，Kindle 侧还有 100 GB 空闲）。

## 方案
选定的目录真正放在 vfat 上 `/mnt/base-us/VeraDroid-Media/<目录>`（USB 连电脑看得见，Kindle 盘根目录下），开机时绑进 Android 的 `/data/media/0/<目录>`。
- 可选目录（白名单）：Books Download Documents Movies Music Pictures DCIM WeRead。依据：VeraHome 实际读写 `/data/media/0/{Books,Download,Pictures,DCIM}`，WeRead 是微信读书下载目录（`appdirs` 命令）。
  不碰 Fonts / KindleFonts / KindleLibrary（已有自己的绑定）、.upload（暂存）、Android/（应用私有数据）、Screensaver 等。
- 位置选在 `VeraDroid-Media/` 而不是 `veradroid/media/`：`veradroid/` 是程序目录，整包更新会把它挪成 host.bak、卸载会 `vd_prog_rm`，用户手里的老安装器还会把整个 `veradroid/` 挪进镜像。
  数据放在程序目录之外，所有这些路径都碰不到它（`vd_is_data` 只保护 logs/state/backup）。
- 绑定方式照搬已在线上跑的 Kindle 书库（KindleLibrary）：vfat 目录先绑到容器根下 `/vdmedia/<目录>`（不在 /data、/storage 下面），再只读绑到 `/data/media/0/<目录>`；
  开机完成后 `media_rw`（afterboot，紧跟 `klib_rw`）叠一层可写 bind。理由是 2026-11-13 事故：installd 递归删 `/data/media/0` 会穿过 bind。legacy 机型（3.0 / 4.1 内核，没有 setns）：不提供这个功能（`VM_NEEDS_NS=1`，`m.applicable=0`、`m.reason=nons`）。r110 门测在 PW3 / PW4 模拟器上发现两条路都走不通：符号链接风格（`VM_STYLE=link`）——Android 的 /sdcard（/storage/emulated/0）是 sdcard 守护进程（FUSE），读符号链接回 ENOSYS，应用在 /sdcard/Books 里什么都看不到；bind 风格——Android 在宿主进不去的私有挂载命名空间里，开机后叠不了可写层（`media_rw`：“mount point does not exist”），文件夹一直是只读的。要在这些机型上做，得在容器自己的挂载命名空间里完成可写层（例如开机完成后由容器里的服务重新挂载），那是以后的事。`link` 的代码留在 media.sh 里只给测试用。K49 线（PW5 等 chroot 模式、用户分区是 FAT32 的机型）门测实测可用：应用 uid 在 /sdcard/Books 里新建 / 追加 / 改名 / 建文件夹 / 改文件夹名 / 复制 / 删除都成功，宿主侧能在 VeraDroid-Media 里看到。
- vfat 没有权限/符号链接：不改 Kindle 自己挂的 `/mnt/base-us` 选项（不 remount），目录建好后 `chmod 777`（和 documents 一样），权限由 Kindle 的挂载选项决定（见门测）。
- 状态全放 vfat（`veradroid/state/media.conf|media.want|media.last`），代码在 `host/*/boot/lib/media.sh`（三条线同一份，只有 `VM_STYLE` 不同），命令 `media info|set|cancel|dismiss`。

## 用户自己选择（不强制）
- 默认全关，**老用户升级后原样不动，不自动迁移**；只有用户在 VeraHome → 存储空间 → “书和媒体放在 Kindle 空间”里按目录点“开启”才会搬。
- 新装且 Kindle 空闲 ≥ 8 GB、系统盘里的书/媒体很少时，页面上显示“建议开启”（`m.suggest=1`），仍要用户自己点；可点“不再提示”。
- 随时可“关闭”，搬回 Android 存储；镜像剩余空间放不下（需要 文件大小 + 128 MB）就拒绝并写明原因（界面先预检提示“请先扩大”，宿主开机前再检一次）。

## 迁移（绝不丢文件）
1. 点开关只记待办（`media.want`）。真正搬在**下次启动 Android 之前**（`veradroid.sh` 里 `container_start` 之前的 `media_prepare`，Android 没在运行，没有人在写）；页面提供“现在重启并搬”。
2. 清单（`media.plan.<目录>`）→ 空间预检（vfat 要给 Kindle 留 256 MB）→ 电量预检（<15% 不充电则拒绝）→ 第一遍拷贝（`.vdpart` 临时名，大小核对后改名）→ `sync` + 清页缓存 → 第二遍逐个 `cmp`（无 cmp 用 md5sum）核对大小+内容，**通过才删原件**。
3. 被打断（断电/被杀）：文件系统本身就是进度（原件在或目标在），待办还在，下次启动接着做；`.vdpart` 半截文件下次清掉；绝不覆盖已有同名文件。
4. 搬不了的文件原样留在原处，目录改名 `<目录>_in_image`（Android 里看得见），并报告个数：单文件 ≥ 4 GB、符号链接、名字含 tab/换行、拷贝/核对失败。
5. vfat 文件名：`\ : * ? " < > |`、控制字符、结尾的点和空格换成 `_`；大小写不敏感造成的重名加 `~1`；超长名拷贝失败时按第 4 条处理。无硬链接（硬链接会变成两份拷贝，只多占空间）。目标已有同名但内容不同的文件改名，不覆盖。
6. 迁完镜像里的空间由用户用现有“调整大小”缩小还给 Kindle（离线 e2fsck + resize2fs 流程不变；页面提示）。不自动缩小。

## 开机顺序与掉盘
- 绑之前 `vm_src_ok`：vfat 必须挂着、`VeraDroid-Media/.vd-media-id` 哨兵存在且与 `media.conf` 的 id 一致、目录存在且不是链接。**空目录不会被当成用户数据**。
- 不满足：不绑，目标上盖一层只读空 tmpfs（Android 里看到空的只读目录，写不进镜像），记日志。镜像里原来非空的目标目录原样挪成 `<目录>.stray-<时间>`，不删。
- 运行中 vfat 掉线（卸载/整理）：看门狗 `media_guard` 盖只读 tmpfs + 通知，不自动接回（旧挂载实例可能已失效），重启 Android 恢复。
- USB：新固件 MTP 路径 Android 被冻结，不写；老固件大容量存储路径 `usb_switch` 走 `do_stop`，容器退出、绑定随之消失，拔线后点启动恢复。
- 开机前后核对 `VeraDroid-Media/<目录>` 的文件个数，少了大声记（`veradroid/logs/MEDIA-LOSS.log`），只报警不动文件。

## 卸载 / 重装 / 回收 / 备份
- 卸载：程序目录之外的 `VeraDroid-Media` 一个字节都不动（`un_clean` 只写日志）；`media.conf` 在 `veradroid/state`（卸载保留），重装后用户的开关和数据自动接上。
- 回收（reclaim）只清自己建的系统部分，不读不动 `VeraDroid-Media`；整包更新/备份（`vd_user_keep`、`user-backup`）只看 `veradroid/` 和 documents，不会重复备份这些大文件。
- 镜像里留下的 `<目录>_in_image`、`*.stray-*` 是用户数据，卸载时随 `media-keep` 一起按原流程保留。

## 风险与回退
- 回退：在页面关闭对应开关（搬回），或直接把 `VeraDroid-Media/<目录>` 里的文件用电脑拷走；`media.conf` 的 `on=` 清空即完全不再绑定。老版本宿主不认识这些文件，也不会动它们（只是不绑）。
- 风险：vfat 的权限由 Kindle 挂载选项决定（应用能否创建/删除）、`/sdcard`（`storage/emulated/0`）是否能看到绑定、媒体扫描、vfat 的 2 秒时间精度、大目录核对耗时（每个 GB 约十几秒）。这些必须在模拟器上验证，见测试清单。
- ext4 用户盘机型（PW6 5.15 等无镜像）和 exfat：`m.applicable=0`，页面不显示，主机侧一律跳过。
