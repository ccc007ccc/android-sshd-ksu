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
    mkdir -p "$ANDROID_SSHD_CONFIG_DIR" "$ANDROID_SSHD_HOSTKEY_DIR" "$ANDROID_SSHD_HOME/.ssh" "$ANDROID_SSHD_RUN" "$ANDROID_SSHD_REQUEST_DIR" "$ANDROID_SSHD_LOG_DIR" "$ANDROID_SSHD_TMP" "$ANDROID_SSHD_DATA/empty" 2>/dev/null || return 1
    chmod 0700 "$ANDROID_SSHD_CONFIG_DIR" "$ANDROID_SSHD_HOSTKEY_DIR" "$ANDROID_SSHD_HOME_ROOT" "$ANDROID_SSHD_HOME_ROOT/home" "$ANDROID_SSHD_HOME" "$ANDROID_SSHD_HOME/.ssh" 2>/dev/null || true
    chmod 0755 "$ANDROID_SSHD_DATA" "$ANDROID_SSHD_RUN" "$ANDROID_SSHD_REQUEST_DIR" "$ANDROID_SSHD_LOG_DIR" "$ANDROID_SSHD_TMP" "$ANDROID_SSHD_DATA/empty" 2>/dev/null || true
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

valid_listen() {
    value="${1:-}"
    case "$value" in
        ''|*[!0-9.]*|*..*) return 1 ;;
    esac
    old_ifs="$IFS"
    IFS=.
    set -- $value
    IFS="$old_ifs"
    [ "$#" -eq 4 ] || return 1
    for octet in "$@"; do
        case "$octet" in ''|*[!0-9]*) return 1 ;; esac
        [ "$octet" -ge 0 ] 2>/dev/null && [ "$octet" -le 255 ] 2>/dev/null || return 1
    done
    return 0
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

