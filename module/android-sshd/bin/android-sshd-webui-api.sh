#!/system/bin/sh
SCRIPT_DIR="$(CDPATH= cd "$(dirname "$0")" 2>/dev/null && pwd)"
ANDROID_SSHD="${ANDROID_SSHD:-$(CDPATH= cd "$SCRIPT_DIR/.." 2>/dev/null && pwd)}"
export ANDROID_SSHD
exec "$SCRIPT_DIR/android-sshd-ctl.sh" api "$@"
