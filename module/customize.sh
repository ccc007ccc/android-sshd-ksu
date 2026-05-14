#!/system/bin/sh
MODDIR="${MODPATH:-${0%/*}}"
ANDROID_SSHD="$MODDIR/android-sshd"
ANDROID_SSHD_DATA="/data/adb/android-sshd"
ANDROID_SSHD_HOME_ROOT="/data/local/android-sshd"
export ANDROID_SSHD ANDROID_SSHD_DATA ANDROID_SSHD_HOME_ROOT

print_msg() {
    if command -v ui_print >/dev/null 2>&1; then
        ui_print "$1"
    else
        printf '%s\n' "$1"
    fi
}

mkdir -p "$ANDROID_SSHD_DATA" "$ANDROID_SSHD_DATA/config" "$ANDROID_SSHD_DATA/hostkeys" "$ANDROID_SSHD_HOME_ROOT/home/root/.ssh" "$ANDROID_SSHD_DATA/run" "$ANDROID_SSHD_DATA/log" "$ANDROID_SSHD_DATA/tmp" 2>/dev/null || true
chmod 0700 "$ANDROID_SSHD_HOME_ROOT" "$ANDROID_SSHD_HOME_ROOT/home" "$ANDROID_SSHD_HOME_ROOT/home/root" "$ANDROID_SSHD_HOME_ROOT/home/root/.ssh" 2>/dev/null || true
chmod 0755 "$MODDIR/service.sh" "$MODDIR/uninstall.sh" 2>/dev/null || true
chmod 0755 "$ANDROID_SSHD/bin"/* 2>/dev/null || true

if [ -x "$ANDROID_SSHD/bin/android-sshd-ctl.sh" ]; then
    "$ANDROID_SSHD/bin/android-sshd-ctl.sh" init >/dev/null 2>&1 || true
fi

print_msg "Android SSHD: installed module files."
print_msg "Android SSHD: OpenSSH provider assets are included in android-sshd/bin."
print_msg "Android SSHD: use WebUI or android-sshd set-password before enabling autostart."
