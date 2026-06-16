#!/system/bin/sh
MODDIR="${0%/*}"
ANDROID_SSHD="${ANDROID_SSHD:-$MODDIR/android-sshd}"
ANDROID_SSHD_DATA="${ANDROID_SSHD_DATA:-/data/adb/android-sshd}"
PATH=/system/bin:/system/xbin:/vendor/bin:/product/bin:/odm/bin:/system_ext/bin:/data/adb/magisk:$PATH
export ANDROID_SSHD ANDROID_SSHD_DATA PATH

if [ -x "$ANDROID_SSHD/bin/android-sshd-ctl.sh" ]; then
    "$ANDROID_SSHD/bin/android-sshd-ctl.sh" supervisor-stop >/dev/null 2>&1 || true
    "$ANDROID_SSHD/bin/android-sshd-ctl.sh" stop-direct >/dev/null 2>&1 || true
    "$ANDROID_SSHD/bin/android-sshd-ctl.sh" remove-wrappers >/dev/null 2>&1 || true
fi

rm -rf "$ANDROID_SSHD_DATA/run" "$ANDROID_SSHD_DATA/tmp" 2>/dev/null || true
mkdir -p "$ANDROID_SSHD_DATA/config" "$ANDROID_SSHD_DATA/hostkeys" "$ANDROID_SSHD_DATA/home" 2>/dev/null || true
