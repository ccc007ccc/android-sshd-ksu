#!/system/bin/sh
set -u

SCRIPT_DIR="$(CDPATH= cd "$(dirname "$0")" 2>/dev/null && pwd)"
ANDROID_SSHD="${ANDROID_SSHD:-$(CDPATH= cd "$SCRIPT_DIR/.." 2>/dev/null && pwd)}"
ANDROID_SSHD_MODULE="${ANDROID_SSHD_MODULE:-$(CDPATH= cd "$ANDROID_SSHD/.." 2>/dev/null && pwd)}"

if [ -r "$ANDROID_SSHD/bin/android-sshd-env.sh" ]; then
    . "$ANDROID_SSHD/bin/android-sshd-env.sh"
else
    printf '%s\n' "android-sshd env not found" >&2
    exit 1
fi

DEFAULT_CONFIG="$ANDROID_SSHD/etc/default.conf"
OPENSSH_CONFIG="$ANDROID_SSHD_CONFIG_DIR/sshd_config"
DROPBEAR_RSA_KEY="$ANDROID_SSHD_HOSTKEY_DIR/dropbear_rsa_host_key"
OPENSSH_HOST_KEY="$ANDROID_SSHD_HOSTKEY_DIR/ssh_host_ed25519_key"
WRAPPER_MARKER="ANDROID_SSHD_KSU_WRAPPER"

ensure_dirs() {
    mkdir -p "$ANDROID_SSHD_CONFIG_DIR" "$ANDROID_SSHD_HOSTKEY_DIR" "$ANDROID_SSHD_HOME/.ssh" "$ANDROID_SSHD_RUN" "$ANDROID_SSHD_LOG_DIR" "$ANDROID_SSHD_TMP" "$ANDROID_SSHD_DATA/empty" 2>/dev/null || return 1
    chmod 0700 "$ANDROID_SSHD_CONFIG_DIR" "$ANDROID_SSHD_HOSTKEY_DIR" "$ANDROID_SSHD_HOME_ROOT" "$ANDROID_SSHD_HOME_ROOT/home" "$ANDROID_SSHD_HOME" "$ANDROID_SSHD_HOME/.ssh" 2>/dev/null || true
    chmod 0755 "$ANDROID_SSHD_DATA" "$ANDROID_SSHD_RUN" "$ANDROID_SSHD_LOG_DIR" "$ANDROID_SSHD_TMP" "$ANDROID_SSHD_DATA/empty" 2>/dev/null || true
}

write_default_config() {
    [ -r "$ANDROID_SSHD_CONFIG" ] && return 0
    if [ -r "$DEFAULT_CONFIG" ]; then
        cp "$DEFAULT_CONFIG" "$ANDROID_SSHD_CONFIG" 2>/dev/null || return 1
    else
        {
            printf '%s\n' 'ANDROID_SSHD_PORT=8022'
            printf '%s\n' 'ANDROID_SSHD_LISTEN=0.0.0.0'
            printf '%s\n' 'ANDROID_SSHD_ACCOUNT=root'
            printf '%s\n' 'ANDROID_SSHD_HOME=/data/local/android-sshd/home/root'
            printf '%s\n' 'ANDROID_SSHD_WORKDIR=/'
            printf '%s\n' 'ANDROID_SSHD_SHELL=auto'
            printf '%s\n' 'ANDROID_SSHD_AUTOSTART=0'
            printf '%s\n' 'ANDROID_SSHD_PROVIDER=auto'
        } > "$ANDROID_SSHD_CONFIG" || return 1
    fi
    chmod 0600 "$ANDROID_SSHD_CONFIG" 2>/dev/null || true
}

