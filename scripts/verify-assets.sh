#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ASSET_DIR="${ANDROID_SSHD_ASSET_DIR:-$ROOT/assets/arm64-v8a}"
BIN_DIR="$ASSET_DIR/bin"
PROVENANCE="$ASSET_DIR/PROVENANCE.md"

fail() {
  printf 'verify-assets: %s\n' "$1" >&2
  exit 1
}

require_exec() {
  local path="$1"
  [[ -f "$path" ]] || fail "missing $(realpath --relative-to="$ROOT" "$path" 2>/dev/null || printf '%s' "$path")"
  [[ -x "$path" ]] || fail "not executable: $(realpath --relative-to="$ROOT" "$path" 2>/dev/null || printf '%s' "$path")"
}

check_arch() {
  local path="$1"
  local info
  if ! command -v file >/dev/null 2>&1; then
    return 0
  fi
  info="$(file "$path")"
  case "$info" in
    *"ARM aarch64"*|*"ARM64"*|*"aarch64"*) ;;
    *) fail "not an arm64/aarch64 binary: $path ($info)" ;;
  esac
}

provider=""
if [[ -x "$BIN_DIR/android-sshd-daemon" ]] && { [[ -x "$BIN_DIR/ssh" ]] || [[ -x "$BIN_DIR/dbclient" ]]; }; then
  provider="custom"
  require_exec "$BIN_DIR/android-sshd-daemon"
  [[ -x "$BIN_DIR/ssh" ]] && require_exec "$BIN_DIR/ssh" || require_exec "$BIN_DIR/dbclient"
elif [[ -x "$BIN_DIR/dropbear" || -x "$BIN_DIR/dropbearkey" || -x "$BIN_DIR/dbclient" ]]; then
  provider="dropbear"
  require_exec "$BIN_DIR/dropbear"
  require_exec "$BIN_DIR/dropbearkey"
  require_exec "$BIN_DIR/dbclient"
elif [[ -x "$BIN_DIR/sshd" || -x "$BIN_DIR/ssh-keygen" || -x "$BIN_DIR/ssh" || -x "$BIN_DIR/sshd-session" || -x "$BIN_DIR/sshd-auth" ]]; then
  provider="openssh"
  require_exec "$BIN_DIR/sshd"
  require_exec "$BIN_DIR/ssh-keygen"
  require_exec "$BIN_DIR/ssh"
  require_exec "$BIN_DIR/sshd-session"
  require_exec "$BIN_DIR/sshd-auth"
else
  fail "no supported provider assets found in $BIN_DIR"
fi

[[ -r "$PROVENANCE" ]] || fail "missing asset provenance: $(realpath --relative-to="$ROOT" "$PROVENANCE" 2>/dev/null || printf '%s' "$PROVENANCE")"

while IFS= read -r -d '' binary; do
  check_arch "$binary"
done < <(find "$BIN_DIR" -maxdepth 1 -type f -perm -111 -print0)

printf 'provider=%s\n' "$provider"
printf 'asset_dir=%s\n' "$ASSET_DIR"
