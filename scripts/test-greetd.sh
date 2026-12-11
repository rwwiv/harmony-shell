#!/bin/sh
# Owner-run installation and activation from a retained plain VT, never a desktop.
set -eu
PATH=/usr/bin:/bin
export PATH

fail() {
    printf 'harmony-login-test: %s\n' "$1" >&2
    exit 1
}

case "$#:${1:-}" in
    0:) ;;
    1:--fingerprint|1:--password-first|1:--no-fingerprint) ;;
    1:--compositor-scaling|1:--content-scaling) ;;
    *) fail 'usage: test-greetd.sh [--fingerprint|--password-first|--no-fingerprint|--compositor-scaling|--content-scaling]' ;;
esac
case "${1:-}" in
    --fingerprint|--password-first|--no-fingerprint)
        # Authentication tests must not deploy unrelated work in this checkout.
        set -- --pam-only "$@"
        ;;
esac
[ "$(id -u)" -ne 0 ] || fail 'run as your normal user; the script invokes sudo where needed'
terminal=$(tty) || fail 'run from a retained plain VT after exiting the preview'
case "$terminal" in
    /dev/tty[2-9]|/dev/tty[1-9][0-9]*) ;;
    *) fail 'run from a plain VT other than VT1, not a desktop terminal or kmscon' ;;
esac
[ "${terminal#/dev/}" = "$(cat /sys/class/tty/tty0/active)" ] || fail 'the launching VT must be active'

source=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$source"
./setup.sh --system-login --check "$@"
configured_vt=$(python3 -B -c 'from pathlib import Path; import tomllib; print(tomllib.loads(Path("/etc/greetd/config.toml").read_text())["terminal"]["vt"])')
[ "$configured_vt" = 1 ] || fail 'this test script expects greetd configured on VT1; review custom VT settings manually'
sudo -v

trap 'rc=$?; if [ "$rc" -ne 0 ]; then
    printf "\nStopped after a failure. Recover from this VT with:\nsudo systemctl stop greetd.service && sudo systemctl start sddm.service\n" >&2
fi' EXIT

printf 'Stopping SDDM/greetd, applying the requested update, then starting greetd on VT1.\n'
sudo systemctl stop sddm.service greetd.service
sudo env PATH=/usr/bin:/bin ./setup.sh --system-login --install "$@"
sudo systemctl start greetd.service
printf 'greetd started. Keep the printed installer backup path and this VT for recovery.\n'