detect_local_ip() {
    command -v ip >/dev/null 2>&1 || return 0
    for iface in wlan0 eth0 rmnet_data0 rmnet0 usb0 ap0 swlan0; do
        found="$(ip -4 addr show "$iface" 2>/dev/null | sed -n 's/.* inet \([0-9][0-9.]*\)\/.*/\1/p' | sed '/^127\./d' | sed -n '1p')"
        [ -n "$found" ] && { printf '%s\n' "$found"; return 0; }
    done
    ip -4 addr show 2>/dev/null | sed -n 's/.* inet \([0-9][0-9.]*\)\/.*/\1/p' | sed '/^127\./d' | sed -n '1p'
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

supervisor_alive() {
    [ -r "$ANDROID_SSHD_SUPERVISOR_PID_FILE" ] || return 1
    pid="$(cat "$ANDROID_SSHD_SUPERVISOR_PID_FILE" 2>/dev/null | tr -d ' \r\n')"
    pid_alive "$pid"
}

supervisor_pid() {
    if supervisor_alive; then
        cat "$ANDROID_SSHD_SUPERVISOR_PID_FILE" 2>/dev/null | tr -d ' \r\n'
    fi
}

request_file() {
    printf '%s/%s.request' "$ANDROID_SSHD_REQUEST_DIR" "$1"
}

request_done_file() {
    printf '%s/%s.done' "$ANDROID_SSHD_REQUEST_DIR" "$1"
}

request_error_file() {
    printf '%s/%s.error' "$ANDROID_SSHD_REQUEST_DIR" "$1"
}

next_request_id() {
    printf '%s.%s' "$(date +%s 2>/dev/null || printf 0)" "$$"
}

migrate_daemon_cgroup() {
    pid="${1:-}"
    case "$pid" in ''|*[!0-9]*) return 1 ;; esac
    pid_alive "$pid" || return 1
    migrated=0
    for cg in \
        /dev/cpuset/foreground/tasks \
        /dev/stune/foreground/tasks \
        /dev/cgroup/foreground/tasks \
        /sys/fs/cgroup/foreground/cgroup.procs \
        /sys/fs/cgroup/cgroup.procs
    do
        [ -e "$cg" ] || continue
        if printf '%s\n' "$pid" > "$cg" 2>/dev/null; then
            migrated=1
            break
        fi
    done
    if [ "$migrated" != 1 ] && [ -d /sys/fs/cgroup ]; then
        for cg in /sys/fs/cgroup/*/cgroup.procs; do
            [ -e "$cg" ] || continue
            case "$cg" in
                *uid_*|*pid_*|*apps*|*frozen*|*freeze*) continue ;;
            esac
            if printf '%s\n' "$pid" > "$cg" 2>/dev/null; then
                migrated=1
                break
            fi
        done
    fi
    [ "$migrated" = 1 ] || printf 'warning: could not migrate daemon pid %s out of caller cgroup\n' "$pid" >> "$ANDROID_SSHD_LOG" 2>/dev/null || true
    return 0
}

detach_daemon() {
    [ "$#" -gt 0 ] || return 1
    if command -v setsid >/dev/null 2>&1; then
        setsid "$@" </dev/null &
    else
        "$@" </dev/null &
    fi
    daemon_pid="$!"
    migrate_daemon_cgroup "$daemon_pid" || true
    printf '%s\n' "$daemon_pid"
}

detach_supervisor() {
    if command -v setsid >/dev/null 2>&1; then
        setsid "$ANDROID_SSHD/bin/android-sshd-ctl.sh" supervisor-run </dev/null >> "$ANDROID_SSHD_SUPERVISOR_LOG" 2>&1 &
    else
        "$ANDROID_SSHD/bin/android-sshd-ctl.sh" supervisor-run </dev/null >> "$ANDROID_SSHD_SUPERVISOR_LOG" 2>&1 &
    fi
    supervisor_child="$!"
    migrate_daemon_cgroup "$supervisor_child" || true
    printf '%s\n' "$supervisor_child"
}

daemon_cgroup() {
    pid="${1:-}"
    case "$pid" in ''|*[!0-9]*) return 0 ;; esac
    [ -r "/proc/$pid/cgroup" ] || return 0
    tr '\n' ' ' < "/proc/$pid/cgroup" 2>/dev/null
}

daemon_session() {
    pid="${1:-}"
    case "$pid" in ''|*[!0-9]*) return 0 ;; esac
    [ -r "/proc/$pid/stat" ] || return 0
    stat_line="$(cat "/proc/$pid/stat" 2>/dev/null || true)"
    stat_tail="${stat_line#*) }"
    set -- $stat_tail
    printf '%s\n' "${4:-}"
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
    custom_pid="$(detach_daemon sh -c '
        exec "$1" --listen "$2" --account "$3" --shell "$4" --home "$5" --password-file "$6" --authorized-keys "$7" >> "$8" 2>&1
    ' _ \
        "$ANDROID_SSHD/bin/android-sshd-daemon" \
        "$ANDROID_SSHD_LISTEN:$ANDROID_SSHD_PORT" \
        "$ANDROID_SSHD_ACCOUNT" \
        "$ANDROID_SSHD_SHELL" \
        "$ANDROID_SSHD_HOME" \
        "$ANDROID_SSHD_PASSWORD_FILE" \
        "$ANDROID_SSHD_HOME/.ssh/authorized_keys" \
        "$ANDROID_SSHD_LOG")" || return 1
    printf '%s\n' "$custom_pid" > "$ANDROID_SSHD_PID_FILE"
}

start_dropbear() {
    ensure_dropbear_keys || return 1
    dropbear_pid="$(detach_daemon sh -c '
        exec "$1" -F -E -p "$2" -P "$3" -r "$4" >> "$5" 2>&1
    ' _ \
        "$ANDROID_SSHD/bin/dropbear" \
        "$ANDROID_SSHD_LISTEN:$ANDROID_SSHD_PORT" \
        "$ANDROID_SSHD_PID_FILE" \
        "$DROPBEAR_RSA_KEY" \
        "$ANDROID_SSHD_LOG")" || return 1
    printf '%s\n' "$dropbear_pid" > "$ANDROID_SSHD_PID_FILE"
}

start_openssh() {
    ensure_openssh_keys || return 1
    write_openssh_config || return 1
    export ANDROID_SSHD_ACCOUNT ANDROID_SSHD_HOME ANDROID_SSHD_WORKDIR ANDROID_SSHD_SHELL ANDROID_SSHD_CONFIG ANDROID_SSHD_PASSWORD_FILE HOME SHELL
    openssh_pid="$(detach_daemon sh -c 'exec "$1" -D -e -f "$2" >> "$3" 2>&1' _ "$ANDROID_SSHD/bin/sshd" "$OPENSSH_CONFIG" "$ANDROID_SSHD_LOG")" || return 1
    printf '%s\n' "$openssh_pid" > "$ANDROID_SSHD_PID_FILE"
}

request_start_sshd() {
    if [ "${ANDROID_SSHD_SUPERVISOR_MODE:-0}" = 1 ]; then
        start_sshd_direct
        return $?
    fi
    enqueue_supervisor_request start
}

request_stop_sshd() {
    if [ "${ANDROID_SSHD_SUPERVISOR_MODE:-0}" = 1 ]; then
        stop_sshd_direct
        return $?
    fi
    enqueue_supervisor_request stop
}

request_restart_sshd() {
    if [ "${ANDROID_SSHD_SUPERVISOR_MODE:-0}" = 1 ]; then
        stop_sshd_direct || return $?
        start_sshd_direct
        return $?
    fi
    enqueue_supervisor_request restart
}

start_supervisor() {
    ensure_dirs || return 1
    if supervisor_alive; then
        printf 'supervisor already running: pid %s\n' "$(supervisor_pid)"
        return 0
    fi
    rm -f "$ANDROID_SSHD_SUPERVISOR_PID_FILE" 2>/dev/null || true
    : > "$ANDROID_SSHD_SUPERVISOR_LOG" 2>/dev/null || true
    child_pid="$(detach_supervisor)" || return 1
    i=0
    while [ "$i" -lt 20 ]; do
        if supervisor_alive; then
            supervisor_running_pid="$(supervisor_pid 2>/dev/null || true)"
            migrate_daemon_cgroup "$supervisor_running_pid" || true
            printf 'supervisor started: pid %s\n' "$supervisor_running_pid"
            return 0
        fi
        pid_alive "$child_pid" || true
        sleep 0.2 2>/dev/null || sleep 1
        i=$((i + 1))
    done
    printf '%s\n' 'failed to start supervisor' >&2
    return 1
}

stop_supervisor() {
    if [ -r "$ANDROID_SSHD_SUPERVISOR_PID_FILE" ]; then
        pid="$(cat "$ANDROID_SSHD_SUPERVISOR_PID_FILE" 2>/dev/null | tr -d ' \r\n')"
        if pid_alive "$pid"; then
            kill "$pid" 2>/dev/null || true
            i=0
            while [ "$i" -lt 20 ]; do
                pid_alive "$pid" || break
                sleep 0.2 2>/dev/null || sleep 1
                i=$((i + 1))
            done
            pid_alive "$pid" && kill -9 "$pid" 2>/dev/null || true
        fi
    fi
    rm -f "$ANDROID_SSHD_SUPERVISOR_PID_FILE" "$ANDROID_SSHD_REQUEST_DIR"/*.request 2>/dev/null || true
    printf '%s\n' 'supervisor stopped'
}

enqueue_supervisor_request() {
    action="${1:-}"
    case "$action" in start|stop|restart) ;; *) printf 'unsupported supervisor action: %s\n' "$action" >&2; return 1 ;; esac
    ensure_dirs || return 1
    start_supervisor >/dev/null 2>&1 || { printf '%s\n' 'failed to start service supervisor' >&2; return 1; }
    req_id="$(next_request_id)"
    req="$(request_file "$req_id")"
    done_file="$(request_done_file "$req_id")"
    error_file="$(request_error_file "$req_id")"
    tmp="$req.tmp"
    printf '%s\n' "$action" > "$tmp" || return 1
    chmod 0600 "$tmp" 2>/dev/null || true
    mv "$tmp" "$req" || return 1
    i=0
    while [ "$i" -lt 80 ]; do
        if [ -r "$done_file" ]; then
            output="$(cat "$done_file" 2>/dev/null)"
            rm -f "$done_file" "$error_file" 2>/dev/null || true
            printf '%s\n' "$output"
            return 0
        fi
        if [ -r "$error_file" ]; then
            output="$(cat "$error_file" 2>/dev/null)"
            rm -f "$done_file" "$error_file" 2>/dev/null || true
            printf '%s\n' "$output" >&2
            return 1
        fi
        if ! supervisor_alive; then
            printf '%s\n' 'service supervisor exited before handling request' >&2
            return 1
        fi
        sleep 0.25 2>/dev/null || sleep 1
        i=$((i + 1))
    done
    printf '%s\n' 'service supervisor request timed out' >&2
    return 1
}

handle_supervisor_request() {
    req="$1"
    req_id="${req##*/}"
    req_id="${req_id%.request}"
    done_file="$(request_done_file "$req_id")"
    error_file="$(request_error_file "$req_id")"
    action="$(sed -n '1p' "$req" 2>/dev/null | tr -d ' \r\n')"
    rm -f "$req" 2>/dev/null || true
    output_file="$ANDROID_SSHD_TMP/supervisor.$req_id.out"
    case "$action" in
        start)
            if output="$(ANDROID_SSHD_SUPERVISOR_MODE=1 start_sshd_direct 2>&1)"; then
                printf '%s\n' "$output" > "$done_file"
            else
                printf '%s\n' "$output" > "$error_file"
            fi
            ;;
        stop)
            if output="$(ANDROID_SSHD_SUPERVISOR_MODE=1 stop_sshd_direct 2>&1)"; then
                printf '%s\n' "$output" > "$done_file"
            else
                printf '%s\n' "$output" > "$error_file"
            fi
            ;;
        restart)
            output="$(ANDROID_SSHD_SUPERVISOR_MODE=1 stop_sshd_direct 2>&1)"
            rc="$?"
            if [ "$rc" -eq 0 ]; then
                start_output="$(ANDROID_SSHD_SUPERVISOR_MODE=1 start_sshd_direct 2>&1)"
                rc="$?"
                output="${output}${output:+
}${start_output}"
            fi
            if [ "$rc" -eq 0 ]; then
                printf '%s\n' "$output" > "$done_file"
            else
                printf '%s\n' "$output" > "$error_file"
            fi
            ;;
        *)
            printf 'unsupported supervisor action: %s\n' "$action" > "$error_file"
            ;;
    esac
    rm -f "$output_file" 2>/dev/null || true
    chmod 0600 "$done_file" "$error_file" 2>/dev/null || true
}

