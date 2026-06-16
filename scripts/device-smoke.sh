#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ -z "${ADB:-}" ]]; then
  if command -v adb >/dev/null 2>&1; then
    ADB=adb
  elif command -v adb.exe >/dev/null 2>&1; then
    ADB=adb.exe
  else
    ADB=adb
  fi
fi
ZIP_PATH="${1:-$ROOT/out/android-sshd.zip}"
REMOTE_ZIP="/data/local/tmp/android-sshd.zip"
REMOTE_SCRIPT="/data/local/tmp/android-sshd-device-smoke.sh"
LOCAL_SCRIPT="$(mktemp)"
KNOWN_HOSTS="$(mktemp)"
TEST_PASSWORD="${ANDROID_SSHD_TEST_PASSWORD:-AndroidSshdTest123}"

cleanup() {
  rc=$?
  ADB="$ADB" "$ROOT/scripts/cleanup-device.sh" >/dev/null 2>&1 || true
  rm -f "$LOCAL_SCRIPT" "$KNOWN_HOSTS"
  exit "$rc"
}
trap cleanup EXIT

[[ -f "$ZIP_PATH" ]] || { printf 'device-smoke: zip not found: %s\n' "$ZIP_PATH" >&2; exit 1; }

cat > "$LOCAL_SCRIPT" <<'SH'
#!/system/bin/sh
set -u

fail() {
  printf 'FAIL: %s\n' "$1" >&2
  exit 1
}

PATH=/data/adb/ksu/bin:$PATH
export PATH
TEST_PASSWORD="__ANDROID_SSHD_TEST_PASSWORD__"
CTL=/data/adb/modules/android-sshd/android-sshd/bin/android-sshd-ctl.sh

if [ ! -f "$CTL" ] && [ -d /data/adb/modules_update/android-sshd ]; then
  mkdir -p /data/adb/modules || fail 'mkdir modules'
  rm -rf /data/adb/modules/android-sshd
  cp -R /data/adb/modules_update/android-sshd /data/adb/modules/android-sshd || fail 'activate staged module'
fi

[ -f "$CTL" ] || fail 'control script missing'
chmod 0755 /data/adb/modules/android-sshd/customize.sh /data/adb/modules/android-sshd/service.sh /data/adb/modules/android-sshd/uninstall.sh /data/adb/modules/android-sshd/android-sshd/bin/* 2>/dev/null || true
"$CTL" init || fail 'init module'

printf 'commands:\n'
PATH=/data/adb/ksu/bin:$PATH command -v ssh || true
PATH=/data/adb/ksu/bin:$PATH command -v sshd || true
PATH=/data/adb/ksu/bin:$PATH command -v android-sshd || true

ANDROID_SSHD_PASSWORD="$TEST_PASSWORD" /data/adb/ksu/bin/android-sshd set-password || fail 'set password'
/data/adb/ksu/bin/android-sshd set-port 8022 || fail 'set port'
/data/adb/ksu/bin/android-sshd doctor || fail 'doctor'
/data/adb/ksu/bin/sshd start || fail 'start sshd'
/data/adb/ksu/bin/sshd status || true
(ss -ltnp 2>/dev/null || netstat -ltnp 2>/dev/null || true) | grep 8022 || true
sshd_pid="$(cat /data/adb/android-sshd/run/sshd.pid 2>/dev/null | tr -d ' \r\n')"
if [ -n "$sshd_pid" ] && [ -r "/proc/$sshd_pid/stat" ]; then
  stat_line="$(cat "/proc/$sshd_pid/stat" 2>/dev/null || true)"
  stat_tail="${stat_line#*) }"
  set -- $stat_tail
  daemon_session="${4:-}"
  printf 'daemon pid=%s session=%s\n' "$sshd_pid" "${daemon_session:-unknown}"
  printf 'daemon cgroup:\n'
  cat "/proc/$sshd_pid/cgroup" 2>/dev/null || true
  if cat "/proc/$sshd_pid/cgroup" 2>/dev/null | grep -E 'uid_[0-9]+|pid_[0-9]+|frozen|freeze|/apps' >/dev/null; then
    printf 'WARNING: daemon may still be in an app/freezer cgroup; verify WebUI background behavior manually.\n' >&2
  fi
else
  printf 'daemon cgroup check: skipped; pid file unreadable.\n' >&2
fi
SH
python3 - "$LOCAL_SCRIPT" "$TEST_PASSWORD" <<'PY'
from pathlib import Path
import sys
path = Path(sys.argv[1])
password = sys.argv[2]
path.write_text(path.read_text().replace('__ANDROID_SSHD_TEST_PASSWORD__', password))
PY

ADB="$ADB" "$ROOT/scripts/cleanup-device.sh"
"$ADB" push "$ZIP_PATH" "$REMOTE_ZIP"
"$ADB" push "$LOCAL_SCRIPT" "$REMOTE_SCRIPT"
"$ADB" shell "su -c 'ksud module install $REMOTE_ZIP'"
"$ADB" shell "su -c 'sh $REMOTE_SCRIPT'"
"$ADB" forward tcp:2222 tcp:8022

if command -v sshpass >/dev/null 2>&1; then
  login_output="$(sshpass -p "$TEST_PASSWORD" ssh \
    -p 2222 \
    -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile="$KNOWN_HOSTS" \
    -o ConnectTimeout=8 \
    root@127.0.0.1 \
    'pwd; id; echo HOME=$HOME; echo SHELL=$SHELL; echo ANDROID_ROOT=$ANDROID_ROOT; echo ANDROID_DATA=$ANDROID_DATA; echo PATH=$PATH; command -v ssh; command -v sshd; getprop ro.build.version.release; cmd package list packages | sed -n "1,3p"' 2>&1)"
  printf '%s\n' "$login_output"
  if printf '%s\n' "$login_output" | grep -E 'getcwd|symlink-hook|shell-init' >/dev/null; then
    printf 'device-smoke: login shell emitted cwd errors\n' >&2
    exit 1
  fi
else
  printf 'device-smoke: sshpass missing; skipped password login check after daemon start.\n'
fi

printf 'device-smoke: passed. Cleanup will run now.\n'
