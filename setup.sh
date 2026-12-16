#!/bin/sh
installer_dir="$(dirname -- "$0")/deploy"
help_requested=
for argument do
    if [ "$argument" = --system-login ]; then
        installer="$installer_dir/install_login.py"
        if [ ! -f "$installer" ]; then
            printf '%s\n' 'System-login installation requires a source checkout or source archive.' >&2
            exit 2
        fi
        exec python3 -B "$installer" "$@"
    fi
    case "$argument" in
        -h|--help) help_requested=1 ;;
    esac
done
if [ -n "$help_requested" ] && [ -f "$installer_dir/install_login.py" ]; then
    python3 -B "$installer_dir/install.py" --help || exit
    printf '\nSystem-login options (pass --system-login):\n\n'
    exec python3 -B "$installer_dir/install_login.py" --system-login --help
fi
exec python3 -B "$installer_dir/install.py" "$@"
