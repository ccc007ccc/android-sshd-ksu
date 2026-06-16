#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="$ROOT/out"
MODULE_OUT="$OUT_DIR/android-sshd"
ZIP_OUT="$OUT_DIR/android-sshd.zip"
ASSET_DIR="${ANDROID_SSHD_ASSET_DIR:-$ROOT/assets/arm64-v8a}"

"$ROOT/scripts/verify-assets.sh"

if [[ ! -d "$ROOT/webui/node_modules" ]]; then
  printf 'package: webui dependencies missing, run: npm --prefix %s install\n' "$ROOT/webui" >&2
  exit 1
fi

rm -rf "$MODULE_OUT" "$ZIP_OUT"
mkdir -p "$OUT_DIR"
cp -a "$ROOT/module" "$MODULE_OUT"
python3 - "$MODULE_OUT" <<'PY'
from pathlib import Path
import sys
root = Path(sys.argv[1])
for path in root.rglob('*'):
    if not path.is_file():
        continue
    try:
        data = path.read_bytes()
    except OSError:
        continue
    if data.startswith(b'#!/') or path.suffix == '.sh':
        new = data.replace(b'\r\n', b'\n').replace(b'\r', b'\n')
        if new != data:
            path.write_bytes(new)
PY
mkdir -p "$MODULE_OUT/android-sshd/bin" "$MODULE_OUT/android-sshd/lib"
cp -a "$ASSET_DIR/bin/." "$MODULE_OUT/android-sshd/bin/"
if [[ -d "$ASSET_DIR/lib" ]]; then
  cp -a "$ASSET_DIR/lib/." "$MODULE_OUT/android-sshd/lib/"
  if command -v file >/dev/null 2>&1; then
    while IFS= read -r -d '' lib; do
      info="$(file "$lib")"
      case "$info" in
        *"ARM aarch64"*|*"ARM64"*|*"aarch64"*) ;;
        *) printf 'package: WARNING: non-arm64 library: %s (%s)\n' "$lib" "$info" >&2 ;;
      esac
    done < <(find "$MODULE_OUT/android-sshd/lib" -type f -name '*.so' -print0)
  fi
fi
chmod 0755 "$MODULE_OUT/customize.sh" "$MODULE_OUT/service.sh" "$MODULE_OUT/uninstall.sh"
chmod 0755 "$MODULE_OUT/android-sshd/bin"/* 2>/dev/null || true

npm --prefix "$ROOT/webui" run build
rm -rf "$MODULE_OUT/webroot"
mkdir -p "$MODULE_OUT/webroot"
cp -a "$ROOT/webui/dist/." "$MODULE_OUT/webroot/"
cat > "$MODULE_OUT/webroot/android-sshd-webui-config.json" <<'JSON'
{
  "api": "/data/adb/modules/android-sshd/android-sshd/bin/android-sshd-webui-api.sh",
  "moduleId": "android-sshd",
  "moduleTarget": "sshd"
}
JSON

(
  cd "$MODULE_OUT"
  find . -type f | sort | sed 's#^./##' > manifest.txt
  if command -v zip >/dev/null 2>&1; then
    zip -qr "$ZIP_OUT" .
  elif command -v python3 >/dev/null 2>&1; then
    python3 - "$ZIP_OUT" <<'PY'
import os
import sys
import zipfile

zip_path = sys.argv[1]
with zipfile.ZipFile(zip_path, 'w', compression=zipfile.ZIP_DEFLATED) as zf:
    for root, dirs, files in os.walk('.'):
        dirs.sort()
        for name in sorted(files):
            path = os.path.join(root, name)
            arcname = path[2:] if path.startswith('./') else path
            info = zipfile.ZipInfo.from_file(path, arcname)
            with open(path, 'rb') as f:
                zf.writestr(info, f.read(), compress_type=zipfile.ZIP_DEFLATED)
PY
  else
    printf 'package: missing zip and python3\n' >&2
    exit 1
  fi
)

printf 'module=%s\n' "$MODULE_OUT"
printf 'zip=%s\n' "$ZIP_OUT"
