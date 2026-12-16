#!/usr/bin/python3
"""Read the greeter's display roster from AccountsService, not PAM policy."""

import json
import re
import subprocess
import sys
import time


SERVICE = "org.freedesktop.Accounts"
MANAGER = "/org/freedesktop/Accounts"


def bus_reply(deadline, *args):
    remaining = deadline - time.monotonic()
    if remaining <= 0:
        raise TimeoutError
    reply = subprocess.run(
        ["/usr/bin/busctl", "--system", "--json=short", *args],
        check=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=remaining,
    )
    return [json.loads(line) for line in reply.stdout.splitlines()]


def property_value(reply, signature):
    if reply["type"] != signature:
        raise ValueError("unexpected D-Bus signature")
    return reply["data"]


def usable_text(value):
    return (isinstance(value, str) and 0 < len(value.encode("utf-16-le")) <= 512
            and not any(ord(char) < 32 or ord(char) == 127 for char in value))


def discover(deadline):
    [reply] = bus_reply(deadline, "call", SERVICE, MANAGER, SERVICE, "ListCachedUsers")
    [paths] = property_value(reply, "ao")
    if not isinstance(paths, list) or len(paths) > 256:
        raise ValueError("unexpected directory size")
    accounts = {}
    for path in paths:
        if not re.fullmatch(r"/org/freedesktop/Accounts/User[0-9]+", path):
            raise ValueError("invalid user path")
        if path == MANAGER + "/User0":
            continue
        system, username, real_name = bus_reply(
            deadline, "get-property", SERVICE, path, SERVICE + ".User", "SystemAccount", "UserName", "RealName",
        )
        if property_value(system, "b") is not False:
            continue
        name = property_value(username, "s")
        label = property_value(real_name, "s")
        if usable_text(name) and name.strip() == name and name not in ("root", "greeter"):
            accounts[name] = {"id": name, "label": label if usable_text(label) and label.strip() else name}
    return sorted(accounts.values(), key=lambda account: account["id"])


def main():
    try:
        accounts = discover(time.monotonic() + 3)
    except (OSError, subprocess.SubprocessError, TypeError, ValueError, KeyError):
        # Never print bus payloads or account metadata to the journal.
        return 1
    print(json.dumps(accounts))
    return 0


if __name__ == "__main__":
    sys.exit(main())
