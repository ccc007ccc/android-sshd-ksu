# OpenSSH Android provider provenance

- Source repository: https://github.com/ccc007ccc/openssh-android
- Source commit: cf6c0b3b94cdc223f1b8be1ef2d93e993af5d976
- Source tree status: modified
- Patch file: patches/openssh-android-ksu.patch
- Target: aarch64-linux-android23
- NDK: /home/ccc007/Android/android-ndk-r27d
- Configure flags: --host=aarch64-linux-android --build=x86_64-pc-linux-gnu --prefix=/data/adb/modules/android-sshd/android-sshd --sbindir=/data/adb/modules/android-sshd/android-sshd/bin --bindir=/data/adb/modules/android-sshd/android-sshd/bin --libexecdir=/data/adb/modules/android-sshd/android-sshd/bin --sysconfdir=/data/adb/android-sshd/config --with-privsep-path=/data/adb/android-sshd/empty --with-privsep-user=root --without-openssl --without-zlib-version-check --disable-security-key
- Required binaries: ssh sshd ssh-keygen sshd-session sshd-auth
- Generated at: 2026-05-14T15:29:37Z

## Source tree changes

-  M Makefile.in
-  A android-sshd-auth.c
-  A android-sshd-auth.h
-  M auth.c
-  M configure.ac
-  M includes.h
-  M openbsd-compat/explicit_bzero.c
-  M openbsd-compat/getrrsetbyname.c
-  M openbsd-compat/xcrypt.c
-  M readconf.c
-  M session.c
-  M sshconnect.c
-  M sshd-auth.c
-  M sshd-session.c
-  M sshd.c
-  M uidswap.c

## SHA256

493f0a8e6ff2fcbe0d1e783f6d0bf1f2c3e781e8de0b0a9f60e5cc1a842d0111  ssh
2bdc7d4b465d8c0222db95c083917d392c5ddc5ae299a7cfb0aecabc52ad0e5f  sshd
66c65c195dbc25c385cf85ffb284b4ccc792b3f651c9d7ec6a56ba58af7c0dbd  ssh-keygen
ef0dd6cff5120a517891d2599832b7c9ffd2a23e1b4a061e88ec8c9f992001fc  sshd-session
44b887671be4fa0ef8c9eacd2529072a91a4906e54be5727384ed4a1357df131  sshd-auth