load_config() {
    ensure_dirs || return 1
    write_default_config || return 1
    ANDROID_SSHD_PORT=8022
    ANDROID_SSHD_LISTEN=0.0.0.0
    ANDROID_SSHD_ACCOUNT=root
    ANDROID_SSHD_HOME="${ANDROID_SSHD_HOME:-/data/local/android-sshd/home/root}"
    ANDROID_SSHD_WORKDIR="${ANDROID_SSHD_WORKDIR:-/}"
    ANDROID_SSHD_SHELL="${ANDROID_SSHD_SHELL:-auto}"
    ANDROID_SSHD_AUTOSTART=0
    ANDROID_SSHD_PROVIDER=auto
    . "$ANDROID_SSHD_CONFIG"
    ANDROID_SSHD_PORT="${ANDROID_SSHD_PORT:-8022}"
    ANDROID_SSHD_LISTEN="${ANDROID_SSHD_LISTEN:-0.0.0.0}"
    ANDROID_SSHD_ACCOUNT="${ANDROID_SSHD_ACCOUNT:-root}"
    ANDROID_SSHD_HOME="${ANDROID_SSHD_HOME:-/data/local/android-sshd/home/root}"
    ANDROID_SSHD_WORKDIR="${ANDROID_SSHD_WORKDIR:-/}"
    ANDROID_SSHD_SHELL="$(resolve_shell "${ANDROID_SSHD_SHELL:-auto}")"
    ANDROID_SSHD_AUTOSTART="${ANDROID_SSHD_AUTOSTART:-0}"
    ANDROID_SSHD_PROVIDER="${ANDROID_SSHD_PROVIDER:-auto}"
    HOME="$ANDROID_SSHD_HOME"
    SHELL="$ANDROID_SSHD_SHELL"
    export ANDROID_SSHD_HOME ANDROID_SSHD_WORKDIR ANDROID_SSHD_SHELL HOME SHELL
}

save_config() {
    tmp="$ANDROID_SSHD_CONFIG.tmp.$$"
    {
        printf 'ANDROID_SSHD_PORT=%s\n' "$ANDROID_SSHD_PORT"
        printf 'ANDROID_SSHD_LISTEN=%s\n' "$ANDROID_SSHD_LISTEN"
        printf 'ANDROID_SSHD_ACCOUNT=%s\n' "$ANDROID_SSHD_ACCOUNT"
        printf 'ANDROID_SSHD_HOME=%s\n' "$ANDROID_SSHD_HOME"
        printf 'ANDROID_SSHD_WORKDIR=%s\n' "$ANDROID_SSHD_WORKDIR"
        printf 'ANDROID_SSHD_SHELL=%s\n' "$ANDROID_SSHD_SHELL"
        printf 'ANDROID_SSHD_AUTOSTART=%s\n' "$ANDROID_SSHD_AUTOSTART"
        printf 'ANDROID_SSHD_PROVIDER=%s\n' "$ANDROID_SSHD_PROVIDER"
    } > "$tmp" || return 1
    chmod 0600 "$tmp" 2>/dev/null || true
    mv "$tmp" "$ANDROID_SSHD_CONFIG" || return 1
}

valid_port() {
    case "${1:-}" in
        ''|*[!0-9]*) return 1 ;;
    esac
    [ "$1" -ge 1 ] 2>/dev/null && [ "$1" -le 65535 ] 2>/dev/null
}

valid_toggle() {
    [ "${1:-}" = "0" ] || [ "${1:-}" = "1" ]
}

resolve_shell() {
    wanted="${1:-auto}"
    case "$wanted" in
        ''|auto)
            android_sshd_default_shell
            ;;
        /*)
            [ -x "$wanted" ] && printf '%s\n' "$wanted" || android_sshd_default_shell
            ;;
        bash)
            for shell_path in /data/adb/ksu/bin/bash /system/bin/bash /system/xbin/bash /vendor/bin/bash /vendor/xbin/bash /product/bin/bash /odm/bin/bash /system_ext/bin/bash; do
                [ -x "$shell_path" ] && { printf '%s\n' "$shell_path"; return 0; }
            done
            android_sshd_default_shell
            ;;
        *)
            resolved="$(command -v "$wanted" 2>/dev/null || true)"
            case "$resolved" in
                /*) [ -x "$resolved" ] && printf '%s\n' "$resolved" || android_sshd_default_shell ;;
                *) android_sshd_default_shell ;;
            esac
            ;;
    esac
}

valid_password() {
    [ -n "${1:-}" ] || return 1
    case "$1" in
        *:*) return 1 ;;
    esac
    cleaned="$(printf '%s' "$1" | LC_ALL=C tr -d '[:cntrl:]')"
    [ "$cleaned" = "$1" ]
}

hash_password() {
    salt="$(date +%s 2>/dev/null).$$.$(od -An -N8 -tx1 /dev/urandom 2>/dev/null | tr -d ' \n')"
    hash="$(printf '%s' "$salt:$1" | sha256sum 2>/dev/null | sed 's/[[:space:]].*//')"
    [ -n "$hash" ] || return 1
    printf 'sha256:%s:%s\n' "$salt" "$hash"
}

