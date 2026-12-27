# Shell backend contract

The shell owns one critical backend process. The backend supplies capabilities
Quickshell cannot provide; it does not own UI, compositor state, public shell
IPC, or a parallel copy of native service state. Python is the first
implementation, not part of the wire contract.

## Ownership

| Capability | Boundary |
| --- | --- |
| Panel, app launcher, regular OSD, PipeWire audio/MPRIS, tray, UPower and power profiles | Quickshell. Backend provides only missing readings and device operations. |
| System readings, battery kernel details, brightness and keyboard device bridges, lock LED state and mute LEDs | Backend where a resident observer or arbiter is needed. Retain `brightnessctl`, `pactl` and compositor readbacks where used. Compositor events and display policy stay in the shell. |
| NetworkManager and BlueZ | Native Quickshell reads and operations where supported. Backend adds netlink/`ip` route details, interface-bound portal probes and the BlueZ pairing agent. Prompts and connection selection stay in the shell. |
| Tailscale, tunnels, EasyEffects, recorder | Backend for state or serialized requests if resident; keep the existing external tools/services as authorities. No encoder or generic capture pipeline. |
| Keep awake, idle daemon and system actions | Backend owns the logind idle FD, intent persistence and confirmed systemd jobs. Session UI keeps confirmation and policy. Preserve logout/power handoff and return-to-shell behavior before moving any session listener; never expose arbitrary command execution. |
| Calendar, weather, dictation | Backend owns bounded requests and watches where migrated: GOA and Google Calendar, GeoClue and forecast, and Voxtype configuration/service state. Providers and Voxtype's separately hosted OSD retain their own lifetimes. |
| Notifications | Native notification ownership, live cards, history, actions, DND policy and presentation stay in Quickshell. Backend only bridges PipeWire metadata. Portal notices remain native notifications, not a second notification owner. |
| Screenshots, authentication and desktop handoffs | Keep the screenshot listener and image guardian outside this worker. The panel owns a separate resident Quickshell capture worker to isolate its scene-graph settings; it only maps capture surfaces for a request. Verify listener death separately from a systemd cgroup stop. Polkit, lock and greeter remain independent. Leave one-shot launch, theme and other handoffs outside unless they need resident coordination. |

## Transport and state

Use a per-shell Unix stream socket under its private runtime directory. Use
UTF-8 JSON objects, one newline-delimited frame at a time, with a maximum of
64 KiB per frame including the delimiter. Never pass secrets in filenames,
argv, environment, logs or subscription snapshots. The socket is not a trust
boundary against other processes with the same effective UID.

- Client sends `{"version":1,"type":"hello"}`. Server responds with the
  negotiated version, `type:"hello"` and an opaque `epoch` identifying its
  instance. No subscriptions or intents before the handshake.
- `subscribe` names a `capability`. The server sends an initial `snapshot`
  and then replacement snapshots. Each has `capability`, `epoch`, a strictly
  increasing `revision`, `status` (`ready`, `stale`, or `unavailable`) and a
  capability-specific `data` object or `null`. Optional unsupported readings
  can be `null` inside a ready snapshot. Clients ignore obsolete revisions.
- `ping` and `pong` correlate with `id`. Heartbeats prove the connection and
  dispatcher are healthy, not that a dependency or action succeeded.
- `request` names `capability`, `operation`, a connection-local `id`,
  `timeoutMs` and typed `args`. `accepted` means admitted; a terminal `reply`
  contains `id`, `ok` and either `result` or a stable error code. The server
  caps deadlines, outstanding work and buffered frames. It must not silently
  drop replies or leave slow clients blocking other domains. Only replaceable
  snapshots may be coalesced. Invalid protocol closes the connection.
- Stateful prompts use a transaction ID, explicit expiry, and typed response.
  A disconnect cancels prompts and releases connection-owned resources.
  Reconnect reads fresh state; it does not replay mutations. Readback resolves
  actions whose outcome was unknown on disconnect.

## Lifetime and rollout

The host starts the child and gives it a parent-lifetime pipe. The child exits
on EOF or service stop, releases leases and reaps owned commands. The primary
host requires a handshake within 5 seconds and a reply to each heartbeat
within 5 seconds; it checks every 5 seconds. Startup failure, unexpected exit
or a broken critical link makes the host exit unsuccessfully so the existing
systemd restart policy governs both. An intentional service stop is not a
failure. Dependency loss and bad readings affect only their capability and
must not obstruct the dispatcher.

Migrate stats first, with warm hidden sampling, the existing delayed expansion
refresh, and nullable readings. The primary panel opts into the stats backend
with `HARMONY_SHELL_BACKEND=1`; otherwise it runs the existing stats helper.
In the backend, `system.stats` publishes `cpu`, `memory`, `disk`,
`temperature`, `temperatureHigh` and `uptimeSeconds`; `setActive` accepts an
`active` boolean and changes only the sampling cadence. Then migrate Keep
awake and test inhibitor FD
release on disconnect and owner change. Its persisted intent is separate from
the live lease; restoration must be explicit. Migrate other owners in the
table only after defining their typed data and testing failure and readback
with fake dependencies. During rollout select either the old helper or its
backend capability at startup, never both. Do not log payloads.

The app launcher and notifications have their own Quickshell processes under
the shell coordinator. A panel-only restart preserves them. Restarting the
whole unit drops live cards and in-memory notification history. Hiding the bar
only unmaps bar surfaces. The backend is not its own systemd unit, and Polkit
is not part of the shell unit.
