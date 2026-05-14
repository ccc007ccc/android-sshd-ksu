# OpenSSH Android provider provenance

- Source repository: https://github.com/ccc007ccc/openssh-android
- Source commit: cf6c0b3b94cdc223f1b8be1ef2d93e993af5d976
- Source tree status: modified
- Patch file: patches/openssh-android-ksu.patch
- Target: aarch64-linux-android23
- NDK: /home/ccc007/Android/android-ndk-r27d
- Configure flags: --host=aarch64-linux-android --build=x86_64-pc-linux-gnu --prefix=/data/adb/modules/android-sshd/android-sshd --sbindir=/data/adb/modules/android-sshd/android-sshd/bin --bindir=/data/adb/modules/android-sshd/android-sshd/bin --libexecdir=/data/adb/modules/android-sshd/android-sshd/bin --sysconfdir=/data/adb/android-sshd/config --with-privsep-path=/data/adb/android-sshd/empty --with-privsep-user=root --without-openssl --without-zlib-version-check --disable-security-key
- Required binaries: ssh sshd ssh-keygen sshd-session sshd-auth
- Generated at: 2026-05-14T12:49:26Z

## Source tree changes

-  M Makefile.in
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
- ?? android-sshd-auth.c
- ?? android-sshd-auth.h

## SHA256

493f0a8e6ff2fcbe0d1e783f6d0bf1f2c3e781e8de0b0a9f60e5cc1a842d0111  ssh
2bdc7d4b465d8c0222db95c083917d392c5ddc5ae299a7cfb0aecabc52ad0e5f  sshd
66c65c195dbc25c385cf85ffb284b4ccc792b3f651c9d7ec6a56ba58af7c0dbd  ssh-keygen
50589d53bdc75e3138660dc61227988c3283fa81019a2230519a2e4a998dc1e4  sshd-session
be7e95533c2d517c1b442c3f6cfe03732803b24895d4da7974b11748e8b85071  sshd-auth
