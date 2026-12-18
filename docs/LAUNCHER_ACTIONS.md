# Launcher study: actions on search results

Exploration for after the core shell work, not a description of shipped behavior.

[Mercury OS](https://www.mercuryos.com/) suggests a useful question for Harmony:
when someone searches for an object, can the launcher offer the action they
need without sending them through an application first?

## First study

Compare ordinary search with a version that offers **verb + object** results.
Keep the empty launcher unchanged. A familiar app or file query must still
open the same result with Enter. Try one secondary action on the selected
result before introducing a separate command menu.

| Query | Candidate | What makes it possible |
| --- | --- | --- |
| `invoice.pdf` | Show in folder | The file manager can reveal the selected file. |
| `headphones` | Switch output to Headphones | Harmony sees an available output with a stable device ID. |
| `tomorrow` | Show tomorrow's agenda | Calendar can open on that date. Don't infer availability from incomplete calendars. |
| `message Marisa` | Draft a message to Marisa in a named app | The app exposes a supported compose action and the recipient is unambiguous. Otherwise omit it. |

The first two cases test different Linux integration paths. File actions
depend on the desktop environment; audio already has a controller in Harmony.
Start there. For third-party apps, compare desktop entry actions, supported
URI handlers and documented app interfaces. A launchable app doesn't imply
access to its contacts, messages or commands.

### Which action to try first

**Show in folder** can reuse the selected file's URI. `Launcher.chooseFile`
already checks that the active filename or content provider still owns the
result for this query. Keep that check. Try Shift+Enter with a hint only on
file rows, leaving ordinary Enter and emoji variants alone. Offer it only
when the file manager can select the item. Opening the parent directory
without selecting the file isn't the same action, particularly in a large
downloads folder.

**Switch output** needs more than a label match. The launcher doesn't own the
panel's live devices. `AudioDeviceState.selectDevice` rechecks a PipeWire
node, requests a default and waits for readback. Keep that responsibility
there. Don't cache a node ID across reconnects or present a successful switch
on request admission. Compare the interaction with the existing Volume
selector before adding a second way to choose a device.

## What to verify

- Can someone discover an action without adding permanent controls to search?
  Compare keystrokes and wrong activations with the existing route.
- Can the launcher distinguish two similarly named devices or files? Show
  enough context to choose, then recheck the target at activation.
- Does a missing provider leave ordinary results usable? Never invent a
  capability, turn query text into a shell command, or silently choose a
  different target.
- Can an existing surface finish the task? Let the owning app handle review
  and sending. For a local adjustment, use existing feedback rather than a
  second launcher confirmation.

Keep an action only if it saves a meaningful step without making ordinary
search less predictable.
