# 安全说明

## 默认不自启

模块默认 `ANDROID_SSHD_AUTOSTART=0`。在配置密码或 authorized_keys 前，不应开启自启，避免安装后直接暴露 SSH。

## 密码处理

WebUI 修改密码时使用 KernelSU：

```ts
exec(command, { env: { ANDROID_SSHD_PASSWORD: password } })
```

密码不会作为命令行参数传入。后端读取后立即 unset，并把 salted hash 写入：

```text
/data/adb/android-sshd/config/password.hash
```

文件权限设置为 `0600`。

本项目内的 OpenSSH provider 会在 Android 构建中启用模块账号适配：只接受 `ANDROID_SSHD_ACCOUNT` 指定的虚拟账号，并校验 `/data/adb/android-sshd/config/password.hash`。stock Dropbear/OpenSSH 在 Android host 上的密码认证取决于 provider 的实现；打包后仍必须在设备上验证密码登录。

## 端口暴露

默认端口是 `8022`。WebUI 允许设置 `1-65535`，因为模块以 root 权限运行；但低于 `1024` 的特权端口更容易被误暴露，只建议在可信网络或 adb forward 场景使用。

## Host keys

host key 存放在：

```text
/data/adb/android-sshd/hostkeys/
```

OpenSSH provider 默认生成 Ed25519 host key。普通卸载会保留配置、host key 和 home；测试清理脚本会删除 `/data/adb/android-sshd` 和 `/data/local/android-sshd`。

## Authorized keys

OpenSSH 配置会设置 `StrictModes no`，因为 Android 的 `/data` 路径权限和传统 Linux home 目录不同，默认 strict mode 可能拒绝 `/data/local/android-sshd/home/root/.ssh/authorized_keys`。模块仍会把配置、host key、home 和 `.ssh` 目录限制为 root 可写。

## Wrapper 清理

`/data/adb/ksu/bin` 中的 wrapper 都带 marker：

```text
ANDROID_SSHD_KSU_WRAPPER
```

卸载和测试清理只删除带该 marker 的文件，避免误删用户自己放置的 `ssh` 或 `sshd`。

## 资产来源

第三方二进制必须在 `assets/arm64-v8a/PROVENANCE.md` 记录：

- provider 名称和版本
- 下载或构建来源
- 构建参数
- 许可证
- SHA-256

来源不明或许可证不清楚的二进制不要提交，也不要推送到公开仓库。
