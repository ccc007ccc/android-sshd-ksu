# Android SSHD KernelSU 模块

Android SSHD 是一个面向 KernelSU 的 Android 主机 SSH 服务模块。目标是在手机上提供可控的 `sshd`，SSH 登录后进入 Android shell 环境，PATH 包含常用 Android 命令目录，并在 `/data/adb/ksu/bin` 暴露 `ssh`、`sshd`、`android-sshd` 命令。

## 功能

- KernelSU 模块布局：`module.prop`、`customize.sh`、`service.sh`、`uninstall.sh`、`webroot/`。
- WebUI：查看状态、启动/停止/重启、修改端口和监听地址、修改密码、切换自启、查看日志和诊断。
- WebUI 启动隔离：`service.sh` 会启动模块侧 supervisor，WebUI 只提交 start/stop/restart 请求，由 service 上下文执行 daemon 启停，避免后台 WebUI 后 SSH 被 App freezer 冻结。
- Android shell 环境：`ANDROID_ROOT`、`ANDROID_DATA`、`EXTERNAL_STORAGE`、`SHELL`、`HOME`、`PATH`。
- 命令包装器：安装到 `/data/adb/ksu/bin/ssh`、`/data/adb/ksu/bin/sshd`、`/data/adb/ksu/bin/android-sshd`。
- 测试清理脚本：设备验证后删除端口转发、临时 zip、测试状态和 wrapper。

## SSH provider 资产

项目默认使用 `provider/openssh-android` 构建 Android arm64 OpenSSH provider；源码目录缺失时，`scripts/build-openssh-provider.sh` 会 clone `ccc007ccc/openssh-android` 并应用 `patches/openssh-android-ksu.patch`。产物放到：

```text
assets/arm64-v8a/bin/sshd
assets/arm64-v8a/bin/sshd-session
assets/arm64-v8a/bin/sshd-auth
assets/arm64-v8a/bin/ssh-keygen
assets/arm64-v8a/bin/ssh
```

来源、构建参数、本地适配补丁状态和 SHA256 记录在：

```text
assets/arm64-v8a/PROVENANCE.md
```

如果后续要替换 provider，`scripts/verify-assets.sh` 仍支持 Dropbear、OpenSSH 或自定义 daemon 布局；缺少可用 provider 资产时，`scripts/package.sh` 会明确失败。

## 构建

如果使用本项目内的 OpenSSH fork 作为 provider，先构建 Android arm64 资产：

```sh
scripts/build-openssh-provider.sh
```

再构建 WebUI 和模块 zip：

```sh
npm --prefix webui install
npm --prefix webui run build
scripts/verify-assets.sh
scripts/package.sh
```

输出：

```text
out/android-sshd/
out/android-sshd.zip
```

## 使用

安装模块后，在 root shell 中：

```sh
android-sshd status
android-sshd set-password
android-sshd set-port 8022
android-sshd set-listen 0.0.0.0
sshd start
sshd status
```

WebUI 会调用：

```text
/data/adb/modules/android-sshd/android-sshd/bin/android-sshd-webui-api.sh
```

默认连接方式：

```sh
adb.exe forward tcp:2222 tcp:8022
ssh -p 2222 root@127.0.0.1
```

WebUI 会尽量显示设备本地检测到的局域网 IPv4 连接命令；真实公网 IP 受 NAT、热点、蜂窝网络和路由器配置影响，模块不会静默访问第三方服务查询，需要用户手动确认。

更多命令见 `docs/runtime-usage.md`，设备验证和清理见 `docs/device-testing.md`，可复现构建见 `docs/reproducible-build.md`，安全说明见 `docs/security.md`。
