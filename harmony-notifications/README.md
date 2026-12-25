# Harmony notification service

The `notifications.qml` resident receives notifications and owns live cards,
history data, native actions and Do not disturb. The panel shows history in its
shared popup. A panel restart preserves cards and history; restarting the
notification resident or logging out loses them. History is in memory and
keeps up to 50 ended non-transient entries.

## Activation

Follow the [shell activation guide](../README.md#connect-your-desktop). The
coordinator starts this resident; do not enable a separate notification unit or
leave another notification server running. Setup does not stop competitors.
Confirm the resident is ready with:

```sh
quickshell ipc --path ~/.local/share/harmony/notifications.qml call notifications ready
```

Check for `true`, not just exit status 0.

## History and screenshots

Open history from the panel bell or `harmony-menu notifications history`. To inspect
the IPC, address `notifications.qml`, not `panel.qml`:

```sh
quickshell ipc --path ~/.local/share/harmony/notifications.qml call notifications history
quickshell ipc --path ~/.local/share/harmony/notifications.qml call notifications unreadCount
```

`unreadCount` is the missed count, not the history size. Action acknowledgments
mean admission, not completion. The panel warms read-only history while closed
and acquires versioned action authority only after opening. Do not log snapshot
replies; they can contain notification content.

Screenshots include live cards and open history by default. Set
`notifications.includeInScreenshots` to `false` to suppress both. The separate
`appearance.notificationGrouping` setting changes only history layout.

`appearance.adwaitaPopups` also styles incoming cards and their overflow edges.
It does not change delivery, expiry, actions, or stacking.

## Checks

`make check` checks syntax. On your desktop, `./scripts/test-notifications.sh`
sends sample messages. Use them to check live overflow and dismissal, history
focus and actions, DND catch-up, and screenshot inclusion and exclusion.
Repeat with reduced motion if changing presentation.
