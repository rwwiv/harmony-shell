"""Bounded reminder adapter. Opening never executes a reminder operation."""

import re
import subprocess
import sys
import time

from session_menu import execute, open_menu


def validate_minutes(value):
    if not re.fullmatch(r"[0-9]+", value):
        raise ValueError("Enter a positive whole number of minutes.")
    value = value.lstrip("0") or "0"
    # systemd's uint64 microseconds reserve all-ones for infinity. Leave room
    # for either absolute or monotonic timestamps, rounding up to whole minutes.
    maximum = 307445734561 - (int(max(time.time(), time.monotonic())) + 59) // 60
    if len(value) > 12 or not 1 <= int(value) <= maximum:
        raise ValueError(f"Minutes must be between 1 and {maximum} (systemd time range).")
    return value


def command(action, args):
    if action == "reminder.create" and len(args) == 2:
        return ["harmony-reminder", validate_minutes(args[0]), args[1]]
    if action == "reminder.list" and not args:
        return ["harmony-reminder", "show"]
    if action == "reminder.clear" and not args:
        return ["harmony-reminder", "clear"]
    raise ValueError("Invalid reminder action or arguments.")


def main():
    try:
        if sys.argv[1:] == ["open"]:
            open_menu("reminder", "open")
        elif len(sys.argv) >= 3 and sys.argv[1] == "run":
            execute(command(sys.argv[2], sys.argv[3:]), timeout=15)
        else:
            raise ValueError("Usage: reminder_menu.py open | run ACTION [MINUTES MESSAGE]")
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
        print("harmony-panel reminder: " + str(exc), file=sys.stderr, flush=True)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
