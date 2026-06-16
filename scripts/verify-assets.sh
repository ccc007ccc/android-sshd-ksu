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

verify_provenance_hashes() {
  local line expected rel actual count=0
  if ! command -v sha256sum >/dev/null 2>&1; then
    printf 'verify-assets: sha256sum not available, skipping provenance hash verification\n' >&2
    return 0
  fi
  while IFS= read -r line; do
    expected=""
    rel=""
    case "$line" in
      *sha256:*)
        expected="${line##*sha256:}"
        expected="${expected%%[!0-9a-fA-F]*}"
        rel="${line#*\`/}"
        rel="${rel%%\`*}"
        if [[ -z "$rel" || "$rel" == "$line" ]]; then
          rel="${line#*\`}"
          rel="${rel%%\`*}"
        fi
        ;;
      [0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]*)
        read -r expected rel _ <<<"$line"
        ;;
      *) continue ;;
    esac
    [[ "$expected" =~ ^[0-9a-fA-F]{64}$ ]] || continue
    rel="${rel//$'\r'/}"
    rel="${rel//$'\n'/}"
    rel="${rel#./}"
    [[ -n "$rel" && "$rel" != "$line" ]] || continue
    [[ "$rel" == bin/* ]] || rel="bin/$rel"
    [[ -f "$ASSET_DIR/$rel" ]] || fail "provenance references missing file: $rel"
    actual="$(sha256sum "$ASSET_DIR/$rel" | awk '{print $1}')"
    [[ "${actual,,}" == "${expected,,}" ]] || fail "hash mismatch for $rel: expected=$expected actual=$actual"
    count=$((count + 1))
  done < "$PROVENANCE"
  [[ "$count" -gt 0 ]] || fail "no sha256 entries found in provenance"
  printf 'provenance_hashes=%s\n' "$count"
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

verify_provenance_hashes

printf 'provider=%s\n' "$provider"
printf 'asset_dir=%s\n' "$ASSET_DIR"
