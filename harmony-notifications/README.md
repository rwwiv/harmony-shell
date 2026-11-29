# Harmony notification service

The `notifications.qml` entrypoint owns the complete notification system: reception,
native actions and images, live cards, history, DND and notification IPC. The
Harmony shell (currently `harmony-panel.service`) owns the bar, its other popups
and the regular OSD through `panel.qml`. Both files share `~/.local/share/harmony`
as their configuration root; neither needs a sibling-config import or service
symlink. Restarting that shell does not restart these notification
windows or their timers.

History is session memory, capped at 50 ended non-transient entries. Restarting
this service or logging out loses it. QML reloads retain native objects and reload
memory. Service mode never instantiates, reads or writes the old recovery journal;
it neither imports nor deletes it. DND's existing runtime preference file remains
separate from notification history.

## IPC

Address this configuration directly, not the panel:

```sh
quickshell ipc --path ~/.local/share/harmony/notifications.qml call notifications history
quickshell ipc --path ~/.local/share/harmony/notifications.qml call notifications unreadCount
quickshell ipc --path ~/.local/share/harmony/notifications.qml listen notifications unreadCountChanged
```

The existing `dismiss`, `dismissAll`, `invoke`, `restore`, `ready`, `unseen` and
`dnd toggle` commands live here too. `historyOnScreen <screen-name> <keyboard>`
preserves the panel button's screen. `dnd set <bool>` accepts explicit intent.
Boolean acknowledgments retain the existing admission semantics; they do not
claim an action has completed. Unresolved mutations are never automatically
replayed after a failure.
Require the expected response as well as a successful exit: installed QS 0.3.2
can return exit 0 with `Target not found.` when a target does not exist.

The shell's `NotificationStatus` queries an initial scalar `notifications status`
and subscribes to `statusChanged`. Status includes epoch/revision, readiness,
missed count, history visibility and confirmed DND state, never notification
contents, images or action objects. Subscription confirmation closes the startup
race; stale query responses cannot overwrite newer signals. Disconnect clears
the badge and disables commands, with bounded retry and no backend takeover.
`unreadCount` names the existing missed/unseen count, not the size of history.

Small `notifications context` calls convey shell screen reservations, popup
overlap, focus ownership and exclusive/capture state. A two-second renewal keeps
that context alive; six seconds without renewal clears popup ownership, but
retains an active capture hold until fresh context explicitly releases it. A
restarted service starts suppressed until the shell confirms capture is inactive.
This is presentation
coordination, not notification-state polling. Capture waits for acknowledgment
of current suppression before starting its helper; a missing service prevents
capture rather than risking a notification in the image. The helper also checks
the compositor for mapped capture/news/history layers before executing capture;
an IPC acknowledgment alone does not prove compositor unmapping.

## Owner-run cutover

Nothing in the implementation enables or restarts live services. Before switching,
verify native screen placement, history focus/grab behavior, popup overlap and
capture suppression. The history process cannot include another process's bar
window objects in its native focus grab; shell-popup coordination is delivered
over IPC and needs native verification. Offline fixtures do not prove compositor
focus, blur or frame delivery.

The staged unit has only graphical-session lifetime, not panel lifetime. The
drop-in orders startup without propagating panel restarts to this service.
The root `setup.sh` installs the current units from `systemd/`, backing up changed
files without enabling anything. Review the installed definitions before activation.

Stop the existing notification owner and any competing autostart before starting
the new one. For an existing native-panel setup, after that review:

```sh
systemctl --user stop harmony-panel.service
mkdir -p ~/.config/harmony
touch ~/.config/harmony/notification-service
systemctl --user daemon-reload
systemctl --user enable --now harmony-notifications.service
systemctl --user start harmony-panel.service
timeout --foreground --kill-after=1s 2s quickshell ipc \
  --path ~/.local/share/harmony/notifications.qml call notifications ready
```

Confirm `true`, then verify the native behavior above. If Mako currently owns the
name, stop its actual startup mechanism first; these commands do not stop or
disable Mako for you. The shell does not cold-start or fall back to a different
owner when the service is unavailable.

For rollback to the old native backend:

```sh
systemctl --user stop harmony-panel.service
systemctl --user disable --now harmony-notifications.service
rm -- ~/.config/harmony/notification-service
systemctl --user start harmony-panel.service
```

The in-process native path may recover its old pre-cutover journal; service-only
history is intentionally lost. Native notifications are the shell's default,
not a separate configuration option. Mako is no longer a shell fallback.

## Verification

Run `make check` from the source root for syntax validation. The previous suite
has been removed pending a rewrite. Static checks never claim the notification
name, open a surface, or establish capture suppression. Those behaviors require
the explicit owner-run cutover checks above.
