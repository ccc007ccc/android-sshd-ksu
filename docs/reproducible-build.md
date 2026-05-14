# 可复现构建

本项目公开仓库包含两部分：

- KernelSU 模块源码、WebUI、打包脚本。
- OpenSSH Android/KSU 适配补丁：`patches/openssh-android-ksu.patch`。

`assets/arm64-v8a/bin/` 中的二进制是由 `provider/openssh-android` 加补丁后交叉编译生成，来源和 SHA256 记录在 `assets/arm64-v8a/PROVENANCE.md`。

## 环境

- Linux 或 WSL
- Android NDK r27d，默认路径：`/home/ccc007/Android/android-ndk-r27d`
- Node.js/npm
- `git`
- 可选：`zip`；没有时 `scripts/package.sh` 会使用 Python 3 生成 zip

如果 NDK 不在默认位置：

```sh
export ANDROID_NDK_HOME=/path/to/android-ndk-r27d
```

## 从源码重建 provider

```sh
scripts/build-openssh-provider.sh
```

当 `provider/openssh-android` 不存在时，脚本会：

1. clone `https://github.com/ccc007ccc/openssh-android.git`
2. 应用 `patches/openssh-android-ksu.patch`
3. 使用 Android NDK 编译 `ssh`、`sshd`、`ssh-keygen`、`sshd-session`、`sshd-auth`
4. 写入 `assets/arm64-v8a/PROVENANCE.md`
5. 运行 `scripts/verify-assets.sh`

## 构建模块 zip

```sh
npm --prefix webui install
scripts/package.sh
```

输出：

```text
out/android-sshd.zip
```

## 设备回归

WSL 中使用 Windows `adb.exe`：

```sh
scripts/device-smoke.sh
```

脚本会安装模块、设置临时测试密码、启动 SSHD、通过 `adb forward` 执行 `root@127.0.0.1` 登录测试，并在退出时清理设备残留。
