#!/bin/sh
# Short-lived systemd hooks. The SSH master, not this script, is MainPID.
set -eu
control=${RUNTIME_DIRECTORY:?}/ctl
identity=${STATE_DIRECTORY:?}/listener
log=$RUNTIME_DIRECTORY/error
listener=${LOCAL_SOCKET:-}

fingerprint() {
    [ -S "$listener" ] && [ ! -L "$listener" ] || return 1
    [ "$(stat -c %u -- "$listener")" = "$(id -u)" ] || return 1
    LC_ALL=C TZ=UTC stat -c '%d:%i:%z' -- "$listener"
}

case "$1" in
    cleanup|stopped)
        # A failed start may never have owned the requested socket.
        if [ -f "$identity" ]; then
            IFS= read -r saved < "$identity"
            if [ -n "$listener" ] && current=$(fingerprint); then
                if [ "$listener:$current" = "$saved" ] ||
                   { [ "$STATE_DIRECTORY" = "$RUNTIME_DIRECTORY" ] && [ "$current" = "$saved" ]; }; then
                    unlink -- "$listener"
                fi
            fi
            rm -f -- "$identity"
        fi
        if [ "$1" = stopped ] && [ "${SERVICE_RESULT:-success}" != success ]; then
            if [ -s "$log" ]; then
                tail -c 4096 -- "$log" > "$STATE_DIRECTORY/failure.tmp"
            else
                printf 'Tunnel stopped: %s\n' "$SERVICE_RESULT" > "$STATE_DIRECTORY/failure.tmp"
            fi
            mv -f -- "$STATE_DIRECTORY/failure.tmp" "$STATE_DIRECTORY/failure"
            cat "$STATE_DIRECTORY/failure" >&2
        fi
        ;;
    forward)
        case "$DIRECTION" in
            local) flag=-L ;;
            remote) flag=-R ;;
            *) echo 'invalid forwarding direction' >&2; exit 1 ;;
        esac
        # Bound by the unit's timeout wrapper. Never retry a possibly accepted request.
        while [ ! -S "$control" ]; do
            kill -0 "${MAINPID:?}" 2>/dev/null || exit 1
            sleep 0.05
        done
        # Only talk to this instance's master. No fallback transport or
        # secondary connection, even if the master dies during the handshake.
        /usr/bin/ssh -F none -E "$log" -o ProxyCommand=/usr/bin/false -o BatchMode=yes \
            -S "$control" -O forward "$flag" "$FORWARD" -- harmony.invalid
        if [ -n "$listener" ]; then
            current=$(fingerprint)
            printf '%s:%s\n' "$listener" "$current" > "$identity.tmp"
            mv -f -- "$identity.tmp" "$identity"
        fi
        ;;
    *) exit 2 ;;
esac
