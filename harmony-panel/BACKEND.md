# Shell backend contract

Quickshell owns UI state, public IPC, and native services. Use Python for
resident observers and request handlers. Start them with their owning
surface or service, not on a keypress or click. Communicate asynchronously
over bounded requests. Don't block rendering on a reply.

Use QtCore for short-lived launcher handoffs, calculator queries and theme
commands. Starting a fresh Python interpreter added tens of milliseconds
to those actions in local tests. Measure the actual request path before
moving a resident to compiled code.

## Ownership

- `shell_coordinator.py` supervises panel, launcher, wallpaper, idle and
  notification residents independently. The launcher helper prepares icons
  and execs Quickshell. Readiness and shutdown address that same PID.
  Restarting only the panel preserves live notifications and launcher state.
- The panel shares monitors across outputs. Native NetworkManager and
  Bluetooth state stay in Quickshell. Python workers handle kernel inventory,
  pairing, Tailscale, calendar, weather, system stats and session requests.
  Captive portal probes and notices run on network events when enabled.
- `tunnels.py` subscribes to the user systemd manager and handles panel
  requests over one stdio connection. The manager supervises foreground
  OpenSSH instances independently of the panel. Only `active/running` is
  connected: the post-start hook waits for SSH to confirm the forward.
  A systemd job result and fresh state confirm each action, not admission.
- Screen brightness writes recheck device identity and range. External
  displays use serial-to-EDID matching, never the internal backlight.
  Keyboard reads skip monitor discovery. Compositor-specific operations
  belong in `compositor_backend.py`.
- The optional low-battery policy reuses `powermon/state.json` under the
  XDG state directory. Manual profile selection stays in the Battery menu.
  The idle resident owns keep-awake intent and the logind inhibitor.
- Notification history, DND and actions belong to the notification service.
  Its Python helper only relays PipeWire DND metadata.
- `screenshot.py --serve` handles capture and preview requests over a socket.
  Pillow handles composition and verification. The independent guardian
  keeps annotation and recovery alive if the listener dies. Listener death
  and stopping the whole systemd cgroup are different failure cases.

## Request handling

Keep requests typed and bounded. Validate frames and correlate replies with
the outstanding request. On disconnect, invalidate stale state and release
owned resources. Never replay a mutation whose outcome is unknown. Read
back the current state instead. Don't log request payloads or credentials.
