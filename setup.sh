#!/bin/sh
exec python3 -B "$(dirname -- "$0")/deploy/install.py" "$@"