set_password() {
    password="${ANDROID_SSHD_PASSWORD:-}"
    if [ -z "$password" ]; then
        printf '%s\n' 'ANDROID_SSHD_PASSWORD is required' >&2
        return 1
    fi
    valid_password "$password" || {
        unset ANDROID_SSHD_PASSWORD
        printf '%s\n' 'password contains unsupported control characters' >&2
        return 1
    }
    tmp="$ANDROID_SSHD_PASSWORD_FILE.tmp.$$"
    hash_password "$password" > "$tmp" || {
        unset ANDROID_SSHD_PASSWORD
        rm -f "$tmp" 2>/dev/null || true
        printf '%s\n' 'failed to hash password' >&2
        return 1
    }
    unset ANDROID_SSHD_PASSWORD
    chmod 0600 "$tmp" 2>/dev/null || true
    mv "$tmp" "$ANDROID_SSHD_PASSWORD_FILE" || return 1
    printf '%s\n' 'password saved'
}

detect_provider() {
    wanted="${ANDROID_SSHD_PROVIDER:-auto}"
    case "$wanted" in
        auto|'') ;;
        custom)
            [ -x "$ANDROID_SSHD/bin/android-sshd-daemon" ] && { printf '%s\n' custom; return 0; }
            printf '%s\n' none; return 1
            ;;
        dropbear)
            [ -x "$ANDROID_SSHD/bin/dropbear" ] && [ -x "$ANDROID_SSHD/bin/dropbearkey" ] && { printf '%s\n' dropbear; return 0; }
            printf '%s\n' none; return 1
            ;;
        openssh)
            [ -x "$ANDROID_SSHD/bin/sshd" ] && [ -x "$ANDROID_SSHD/bin/ssh-keygen" ] && [ -x "$ANDROID_SSHD/bin/sshd-session" ] && [ -x "$ANDROID_SSHD/bin/sshd-auth" ] && { printf '%s\n' openssh; return 0; }
            printf '%s\n' none; return 1
            ;;
        *) printf '%s\n' none; return 1 ;;
    esac
    if [ -x "$ANDROID_SSHD/bin/android-sshd-daemon" ]; then
        printf '%s\n' custom
    elif [ -x "$ANDROID_SSHD/bin/dropbear" ] && [ -x "$ANDROID_SSHD/bin/dropbearkey" ]; then
        printf '%s\n' dropbear
    elif [ -x "$ANDROID_SSHD/bin/sshd" ] && [ -x "$ANDROID_SSHD/bin/ssh-keygen" ] && [ -x "$ANDROID_SSHD/bin/sshd-session" ] && [ -x "$ANDROID_SSHD/bin/sshd-auth" ]; then
        printf '%s\n' openssh
    else
        printf '%s\n' none
        return 1
    fi
}

client_binary() {
    if [ -x "$ANDROID_SSHD/bin/ssh" ]; then
        printf '%s\n' "$ANDROID_SSHD/bin/ssh"
    elif [ -x "$ANDROID_SSHD/bin/dbclient" ]; then
        printf '%s\n' "$ANDROID_SSHD/bin/dbclient"
    else
        return 1
    fi
}

pid_alive() {
    pid="${1:-}"
    case "$pid" in ''|*[!0-9]*) return 1 ;; esac
    kill -0 "$pid" 2>/dev/null
}

