#!/bin/sh
# Launched only as greetd's unprivileged greeter user.
set -eu

fail() {
    printf 'harmony-login operation=start result=failed reason=%s\n' "$1" >&2
    exit 1
}

[ "$(/usr/bin/id -u)" -ne 0 ] || fail root-user-refused
[ "$#" -le 1 ] || fail invalid-runtime-arguments
quickshell=${1:-/usr/bin/quickshell}
case "$quickshell" in
    /*) ;;
    *) fail runtime-path-must-be-absolute ;;
esac
[ -n "${GREETD_SOCK:-}" ] && [ -S "$GREETD_SOCK" ] || fail greetd-socket-unavailable
[ -n "${XDG_RUNTIME_DIR:-}" ] && [ -d "$XDG_RUNTIME_DIR" ] && [ -w "$XDG_RUNTIME_DIR" ] || fail runtime-directory-unavailable
[ -x /usr/bin/sway ] && [ -x /usr/bin/systemd-cat ] && [ -x "$quickshell" ] || fail missing-runtime
[ -r /etc/harmony/login.json ] && [ -r /etc/harmony/greeter.sway ] || fail missing-configuration
# Linux /bin/sh supports the core-size limit; keep credential processes dump-free.
# shellcheck disable=SC3045
ulimit -c 0 || fail cannot-disable-core-dumps

# Prevent accidental nesting; Sway establishes a fresh display for its child UI.
unset DISPLAY WAYLAND_DISPLAY SWAYSOCK HYPRLAND_INSTANCE_SIGNATURE
unset QT_PLUGIN_PATH QML_IMPORT_PATH QML2_IMPORT_PATH QT_QPA_PLATFORMTHEME QT_STYLE_OVERRIDE
export HARMONY_GREETER_PID=$$
export HARMONY_GREETER_QUICKSHELL="$quickshell"
export QT_QPA_PLATFORM=wayland
export QT_QUICK_BACKEND=software
export QS_DISABLE_CRASH_HANDLER=1
export QT_LOGGING_RULES='quickshell.service.greetd.debug=false'
# systemd-cat execs in place, preserving the compositor PID used by run-ui.
exec /usr/bin/systemd-cat --identifier=harmony-greeter --priority=info --stderr-priority=err -- \
    /usr/bin/sway --config /etc/harmony/greeter.sway
