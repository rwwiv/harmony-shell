#!/bin/sh
# Owner-run rollout of the reviewed compositor-scaling payload.
set -eu
PATH=/usr/bin:/bin
export PATH

[ "$(id -u)" -ne 0 ] || { printf '%s\n' 'Run as your normal user, not root.' >&2; exit 1; }
terminal=$(tty)
case "$terminal" in
    /dev/tty[2-9]|/dev/tty[1-9][0-9]*) ;;
    *) printf '%s\n' 'Run from a plain spare VT, not VT1, kmscon, or the desktop.' >&2; exit 1 ;;
esac
[ "${terminal#/dev/}" = "$(cat /sys/class/tty/tty0/active)" ] || {
    printf '%s\n' 'The launching VT must be active.' >&2; exit 1
}
cd "$(dirname "$0")"
payload=/tmp/opencode/harmony-greeter-rollout/payload

graphical_targets() {
    timeout 3s systemctl --user list-units --type=target \
        --state=active,activating,deactivating,reloading \
        --no-legend --plain --no-pager 'graphical-session*.target' 'wayland-session*@*.target'
}

wait_for_graphical_teardown() {
    printf '%s\n' 'Waiting for the previous graphical session to stop.'
    for attempt in $(seq 1 30); do
        targets=$(graphical_targets) || {
            printf '%s\n' 'Cannot query the user service manager; not starting greetd.' >&2
            return 1
        }
        [ -n "$targets" ] || return 0
        sleep 1
    done
    printf 'Graphical session targets did not stop; not starting greetd:\n%s\n' "$targets" >&2
    return 1
}

./setup.sh --system-login --check --compositor-scaling
./setup.sh --system-login --dry-run --compositor-scaling --payload "$payload"
graphical_targets >/dev/null
sudo -v

trap 'rc=$?; if [ "$rc" -ne 0 ]; then
    printf "\nRecover from this VT with:\nsudo systemctl stop greetd.service && sudo systemctl start sddm.service\n" >&2
fi' EXIT
sudo systemctl stop sddm.service greetd.service
sudo env PATH=/usr/bin:/bin ./setup.sh --system-login --install --compositor-scaling --payload "$payload"
wait_for_graphical_teardown
sudo systemctl start greetd.service
printf '%s\n' 'Test login on VT1. SDDM remains the boot default until the separate switch.'