is_running() {
    [ -r "$ANDROID_SSHD_PID_FILE" ] || return 1
    pid="$(cat "$ANDROID_SSHD_PID_FILE" 2>/dev/null | tr -d ' \r\n')"
    pid_alive "$pid"
}

running_pid() {
    if is_running; then
        cat "$ANDROID_SSHD_PID_FILE" 2>/dev/null | tr -d ' \r\n'
    fi
}

auth_configured() {
    [ -s "$ANDROID_SSHD_PASSWORD_FILE" ] && return 0
    [ -s "$ANDROID_SSHD_HOME/.ssh/authorized_keys" ] && return 0
    return 1
}

ensure_dropbear_keys() {
    [ -s "$DROPBEAR_RSA_KEY" ] && return 0
    "$ANDROID_SSHD/bin/dropbearkey" -t rsa -f "$DROPBEAR_RSA_KEY" >/dev/null 2>&1 || return 1
    chmod 0600 "$DROPBEAR_RSA_KEY" 2>/dev/null || true
}

ensure_openssh_keys() {
    [ -s "$OPENSSH_HOST_KEY" ] && return 0
    "$ANDROID_SSHD/bin/ssh-keygen" -t ed25519 -f "$OPENSSH_HOST_KEY" -N '' >/dev/null 2>&1 || return 1
    chmod 0600 "$OPENSSH_HOST_KEY" 2>/dev/null || true
}

write_openssh_config() {
    {
        printf 'Port %s\n' "$ANDROID_SSHD_PORT"
        printf 'ListenAddress %s\n' "$ANDROID_SSHD_LISTEN"
        printf 'PidFile %s\n' "$ANDROID_SSHD_PID_FILE"
        printf 'HostKey %s\n' "$OPENSSH_HOST_KEY"
        printf 'SshdSessionPath %s/bin/sshd-session\n' "$ANDROID_SSHD"
        printf 'SshdAuthPath %s/bin/sshd-auth\n' "$ANDROID_SSHD"
        printf 'AuthorizedKeysFile %s/.ssh/authorized_keys\n' "$ANDROID_SSHD_HOME"
        printf 'PasswordAuthentication yes\n'
        printf 'KbdInteractiveAuthentication no\n'
        printf 'PermitRootLogin yes\n'
        printf 'StrictModes no\n'
        printf 'UseDNS no\n'
        printf 'PermitUserEnvironment yes\n'
        printf 'SetEnv ANDROID_ROOT=/system ANDROID_DATA=/data ANDROID_STORAGE=/storage EXTERNAL_STORAGE=/sdcard SHELL=%s HOME=%s TMPDIR=/data/local/tmp PATH=%s\n' "$ANDROID_SSHD_SHELL" "$ANDROID_SSHD_HOME" "$PATH"
        printf 'Subsystem sftp internal-sftp\n'
    } > "$OPENSSH_CONFIG" || return 1
    chmod 0600 "$OPENSSH_CONFIG" 2>/dev/null || true
}

start_custom() {
    [ -x "$ANDROID_SSHD/bin/android-sshd-daemon" ] || return 1
    "$ANDROID_SSHD/bin/android-sshd-daemon" \
        --listen "$ANDROID_SSHD_LISTEN:$ANDROID_SSHD_PORT" \
        --account "$ANDROID_SSHD_ACCOUNT" \
        --shell "$ANDROID_SSHD_SHELL" \
        --home "$ANDROID_SSHD_HOME" \
        --password-file "$ANDROID_SSHD_PASSWORD_FILE" \
        --authorized-keys "$ANDROID_SSHD_HOME/.ssh/authorized_keys" \
        >> "$ANDROID_SSHD_LOG" 2>&1 &
    printf '%s\n' "$!" > "$ANDROID_SSHD_PID_FILE"
}

