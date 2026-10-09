#!/usr/bin/env bash
set -euo pipefail

mode=${1:-threaded}
if [[ $# -gt 1 || ( $mode != threaded && $mode != basic && $mode != fixed ) ]]; then
  printf 'Usage: bash %s [threaded|basic|fixed]\n' "$0" >&2
  exit 2
fi

directory=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
config=ResizeProbe.qml
render_loop=$mode
if [[ $mode == fixed ]]; then
  config=FixedResizeProbe.qml
  render_loop=threaded
fi
umask 077
log_directory=${XDG_STATE_HOME:-$HOME/.local/state}/harmony-panel/resize-probe
mkdir -p -- "$log_directory"
log=$(mktemp "$log_directory/$mode-XXXXXXXX.log")
printf 'Resize probe (%s), stops after 90 seconds or Ctrl+C.\nTrace: %s\n' "$mode" "$log"
printf 'Click Details repeatedly. Wi-Fi controls is inert; no live services are loaded.\n'

# Only this standalone process gets protocol logging and the selected render loop.
exec timeout --foreground --signal=TERM --kill-after=5s 90s \
  env WAYLAND_DEBUG=client QSG_INFO=1 QSG_RENDER_LOOP="$render_loop" \
  quickshell --no-color --log-times --path "$directory/$config" \
  >"$log" 2>&1
