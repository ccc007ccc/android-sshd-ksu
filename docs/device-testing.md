# 设备测试与清理

当前开发环境是 WSL，优先使用 Windows 侧 `adb.exe`：

```sh
ADB=/mnt/c/code/Android/platform-tools/adb.exe
```

如果 `adb.exe` 已在 PATH 中，也可以直接使用：

```sh
adb.exe devices
```

## 推送与安装

```sh
scripts/package.sh
adb.exe devices
adb.exe push out/android-sshd.zip /data/local/tmp/android-sshd.zip
```

使用 KernelSU Manager 安装模块。若设备支持 `ksud module install`，可以显式启用脚本安装：

```sh
ANDROID_SSHD_INSTALL_MODULE=1 scripts/device-smoke.sh
```

## Smoke test

安装并重启或激活模块后：

```sh
adb.exe shell su -c 'command -v ssh; command -v sshd; command -v android-sshd'
adb.exe shell su -c 'android-sshd doctor'
adb.exe shell su -c 'android-sshd status'
adb.exe shell su -c 'sshd start'
adb.exe shell su -c 'sshd status'
adb.exe shell su -c 'ss -ltnp | grep 8022 || netstat -ltnp | grep 8022'
```

本机转发测试：

```sh
adb.exe forward tcp:2222 tcp:8022
ssh -p 2222 root@127.0.0.1
```

登录后验证 Android shell：

```sh
id
echo "$PATH"
getprop ro.product.device
cmd package list packages | head
command -v ssh
command -v sshd
```

## 必须清理

每次设备测试结束后运行：

```sh
scripts/cleanup-device.sh
```

清理脚本会执行：

- 移除 `adb forward tcp:2222`
- 停止 `sshd`
- 删除 `/data/local/tmp/android-sshd.zip`
- 删除 `/data/local/tmp/android-sshd-test-*`
- 只删除带 `ANDROID_SSHD_KSU_WRAPPER` marker 的 `/data/adb/ksu/bin/ssh`、`sshd`、`android-sshd`
- 删除 `/data/adb/android-sshd`
- 删除 `/data/adb/modules/android-sshd`

如果后续测试引入 Docker/LXC 容器或镜像，也必须在结束前删除对应测试容器和镜像。