start_dropbear() {
    ensure_dropbear_keys || return 1
    "$ANDROID_SSHD/bin/dropbear" \
        -F -E \
        -p "$ANDROID_SSHD_LISTEN:$ANDROID_SSHD_PORT" \
        -P "$ANDROID_SSHD_PID_FILE" \
        -r "$DROPBEAR_RSA_KEY" \
        >> "$ANDROID_SSHD_LOG" 2>&1 &
    printf '%s\n' "$!" > "$ANDROID_SSHD_PID_FILE"
}

start_openssh() {
    ensure_openssh_keys || return 1
    write_openssh_config || return 1
    export ANDROID_SSHD_ACCOUNT ANDROID_SSHD_HOME ANDROID_SSHD_WORKDIR ANDROID_SSHD_SHELL ANDROID_SSHD_CONFIG ANDROID_SSHD_PASSWORD_FILE HOME SHELL
    "$ANDROID_SSHD/bin/sshd" -f "$OPENSSH_CONFIG" >> "$ANDROID_SSHD_LOG" 2>&1 || return 1
}

start_sshd() {
    load_config || return 1
    valid_port "$ANDROID_SSHD_PORT" || { printf '%s\n' "invalid port: $ANDROID_SSHD_PORT" >&2; return 1; }
    if is_running; then
        printf 'already running: pid %s\n' "$(running_pid)"
        return 0
    fi
    provider="$(detect_provider 2>/dev/null || true)"
    [ "$provider" != none ] || { printf '%s\n' 'no usable SSH provider assets found' >&2; return 1; }
    if ! auth_configured; then
        printf '%s\n' 'warning: no password hash or authorized_keys configured' >&2
    fi
    : > "$ANDROID_SSHD_LOG" 2>/dev/null || true
    case "$provider" in
        custom) start_custom ;;
        dropbear) start_dropbear ;;
        openssh) start_openssh ;;
        *) return 1 ;;
    esac || return 1
    sleep 1
    if is_running; then
        printf 'started %s on %s:%s\n' "$provider" "$ANDROID_SSHD_LISTEN" "$ANDROID_SSHD_PORT"
        return 0
    fi
    printf '%s\n' 'provider exited during startup' >&2
    return 1
}

stop_sshd() {
    load_config || return 1
    if ! [ -r "$ANDROID_SSHD_PID_FILE" ]; then
        printf '%s\n' 'not running'
        return 0
    fi
    pid="$(cat "$ANDROID_SSHD_PID_FILE" 2>/dev/null | tr -d ' \r\n')"
    if pid_alive "$pid"; then
        kill "$pid" 2>/dev/null || true
        i=0
        while [ "$i" -lt 20 ]; do
            pid_alive "$pid" || break
            sleep 1
            i=$((i + 1))
        done
        pid_alive "$pid" && kill -9 "$pid" 2>/dev/null || true
    fi
    rm -f "$ANDROID_SSHD_PID_FILE" 2>/dev/null || true
    printf '%s\n' 'stopped'
}

set_port() {
    load_config || return 1
    valid_port "${1:-}" || { printf '%s\n' 'port must be 1-65535' >&2; return 1; }
    ANDROID_SSHD_PORT="$1"
    save_config || return 1
    printf 'port set to %s\n' "$ANDROID_SSHD_PORT"
}

set_autostart() {
    load_config || return 1
    valid_toggle "${1:-}" || { printf '%s\n' 'autostart must be 0 or 1' >&2; return 1; }
    if [ "$1" = 1 ] && ! auth_configured; then
        printf '%s\n' 'configure password or authorized_keys before enabling autostart' >&2
        return 1
    fi
    ANDROID_SSHD_AUTOSTART="$1"
    save_config || return 1
    printf 'autostart set to %s\n' "$ANDROID_SSHD_AUTOSTART"
}