supervisor_cleanup() {
    rm -f "$ANDROID_SSHD_SUPERVISOR_PID_FILE" 2>/dev/null || true
}

supervisor_run() {
    ensure_dirs || exit 1
    printf '%s\n' "$$" > "$ANDROID_SSHD_SUPERVISOR_PID_FILE" || exit 1
    chmod 0600 "$ANDROID_SSHD_SUPERVISOR_PID_FILE" 2>/dev/null || true
    migrate_daemon_cgroup "$$" || true
    trap 'supervisor_cleanup; exit 0' INT TERM HUP
    trap 'supervisor_cleanup' EXIT
    printf 'supervisor online pid=%s\n' "$$" >> "$ANDROID_SSHD_SUPERVISOR_LOG" 2>/dev/null || true
    while :; do
        for req in "$ANDROID_SSHD_REQUEST_DIR"/*.request; do
            [ -e "$req" ] || continue
            handle_supervisor_request "$req" >> "$ANDROID_SSHD_SUPERVISOR_LOG" 2>&1 || true
        done
        sleep 1
    done
}

start_sshd_direct() {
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
    i=0
    while [ "$i" -lt 10 ]; do
        if is_running; then
            running_daemon_pid="$(running_pid 2>/dev/null || true)"
            migrate_daemon_cgroup "$running_daemon_pid" || true
            printf 'started %s on %s:%s\n' "$provider" "$ANDROID_SSHD_LISTEN" "$ANDROID_SSHD_PORT"
            return 0
        fi
        sleep 0.5 2>/dev/null || sleep 1
        i=$((i + 1))
    done
    printf '%s\n' 'provider exited during startup' >&2
    return 1
}

stop_sshd_direct() {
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

set_listen() {
    load_config || return 1
    valid_listen "${1:-}" || { printf '%s\n' 'listen must be a valid IPv4 address, for example 0.0.0.0 or 127.0.0.1' >&2; return 1; }
    ANDROID_SSHD_LISTEN="$1"
    save_config || return 1
    printf 'listen set to %s\n' "$ANDROID_SSHD_LISTEN"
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
    if [ "$ANDROID_SSHD_AUTOSTART" = 1 ] && ! is_running; then
        request_start_sshd
    fi
}

status_text() {
    load_config || return 1
    provider="$(detect_provider 2>/dev/null || true)"
    pid="$(running_pid 2>/dev/null || true)"
    [ -n "$pid" ] && running=yes || running=no
    client="$(client_binary 2>/dev/null || true)"
    cgroup="$(daemon_cgroup "$pid" 2>/dev/null || true)"
    session="$(daemon_session "$pid" 2>/dev/null || true)"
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
    printf 'cgroup=%s\n' "${cgroup:-}"
    printf 'session=%s\n' "${session:-}"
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
        start) shift; request_start_sshd "$@" ;;
        stop) shift; request_stop_sshd "$@" ;;
        restart) shift; request_restart_sshd "$@" ;;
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
    printf '%s' "${1:-}" | tr '\t\r\n' '   ' | tr -d '\001\002\003\004\005\006\007\010\013\014\016\017\020\021\022\023\024\025\026\027\030\031\032\033\034\035\036\037' | sed 's/\\/\\\\/g; s/"/\\"/g'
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
    local_ip="$(detect_local_ip 2>/dev/null || true)"
    cgroup="$(daemon_cgroup "$pid" 2>/dev/null || true)"
    session="$(daemon_session "$pid" 2>/dev/null || true)"
    password=0; [ -s "$ANDROID_SSHD_PASSWORD_FILE" ] && password=1
    keys=0; [ -s "$ANDROID_SSHD_HOME/.ssh/authorized_keys" ] && keys=1
    supervisor_status=0
    supervisor_status_pid=""
    if supervisor_alive; then
        supervisor_status=1
        supervisor_status_pid="$(supervisor_pid 2>/dev/null || true)"
    fi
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
    printf ',"localIp":'; json_string "$local_ip"
    printf ',"cgroup":'; json_string "$cgroup"
    printf ',"session":'; json_string "$session"
    printf ',"supervisorRunning":'; json_bool "$supervisor_status"
    printf ',"supervisorPid":'; json_string "$supervisor_status_pid"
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
    supervisor_state=stopped
    supervisor_status_pid=""
    if supervisor_alive; then
        supervisor_state=running
        supervisor_status_pid="$(supervisor_pid 2>/dev/null || true)"
    fi
    output="$(printf 'data=%s\nsupervisor=%s\nsupervisorPid=%s\nhome=%s\nworkdir=%s\nshell=%s\nconfig=%s\nprovider=%s\nclient=%s\nport=%s\npath=%s' "$ANDROID_SSHD_DATA" "$supervisor_state" "$supervisor_status_pid" "$ANDROID_SSHD_HOME" "$ANDROID_SSHD_WORKDIR" "$ANDROID_SSHD_SHELL" "$ANDROID_SSHD_CONFIG" "${provider:-none}" "${client:-missing}" "$ANDROID_SSHD_PORT" "$PATH")"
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
            if output="$(request_start_sshd 2>&1)"; then api_result 1 start "$output"; else api_result 0 start "$output" "$output"; fi
            ;;
        stop)
            if output="$(request_stop_sshd 2>&1)"; then api_result 1 stop "$output"; else api_result 0 stop "$output" "$output"; fi
            ;;
        restart)
            if output="$(request_restart_sshd 2>&1)"; then api_result 1 restart "$output"; else api_result 0 restart "$output" "$output"; fi
            ;;
        set-port)
            if output="$(set_port "${1:-}" 2>&1)"; then api_result 1 set-port "$output"; else api_result 0 set-port "$output" "$output"; fi
            ;;
        set-listen)
            if output="$(set_listen "${1:-}" 2>&1)"; then api_result 1 set-listen "$output"; else api_result 0 set-listen "$output" "$output"; fi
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
    stop_supervisor >/dev/null 2>&1 || true
    stop_sshd_direct >/dev/null 2>&1 || true
    remove_wrappers
    rm -rf "$ANDROID_SSHD_DATA" 2>/dev/null || true
    printf '%s\n' 'test state removed'
}

case "${1:-status}" in
    init) init_module ;;
    install-wrappers) install_wrappers ;;
    remove-wrappers) remove_wrappers ;;
    supervisor-start) start_supervisor ;;
    supervisor-stop) stop_supervisor ;;
    supervisor-run) supervisor_run ;;
    start-direct) start_sshd_direct ;;
    stop-direct) stop_sshd_direct ;;
    exec-ssh) shift; exec_ssh "$@" ;;
    sshd) shift; sshd_cli "$@" ;;
    status) status_text ;;
    start) request_start_sshd ;;
    stop) request_stop_sshd ;;
    restart) request_restart_sshd ;;
    set-port) shift; set_port "${1:-}" ;;
    set-listen) shift; set_listen "${1:-}" ;;
    set-password) shift; load_config >/dev/null 2>&1 || true; set_password ;;
    set-autostart) shift; set_autostart "${1:-}" ;;
    doctor) api_doctor ;;
    logs) tail -n 160 "$ANDROID_SSHD_LOG" 2>/dev/null || true ;;
    cleanup-test-state) cleanup_test_state ;;
    api) shift; api_main "$@" ;;
    -h|--help|help)
        printf '%s\n' 'usage: android-sshd {status|start|stop|restart|set-port|set-listen|set-password|set-autostart|doctor|logs|cleanup-test-state}'
        ;;
    *) printf 'unknown command: %s\n' "$1" >&2; exit 1 ;;
esac
