# 运行说明

## 数据目录

模块 payload：

```text
/data/adb/modules/android-sshd/android-sshd
```

可变数据：

```text
/data/adb/android-sshd/config/config.env
/data/adb/android-sshd/config/password.hash
/data/adb/android-sshd/hostkeys/
/data/local/android-sshd/home/root/.ssh/authorized_keys
/data/adb/android-sshd/run/sshd.pid
/data/adb/android-sshd/log/sshd.log
```

## 命令

### android-sshd

```sh
android-sshd status
android-sshd start
android-sshd stop
android-sshd restart
android-sshd set-port 8022
ANDROID_SSHD_PASSWORD='new-password' android-sshd set-password
android-sshd set-autostart 1
android-sshd set-autostart 0
android-sshd doctor
android-sshd logs
```

`set-password` 只从 `ANDROID_SSHD_PASSWORD` 读取密码，避免密码出现在命令行参数中。

### sshd

`sshd` 是服务控制 wrapper，不直接暴露 provider 原生命令行：

```sh
sshd start
sshd stop
sshd restart
sshd status
sshd foreground
```

`foreground` 可用于 Dropbear 和 OpenSSH provider 调试；OpenSSH 会以 `sshd -D -e -f <config>` 前台运行。

### ssh

`ssh` wrapper 会 source Android SSHD 环境，然后执行 provider 客户端：

- OpenSSH provider：`/data/adb/modules/android-sshd/android-sshd/bin/ssh`
- Dropbear provider：`/data/adb/modules/android-sshd/android-sshd/bin/dbclient`

## 默认配置

```sh
ANDROID_SSHD_PORT=8022
ANDROID_SSHD_LISTEN=0.0.0.0
ANDROID_SSHD_ACCOUNT=root
ANDROID_SSHD_HOME=/data/local/android-sshd/home/root
ANDROID_SSHD_WORKDIR=/
ANDROID_SSHD_SHELL=auto
ANDROID_SSHD_AUTOSTART=0
ANDROID_SSHD_PROVIDER=auto
```

运行时配置文件位于：

```text
/data/adb/android-sshd/config/config.env
```

## Android shell 环境

登录 shell 默认优先使用设备上可执行的 `bash`（例如 `/data/adb/ksu/bin/bash` 或 `/system_ext/bin/bash`），不存在时回退到 `/system/bin/sh`；环境包含：

```sh
ANDROID_ROOT=/system
ANDROID_DATA=/data
ANDROID_STORAGE=/storage
EXTERNAL_STORAGE=/sdcard
SHELL=/data/adb/ksu/bin/bash、/system_ext/bin/bash 或 /system/bin/sh
HOME=/data/local/android-sshd/home/root
PWD=/
TMPDIR=/data/local/tmp
PATH=/data/adb/ksu/bin:/data/adb/modules/android-sshd/android-sshd/bin:/system/bin:/system/xbin:/vendor/bin:/product/bin:/odm/bin:/system_ext/bin:/apex/com.android.runtime/bin:/apex/com.android.art/bin:/data/adb/magisk:$PATH
```

验证登录 shell：

```sh
id
echo "$PATH"
getprop ro.product.device
cmd package list packages | head
command -v ssh
command -v sshd
```
