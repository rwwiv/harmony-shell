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
- While firewalld owns its bus name, `wifi_zone.py` reads the saved profile of the
  active Wi-Fi station. Before applying, it checks the active connection,
  profile UUID, previous zone and live zone list again. NetworkManager owns
  authorization and persistence; Harmony does not edit firewalld rules.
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
- `screenshot_handler.Session` handles capture and preview requests over the
  shared panel socket.
  Pillow handles composition and verification. The independent guardian
  keeps annotation and recovery alive if the listener dies. Listener death
  and stopping the whole systemd cgroup are different failure cases.

## Request handling

Keep requests typed and bounded. Validate frames and correlate replies with
the outstanding request. On disconnect, invalidate stale state and release
owned resources. Never replay a mutation whose outcome is unknown. Read
back the current state instead. Don't log request payloads or credentials.

### Panel server transport

`ScreenshotService.qml` starts `backend_server.py` at panel startup. Only
`screenshot.*` operations are registered. Pass an unused absolute path
`$XDG_RUNTIME_DIR/harmony-panel-<id>.sock` in the private, user-owned runtime
directory. The ID must match `[A-Za-z0-9_-]+`. The server does not replace
an existing endpoint.

Requests are newline-delimited UTF-8 JSON objects, at most 64 KiB including the
newline: `{"version":1,"id":1,"operation":"name","args":{}}`. IDs are positive,
strictly increasing signed 32-bit integers per connection. Replies carry the
same `id` and `ok`, plus `result` or an `error` code (`unknown_operation`,
`busy`, `timeout`, or `internal_error`). Replies can arrive out of order, but
screenshot requests run in wire order per connection. Each gets 30 seconds
once dispatch starts. A request timeout, malformed frame or stalled socket
closes only that connection. Keep the connection open for replies. Disconnect
cancels queued requests but waits for active screenshot work to finish before
closing the session.

Each async handler gets a five-second cooperative deadline. Use a request-local
task group for any child work that should share that deadline. Don't block the
event loop or assume cancellation rolls back a write.
