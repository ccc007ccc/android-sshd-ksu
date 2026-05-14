#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="${OPENSSH_ANDROID_SRC:-$ROOT/provider/openssh-android}"
PATCH="$ROOT/patches/openssh-android-ksu.patch"
OPENSSH_REPO="${OPENSSH_ANDROID_REPO:-https://github.com/ccc007ccc/openssh-android.git}"
ASSET_DIR="${ANDROID_SSHD_ASSET_DIR:-$ROOT/assets/arm64-v8a}"
BIN_DIR="$ASSET_DIR/bin"
NDK="${ANDROID_NDK_HOME:-/home/ccc007/Android/android-ndk-r27d}"
TOOLCHAIN="$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin"
API="${ANDROID_API:-23}"
HOST="aarch64-linux-android"
CC_BIN="$TOOLCHAIN/${HOST}${API}-clang"
CXX_BIN="$TOOLCHAIN/${HOST}${API}-clang++"
AR_BIN="$TOOLCHAIN/llvm-ar"
RANLIB_BIN="$TOOLCHAIN/llvm-ranlib"
STRIP_BIN="$TOOLCHAIN/llvm-strip"
REQUIRED=(ssh sshd ssh-keygen sshd-session sshd-auth)

fail() {
  printf 'build-openssh-provider: %s\n' "$1" >&2
  exit 1
}

if [[ ! -d "$SRC" ]]; then
  [[ -f "$PATCH" ]] || fail "missing OpenSSH source and patch: $SRC"
  mkdir -p "$(dirname "$SRC")"
  git clone "$OPENSSH_REPO" "$SRC"
  git -C "$SRC" apply "$PATCH"
elif [[ -f "$PATCH" && ! -f "$SRC/android-sshd-auth.c" ]]; then
  git -C "$SRC" apply "$PATCH"
fi

[[ -x "$CC_BIN" ]] || fail "missing Android clang: $CC_BIN"
[[ -x "$AR_BIN" ]] || fail "missing llvm-ar: $AR_BIN"
[[ -x "$RANLIB_BIN" ]] || fail "missing llvm-ranlib: $RANLIB_BIN"
[[ -x "$STRIP_BIN" ]] || fail "missing llvm-strip: $STRIP_BIN"

if [[ ! -x "$SRC/configure" || "$SRC/configure.ac" -nt "$SRC/configure" ]]; then
  (cd "$SRC" && autoreconf -fi)
fi

CONFIGURE_FLAGS=(
  "--host=$HOST"
  "--build=$($SRC/config.guess)"
  "--prefix=/data/adb/modules/android-sshd/android-sshd"
  "--sbindir=/data/adb/modules/android-sshd/android-sshd/bin"
  "--bindir=/data/adb/modules/android-sshd/android-sshd/bin"
  "--libexecdir=/data/adb/modules/android-sshd/android-sshd/bin"
  "--sysconfdir=/data/adb/android-sshd/config"
  "--with-privsep-path=/data/adb/android-sshd/empty"
  "--with-privsep-user=root"
  "--without-openssl"
  "--without-zlib-version-check"
  "--disable-security-key"
)

if [[ -f "$SRC/Makefile" ]]; then
  make -C "$SRC" clean >/dev/null
fi

(
  cd "$SRC"
  CC="$CC_BIN" \
  CXX="$CXX_BIN" \
  AR="$AR_BIN" \
  RANLIB="$RANLIB_BIN" \
  STRIP="$STRIP_BIN" \
  CFLAGS="${CFLAGS:--Os -fPIE}" \
  LDFLAGS="${LDFLAGS:--pie}" \
  ./configure "${CONFIGURE_FLAGS[@]}" ${OPENSSH_CONFIGURE_FLAGS:-}
  make -j"$(nproc)" "${REQUIRED[@]}"
)

mkdir -p "$BIN_DIR"
for binary in "${REQUIRED[@]}"; do
  install -m 0755 "$SRC/$binary" "$BIN_DIR/$binary"
  "$STRIP_BIN" "$BIN_DIR/$binary" 2>/dev/null || true
done
if [[ -x "$SRC/sftp-server" ]]; then
  install -m 0755 "$SRC/sftp-server" "$BIN_DIR/sftp-server"
  "$STRIP_BIN" "$BIN_DIR/sftp-server" 2>/dev/null || true
fi

commit="$(git -C "$SRC" rev-parse HEAD 2>/dev/null || printf unknown)"
changed_files="$(git -C "$SRC" status --short 2>/dev/null | sed 's/^/- /' || true)"
if [[ -n "$changed_files" ]]; then
  tree_status="modified"
else
  tree_status="clean"
fi
cat > "$ASSET_DIR/PROVENANCE.md" <<EOF_PROVENANCE
# OpenSSH Android provider provenance

- Source repository: https://github.com/ccc007ccc/openssh-android
- Source commit: $commit
- Source tree status: $tree_status
- Patch file: patches/openssh-android-ksu.patch
- Target: ${HOST}${API}
- NDK: $NDK
- Configure flags: ${CONFIGURE_FLAGS[*]}${OPENSSH_CONFIGURE_FLAGS:+ $OPENSSH_CONFIGURE_FLAGS}
- Required binaries: ${REQUIRED[*]}
- Generated at: $(date -u +%Y-%m-%dT%H:%M:%SZ)

EOF_PROVENANCE
if [[ -n "$changed_files" ]]; then
  {
    printf '## Source tree changes\n\n'
    printf '%s\n\n' "$changed_files"
  } >> "$ASSET_DIR/PROVENANCE.md"
fi
cat >> "$ASSET_DIR/PROVENANCE.md" <<EOF_PROVENANCE
## SHA256

EOF_PROVENANCE
(
  cd "$BIN_DIR"
  sha256sum "${REQUIRED[@]}" $( [[ -x sftp-server ]] && printf '%s' sftp-server )
) >> "$ASSET_DIR/PROVENANCE.md"

"$ROOT/scripts/verify-assets.sh"
