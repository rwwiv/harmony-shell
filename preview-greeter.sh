#!/bin/sh
# Owner-run dummy greeter on physical outputs from a logged-in plain spare VT.
set -eu
source=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec /usr/bin/python3 -B "$source/scripts/vt-preview.py" greeter \
    --scale-owner compositor \
    --quickshell /opt/quickshell-greetd/bin/quickshell "$@"
