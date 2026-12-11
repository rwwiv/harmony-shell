#!/bin/sh
set -eu

[ -n "${GREETD_SOCK:-}" ] && [ -S "$GREETD_SOCK" ] || exit 1
case ${HARMONY_GREETER_PID:-} in
    ''|*[!0-9]*) printf 'harmony-login operation=ui result=failed reason=missing-compositor-pid\n' >&2; exit 1 ;;
esac
[ "$HARMONY_GREETER_PID" -gt 1 ] || exit 1
case ${HARMONY_GREETER_QUICKSHELL:-} in
    /*) ;;
    *) printf 'harmony-login operation=ui result=failed reason=missing-runtime-path\n' >&2; exit 1 ;;
esac
[ -x "$HARMONY_GREETER_QUICKSHELL" ] || exit 1
# Linux /bin/sh supports the core-size limit; keep credential processes dump-free.
# shellcheck disable=SC3045
ulimit -c 0 || exit 1

rc=0
"$HARMONY_GREETER_QUICKSHELL" --path /usr/share/harmony/greeter.qml || rc=$?

# greetd must regain the seat after either a launch acknowledgement or UI failure.
if ! /usr/bin/timeout --signal=TERM --kill-after=1s 3s /usr/bin/swaymsg exit >/dev/null; then
    printf 'harmony-login operation=stop-compositor result=ipc-failed\n' >&2
    if ! kill -TERM "$HARMONY_GREETER_PID"; then
        printf 'harmony-login operation=stop-compositor result=signal-failed\n' >&2
    fi
    rc=1
fi
exit "$rc"