status_text() {
    load_config || return 1
    provider="$(detect_provider 2>/dev/null || true)"
    pid="$(running_pid 2>/dev/null || true)"
    [ -n "$pid" ] && running=yes || running=no
    client="$(client_binary 2>/dev/null || true)"
    printf 'running=%s\n' "$running"
    printf 'pid=%s\n' "${pid:-}"
    printf 'port=%s\n' "$ANDROID_SSHD_PORT"
    printf 'listen=%s\n' "$ANDROID_SSHD_LISTEN"
    printf 'account=%s\n' "$ANDROID_SSHD_ACCOUNT"
    printf 'home=%s\n' "$ANDROID_SSHD_HOME"
    printf 'workdir=%s\n' "$ANDROID_SSHD_WORKDIR"
    printf 'shell=%s\n' "$ANDROID_SSHD_SHELL"
    printf 'autostart=%s\n' "$ANDROID_SSHD_AUTOSTART"
    printf 'provider=%s\n' "${provider:-none}"
    printf 'client=%s\n' "${client:-missing}"
    printf 'password=%s\n' "$([ -s "$ANDROID_SSHD_PASSWORD_FILE" ] && printf configured || printf missing)"
    printf 'authorized_keys=%s\n' "$([ -s "$ANDROID_SSHD_HOME/.ssh/authorized_keys" ] && printf configured || printf missing)"
    printf 'data=%s\n' "$ANDROID_SSHD_DATA"
}

install_wrapper() {
    name="$1"
    mode="$2"
    ksu_bin="/data/adb/ksu/bin"
    mkdir -p "$ksu_bin" 2>/dev/null || return 0
    path="$ksu_bin/$name"
    {
        printf '%s\n' '#!/system/bin/sh'
        printf '%s\n' '# ANDROID_SSHD_KSU_WRAPPER'
        printf '%s\n' 'ANDROID_SSHD="${ANDROID_SSHD:-/data/adb/modules/android-sshd/android-sshd}"'
        printf '%s\n' 'if [ -r "$ANDROID_SSHD/bin/android-sshd-env.sh" ]; then'
        printf '%s\n' '    . "$ANDROID_SSHD/bin/android-sshd-env.sh"'
        printf '%s\n' 'else'
        printf '%s\n' "    printf '%s\\n' 'android-sshd env not found' >&2"
        printf '%s\n' '    exit 1'
        printf '%s\n' 'fi'
        case "$mode" in
            ssh) printf '%s\n' 'exec "$ANDROID_SSHD/bin/android-sshd-ctl.sh" exec-ssh "$@"' ;;
            sshd) printf '%s\n' 'exec "$ANDROID_SSHD/bin/android-sshd-ctl.sh" sshd "$@"' ;;
            ctl) printf '%s\n' 'exec "$ANDROID_SSHD/bin/android-sshd-ctl.sh" "$@"' ;;
        esac
    } > "$path" || return 1
    chmod 0755 "$path" 2>/dev/null || true
}

install_wrappers() {
    install_wrapper ssh ssh
    install_wrapper sshd sshd
    install_wrapper android-sshd ctl
}

remove_wrappers() {
    for path in /data/adb/ksu/bin/ssh /data/adb/ksu/bin/sshd /data/adb/ksu/bin/android-sshd; do
        if [ -r "$path" ] && grep -q "$WRAPPER_MARKER" "$path" 2>/dev/null; then
            rm -f "$path" 2>/dev/null || true
        fi
    done
}

exec_ssh() {
    load_config || return 1
    client="$(client_binary 2>/dev/null || true)"
    [ -n "$client" ] || { printf '%s\n' 'ssh client asset not found' >&2; return 1; }
    exec "$client" "$@"
}

