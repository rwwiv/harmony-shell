#!/usr/bin/env bash
# Lightweight IPC only. Never starts the panel/service or replays failed actions.
set -euo pipefail
case "${1:-}" in
    start|stop|toggle|available) ;;
    *) printf 'Usage: bash dictation.sh {start|stop|toggle|available}\n' >&2; exit 2 ;;
esac
config="${HARMONY_PANEL_CONFIG:-${HARMONY_SHARE_ROOT:-${XDG_DATA_HOME:-$HOME/.local/share}/harmony}/panel.qml}"
result=$(timeout --kill-after=1s 2s qs ipc --path "$config" call -- dictation "$1")
[[ "$result" == true ]]
