#!/system/bin/sh

android_sshd_default_shell() {
    for shell_path in /data/adb/ksu/bin/bash /system/bin/bash /system/xbin/bash /vendor/bin/bash /vendor/xbin/bash /product/bin/bash /odm/bin/bash /system_ext/bin/bash; do
        [ -x "$shell_path" ] && { printf '%s\n' "$shell_path"; return 0; }
    done
    printf '%s\n' /system/bin/sh
}

ANDROID_SSHD="${ANDROID_SSHD:-/data/adb/modules/android-sshd/android-sshd}"
ANDROID_SSHD_MODULE="${ANDROID_SSHD_MODULE:-/data/adb/modules/android-sshd}"
ANDROID_SSHD_DATA="${ANDROID_SSHD_DATA:-/data/adb/android-sshd}"
ANDROID_SSHD_HOME_ROOT="${ANDROID_SSHD_HOME_ROOT:-/data/local/android-sshd}"
ANDROID_SSHD_CONFIG_DIR="${ANDROID_SSHD_CONFIG_DIR:-$ANDROID_SSHD_DATA/config}"
ANDROID_SSHD_HOSTKEY_DIR="${ANDROID_SSHD_HOSTKEY_DIR:-$ANDROID_SSHD_DATA/hostkeys}"
ANDROID_SSHD_HOME="${ANDROID_SSHD_HOME:-$ANDROID_SSHD_HOME_ROOT/home/root}"
ANDROID_SSHD_WORKDIR="${ANDROID_SSHD_WORKDIR:-/}"
ANDROID_SSHD_RUN="${ANDROID_SSHD_RUN:-$ANDROID_SSHD_DATA/run}"
ANDROID_SSHD_LOG_DIR="${ANDROID_SSHD_LOG_DIR:-$ANDROID_SSHD_DATA/log}"
ANDROID_SSHD_TMP="${ANDROID_SSHD_TMP:-$ANDROID_SSHD_DATA/tmp}"
ANDROID_SSHD_CONFIG="${ANDROID_SSHD_CONFIG:-$ANDROID_SSHD_CONFIG_DIR/config.env}"
ANDROID_SSHD_PASSWORD_FILE="${ANDROID_SSHD_PASSWORD_FILE:-$ANDROID_SSHD_CONFIG_DIR/password.hash}"
ANDROID_SSHD_PID_FILE="${ANDROID_SSHD_PID_FILE:-$ANDROID_SSHD_RUN/sshd.pid}"
ANDROID_SSHD_LOG="${ANDROID_SSHD_LOG:-$ANDROID_SSHD_LOG_DIR/sshd.log}"
ANDROID_SSHD_SHELL="${ANDROID_SSHD_SHELL:-$(android_sshd_default_shell)}"

export ANDROID_ROOT="${ANDROID_ROOT:-/system}"
export ANDROID_DATA="${ANDROID_DATA:-/data}"
export ANDROID_STORAGE="${ANDROID_STORAGE:-/storage}"
export EXTERNAL_STORAGE="${EXTERNAL_STORAGE:-/sdcard}"
export SHELL="$ANDROID_SSHD_SHELL"
export HOME="$ANDROID_SSHD_HOME"
export TMPDIR="${TMPDIR:-/data/local/tmp}"

ANDROID_SSHD_ANDROID_PATH="/data/adb/ksu/bin:$ANDROID_SSHD/bin:/system/bin:/system/xbin:/vendor/bin:/product/bin:/odm/bin:/system_ext/bin:/apex/com.android.runtime/bin:/apex/com.android.art/bin:/data/adb/magisk"
PATH="$ANDROID_SSHD_ANDROID_PATH${PATH:+:$PATH}"
export PATH

if [ -d "$ANDROID_SSHD/lib" ]; then
    LD_LIBRARY_PATH="$ANDROID_SSHD/lib:${LD_LIBRARY_PATH:-}"
    export LD_LIBRARY_PATH
fi

export ANDROID_SSHD ANDROID_SSHD_MODULE ANDROID_SSHD_DATA ANDROID_SSHD_HOME_ROOT ANDROID_SSHD_CONFIG_DIR ANDROID_SSHD_HOSTKEY_DIR ANDROID_SSHD_HOME ANDROID_SSHD_WORKDIR ANDROID_SSHD_RUN ANDROID_SSHD_LOG_DIR ANDROID_SSHD_TMP ANDROID_SSHD_CONFIG ANDROID_SSHD_PASSWORD_FILE ANDROID_SSHD_PID_FILE ANDROID_SSHD_LOG ANDROID_SSHD_SHELL
