#!/bin/sh
for argument do
    if [ "$argument" = --system-login ]; then
        installer="$(dirname -- "$0")/deploy/install_login.py"
        if [ ! -f "$installer" ]; then
            printf '%s\n' 'System-login installation requires the full source checkout or archive, not a home-only payload.' >&2
            exit 2
        fi
        exec python3 -B "$installer" "$@"
    fi
done
exec python3 -B "$(dirname -- "$0")/deploy/install.py" "$@"
