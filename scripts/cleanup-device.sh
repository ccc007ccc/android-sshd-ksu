#!/usr/bin/env bash
set -euo pipefail

if [[ -z "${ADB:-}" ]]; then
  if command -v adb >/dev/null 2>&1; then
    ADB=adb
  elif command -v adb.exe >/dev/null 2>&1; then
    ADB=adb.exe
  else
    ADB=adb
  fi
fi
REMOTE_SCRIPT="/data/local/tmp/android-sshd-cleanup.sh"
LOCAL_SCRIPT="$(mktemp)"

cleanup_local() {
  rm -f "$LOCAL_SCRIPT"
}
trap cleanup_local EXIT

cat > "$LOCAL_SCRIPT" <<'SH'
#!/system/bin/sh
PATH=/data/adb/ksu/bin:$PATH
export PATH

/data/adb/ksu/bin/android-sshd stop >/dev/null 2>&1 || android-sshd stop >/dev/null 2>&1 || true
/data/adb/ksu/bin/sshd stop >/dev/null 2>&1 || true
rm -f /data/local/tmp/android-sshd.zip
rm -f /data/local/tmp/android-sshd-device-smoke.sh
rm -rf /data/local/tmp/android-sshd-test-*
for f in /data/adb/ksu/bin/ssh /data/adb/ksu/bin/sshd /data/adb/ksu/bin/android-sshd; do
  if [ -r "$f" ] && grep -q ANDROID_SSHD_KSU_WRAPPER "$f" 2>/dev/null; then
    rm -f "$f"
  fi
done
rm -rf /data/adb/android-sshd
rm -rf /data/local/android-sshd
rm -rf /data/adb/modules/android-sshd
rm -rf /data/adb/modules_update/android-sshd
rm -f /data/local/tmp/android-sshd-cleanup.sh
SH

"$ADB" forward --remove tcp:2222 >/dev/null 2>&1 || true
"$ADB" push "$LOCAL_SCRIPT" "$REMOTE_SCRIPT" >/dev/null
"$ADB" shell "su -c 'sh $REMOTE_SCRIPT'"

printf 'cleanup-device: android-sshd test residue removed.\n'