sshd_cli() {
    case "${1:-}" in
        start) shift; start_sshd "$@" ;;
        stop) shift; stop_sshd "$@" ;;
        restart) shift; stop_sshd >/dev/null 2>&1 || true; start_sshd "$@" ;;
        status) status_text ;;
        foreground)
            load_config || return 1
            provider="$(detect_provider 2>/dev/null || true)"
            case "$provider" in
                dropbear)
                    ensure_dropbear_keys || return 1
                    exec "$ANDROID_SSHD/bin/dropbear" -F -E -p "$ANDROID_SSHD_LISTEN:$ANDROID_SSHD_PORT" -r "$DROPBEAR_RSA_KEY"
                    ;;
                openssh)
                    ensure_openssh_keys || return 1
                    write_openssh_config || return 1
                    export ANDROID_SSHD_ACCOUNT ANDROID_SSHD_HOME ANDROID_SSHD_WORKDIR ANDROID_SSHD_SHELL ANDROID_SSHD_CONFIG ANDROID_SSHD_PASSWORD_FILE HOME SHELL
                    exec "$ANDROID_SSHD/bin/sshd" -D -e -f "$OPENSSH_CONFIG"
                    ;;
                *)
                    printf '%s\n' 'foreground is supported for dropbear and openssh providers only' >&2
                    return 1
                    ;;
            esac
            ;;
        ''|-h|--help|help)
            printf '%s\n' 'usage: sshd {start|stop|restart|status|foreground}'
            ;;
        *) printf 'unknown sshd command: %s\n' "$1" >&2; return 1 ;;
    esac
}

json_escape() {
    printf '%s' "${1:-}" | sed 's/\\/\\\\/g; s/"/\\"/g; s/\r/\\r/g' | tr '\n' ' '
}

json_string() {
    printf '"%s"' "$(json_escape "${1:-}")"
}

json_bool() {
    if [ "${1:-}" = 1 ] || [ "${1:-}" = yes ] || [ "${1:-}" = true ]; then
        printf '%s' true
    else
        printf '%s' false
    fi
}

api_status() {
    load_config || { printf '%s\n' '{"ok":false,"error":"failed to load config"}'; return 1; }
    provider="$(detect_provider 2>/dev/null || true)"
    pid="$(running_pid 2>/dev/null || true)"
    [ -n "$pid" ] && running=1 || running=0
    client="$(client_binary 2>/dev/null || true)"
    password=0; [ -s "$ANDROID_SSHD_PASSWORD_FILE" ] && password=1
    keys=0; [ -s "$ANDROID_SSHD_HOME/.ssh/authorized_keys" ] && keys=1
    printf '{"ok":true'
    printf ',"running":'; json_bool "$running"
    printf ',"pid":'; json_string "$pid"
    printf ',"port":%s' "$ANDROID_SSHD_PORT"
    printf ',"listen":'; json_string "$ANDROID_SSHD_LISTEN"
    printf ',"account":'; json_string "$ANDROID_SSHD_ACCOUNT"
    printf ',"home":'; json_string "$ANDROID_SSHD_HOME"
    printf ',"workdir":'; json_string "$ANDROID_SSHD_WORKDIR"
    printf ',"shell":'; json_string "$ANDROID_SSHD_SHELL"
    printf ',"autostart":'; json_bool "$ANDROID_SSHD_AUTOSTART"
    printf ',"provider":'; json_string "${provider:-none}"
    printf ',"client":'; json_string "${client:-missing}"
    printf ',"passwordConfigured":'; json_bool "$password"
    printf ',"authorizedKeysConfigured":'; json_bool "$keys"
    printf ',"dataRoot":'; json_string "$ANDROID_SSHD_DATA"
    printf ',"logPath":'; json_string "$ANDROID_SSHD_LOG"
    printf ',"commands":{"ssh":"/data/adb/ksu/bin/ssh","sshd":"/data/adb/ksu/bin/sshd","androidSshd":"/data/adb/ksu/bin/android-sshd"}'
    printf '}\n'
}

api_result() {
    ok="$1"
    action="$2"
    output="$3"
    error="${4:-}"
    printf '{"ok":'
    json_bool "$ok"
    printf ',"action":'; json_string "$action"
    printf ',"output":'; json_string "$output"
    if [ -n "$error" ]; then
        printf ',"error":'; json_string "$error"
    fi
    printf '}\n'
}

