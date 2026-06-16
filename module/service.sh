#!/system/bin/sh
MODDIR="${0%/*}"
ANDROID_SSHD="${ANDROID_SSHD:-$MODDIR/android-sshd}"
ANDROID_SSHD_DATA="${ANDROID_SSHD_DATA:-/data/adb/android-sshd}"
PATH=/system/bin:/system/xbin:/vendor/bin:/product/bin:/odm/bin:/system_ext/bin:/data/adb/magisk:$PATH
export ANDROID_SSHD ANDROID_SSHD_DATA PATH

if [ -x "$ANDROID_SSHD/bin/android-sshd-ctl.sh" ]; then
    "$ANDROID_SSHD/bin/android-sshd-ctl.sh" init >/dev/null 2>&1 || true
    "$ANDROID_SSHD/bin/android-sshd-ctl.sh" supervisor-start >> "$ANDROID_SSHD_DATA/log/service-start.log" 2>&1 || true
    if [ -r "$ANDROID_SSHD/bin/android-sshd-env.sh" ]; then
        . "$ANDROID_SSHD/bin/android-sshd-env.sh"
    fi
    autostart="$(sed -n 's/^ANDROID_SSHD_AUTOSTART=//p' "$ANDROID_SSHD_CONFIG" 2>/dev/null | tail -n 1)"
    if [ "$autostart" = "1" ]; then
        "$ANDROID_SSHD/bin/android-sshd-ctl.sh" start-direct >> "$ANDROID_SSHD_DATA/log/service-start.log" 2>&1 &
    fi
fi
