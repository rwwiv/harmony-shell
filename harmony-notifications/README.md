# Harmony notification service

The `notifications.qml` entrypoint owns reception, native actions and images,
live cards, history data, DND and notification IPC. The panel owns the history
menu, using the same popup, focus and motion as Battery and Audio. Both
entrypoints share `~/.local/share/harmony`
as their configuration root; neither needs a sibling-config import or service
symlink. Restarting the panel closes the menu but preserves live cards and timers.

History is session memory, capped at 50 ended non-transient entries. Restarting
this service or logging out loses it. QML reloads retain native objects and reload
memory. DND's runtime preference file is separate from notification history.

## IPC

Address this configuration directly, not the panel:

```sh
quickshell ipc --path ~/.local/share/harmony/notifications.qml call notifications history
quickshell ipc --path ~/.local/share/harmony/notifications.qml call notifications unreadCount
quickshell ipc --path ~/.local/share/harmony/notifications.qml listen notifications unreadCountChanged
```

The existing `dismiss`, `dismissAll`, `invoke`, `restore`, `ready`, `unseen` and
`dnd toggle` commands live here too. `historyOnScreen <screen-name> <keyboard>`
requests a specific screen. Both history commands forward a one-shot request
to the connected panel, which selects the anchor and owns the window.
`dnd set <bool>` accepts explicit intent.
Boolean acknowledgments retain the existing admission semantics; they do not
claim an action has completed. Unresolved mutations are never automatically
replayed after a failure.
Require the expected response as well as a successful exit: installed QS 0.3.2
can return exit 0 with `Target not found.` when a target does not exist.

The shell's `NotificationStatus` queries an initial scalar `notifications status`
and subscribes to `statusChanged`. Status includes epoch/revision, readiness,
missed count, history revision and confirmed DND state, never notification
contents, images or action objects. Subscription confirmation closes the startup
race; stale query responses cannot overwrite newer signals. Disconnect clears
the badge and disables commands, with bounded retry and no backend takeover.
`unreadCount` names the existing missed/unseen count, not the size of history.

An open menu reads `historySnapshot` on revision changes. It receives display
data, not native objects. `historyDismiss` and `historyInvoke` return the
service epoch and row versions, not message text or a command. The service
checks the captured generation before dispatch. Never log snapshot replies.

Small `notifications context` calls convey shell screen reservations, popup
overlap, history visibility and exclusive/capture state. A two-second renewal keeps
that context alive; six seconds without renewal releases the history hold, but
retains an active capture hold until fresh context explicitly releases it. A
restarted service starts suppressed until the shell confirms capture is inactive.
This is presentation
coordination, not notification-state polling. Screenshots leave live cards and
open history visible by default and block opening or toggling history during
selection. The launcher requires context acknowledgment before starting the
worker. When `notifications.includeInScreenshots` is `false`, the panel unmaps
history and the worker checks live cards. The worker always waits for the
previous screenshot selector and preview to unmap; acknowledgment alone does
not prove compositor unmapping.

## Activation

Nothing in the implementation enables or restarts live services. Before switching,
verify native screen placement, history focus, module switching and
capture suppression. Offline fixtures do not prove compositor
focus, blur or frame delivery.

The shell coordinator starts the notification resident independently of the
panel. A panel-only restart preserves live notifications and in-memory
history; restarting the entire shell does not. No separate enable command is
required. Disable the old `harmony-notifications.service` if it was enabled.
The root `setup.sh` installs the current units from `systemd/`, backing up changed
files without enabling anything. Review the installed definitions before activation.

Stop the existing notification owner and any competing autostart before starting
Harmony. Then start the panel and check that the notification service is ready:

```sh
systemctl --user daemon-reload
systemctl --user start harmony-shell.service
timeout --foreground --kill-after=1s 2s quickshell ipc \
  --path ~/.local/share/harmony/notifications.qml call notifications ready
```

Confirm `true`, then verify the native behavior above. If Mako currently owns the
name, stop its actual startup mechanism first; these commands do not stop or
disable Mako for you. The shell does not cold-start or fall back to a different
owner when the service is unavailable.

## Verification

Run `make check` from the source root for syntax validation. The previous suite
has been removed pending a rewrite. Static checks never claim the notification
name, open a surface, or establish capture suppression. Those behaviors require
owner verification on the running desktop.

For a native review, run `./scripts/test-notifications.sh` from the source root.
It sends a burst of sample messages and keeps the invitation actionable until
you respond or five minutes elapse. Its actions don't change anything.

- Watch the live stack fill from the bottom. Scroll in both directions and
  check that the overflow edges stay clear of the bar. Move the pointer away
  and check that timers resume and exits slide from where the cards were.
- Switch Battery → bell → Controls → bell, then press Escape. Check that
  the popup moves without flashing and focus returns to the previous window.
  In history, check source disclosure, action overflow, scoped clear and Clear all.
- With Do not disturb enabled, send a few samples, then disable it. Unseen
  non-transient messages should produce one catch-up summary, not a replay.
- With notifications visible, capture a region across their former bounds
  with `notifications.includeInScreenshots` off. Verify the saved image excludes
  both live cards and open history. With inclusion enabled, verify content that
  was visible when capture started is included. Use sample messages for this check.
- Repeat the burst and popup switch with reduced motion enabled. Scrolling
  and actions should still work without decorative entrance or exit motion.