api_doctor() {
    load_config || { printf '%s\n' '{"ok":false,"error":"failed to load config"}'; return 1; }
    provider="$(detect_provider 2>/dev/null || true)"
    client="$(client_binary 2>/dev/null || true)"
    ok=1
    output="$(printf 'data=%s\nhome=%s\nworkdir=%s\nshell=%s\nconfig=%s\nprovider=%s\nclient=%s\nport=%s\npath=%s' "$ANDROID_SSHD_DATA" "$ANDROID_SSHD_HOME" "$ANDROID_SSHD_WORKDIR" "$ANDROID_SSHD_SHELL" "$ANDROID_SSHD_CONFIG" "${provider:-none}" "${client:-missing}" "$ANDROID_SSHD_PORT" "$PATH")"
    [ "${provider:-none}" != none ] || ok=0
    [ -n "$client" ] || ok=0
    if ! valid_port "$ANDROID_SSHD_PORT"; then ok=0; fi
    api_result "$ok" doctor "$output" "$([ "$ok" = 1 ] || printf 'doctor found issues')"
}

api_logs() {
    if [ -r "$ANDROID_SSHD_LOG" ]; then
        output="$(tail -n 160 "$ANDROID_SSHD_LOG" 2>/dev/null)"
    else
        output='log file does not exist yet'
    fi
    api_result 1 logs "$output"
}

api_main() {
    action="${1:-status}"
    shift || true
    case "$action" in
        status) api_status ;;
        start)
            if output="$(start_sshd 2>&1)"; then api_result 1 start "$output"; else api_result 0 start "$output" "$output"; fi
            ;;
        stop)
            if output="$(stop_sshd 2>&1)"; then api_result 1 stop "$output"; else api_result 0 stop "$output" "$output"; fi
            ;;
        restart)
            output="$(stop_sshd 2>&1; start_sshd 2>&1)" && api_result 1 restart "$output" || api_result 0 restart "$output" "$output"
            ;;
        set-port)
            if output="$(set_port "${1:-}" 2>&1)"; then api_result 1 set-port "$output"; else api_result 0 set-port "$output" "$output"; fi
            ;;
        set-password)
            load_config >/dev/null 2>&1 || true
            if output="$(set_password 2>&1)"; then api_result 1 set-password "$output"; else api_result 0 set-password "$output" "$output"; fi
            ;;
        set-autostart)
            if output="$(set_autostart "${1:-}" 2>&1)"; then api_result 1 set-autostart "$output"; else api_result 0 set-autostart "$output" "$output"; fi
            ;;
        logs) api_logs ;;
        doctor) api_doctor ;;
        *) api_result 0 "$action" '' "unsupported action: $action"; return 1 ;;
    esac
}

init_module() {
    load_config >/dev/null || return 1
    install_wrappers
    chmod 0755 "$ANDROID_SSHD/bin"/* 2>/dev/null || true
}

cleanup_test_state() {
    stop_sshd >/dev/null 2>&1 || true
    remove_wrappers
    rm -rf "$ANDROID_SSHD_DATA" 2>/dev/null || true
    printf '%s\n' 'test state removed'
}

case "${1:-status}" in
    init) init_module ;;
    install-wrappers) install_wrappers ;;
    remove-wrappers) remove_wrappers ;;
    exec-ssh) shift; exec_ssh "$@" ;;
    sshd) shift; sshd_cli "$@" ;;
    status) status_text ;;
    start) start_sshd ;;
    stop) stop_sshd ;;
    restart) stop_sshd >/dev/null 2>&1 || true; start_sshd ;;
    set-port) shift; set_port "${1:-}" ;;
    set-password) shift; load_config >/dev/null 2>&1 || true; set_password ;;
    set-autostart) shift; set_autostart "${1:-}" ;;
    doctor) api_doctor ;;
    logs) tail -n 160 "$ANDROID_SSHD_LOG" 2>/dev/null || true ;;
    cleanup-test-state) cleanup_test_state ;;
    api) shift; api_main "$@" ;;
    -h|--help|help)
        printf '%s\n' 'usage: android-sshd {status|start|stop|restart|set-port|set-password|set-autostart|doctor|logs|cleanup-test-state}'
        ;;
    *) printf 'unknown command: %s\n' "$1" >&2; exit 1 ;;
esac
