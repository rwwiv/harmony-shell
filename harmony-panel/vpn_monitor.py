#!/usr/bin/env python3
"""Serialized Tailscale controller. Only normalized, non-authentication data leaves it."""

import ipaddress
import json
import os
import re
import selectors
import signal
import subprocess
import sys

TIMEOUT = 4
INTERVAL = 10
# Starting is brief; poll quickly so the connecting state is seen and cleared.
CONNECTING_INTERVAL = 1
SUGGEST_UI_CAP = "suggest-exit-node-ui"
STATES = {
    "Running": "connected",
    "Stopped": "disconnected",
    "Starting": "connecting",
    "NeedsLogin": "needs-login",
    "NeedsMachineAuth": "needs-approval",
    "NoState": "not-ready",
    "InUseOtherUser": "other-user",
}
PREFERENCES = ("accept-dns", "accept-routes", "exit-node-allow-lan-access")


class Failure(Exception):
    pass


def text(value):
    if (
        not isinstance(value, str)
        or len(value) > 512
        or any(ord(c) < 32 for c in value)
    ):
        raise Failure("invalid-response")
    return value


def identifier(value):
    if not isinstance(value, str) or not re.fullmatch(r"[A-Za-z0-9_:-]{1,128}", value):
        raise Failure("invalid-response")
    return value


def addresses(value):
    if not isinstance(value, list):
        raise Failure("invalid-response")
    try:
        return [str(ipaddress.ip_address(text(item))) for item in value]
    except ValueError as error:
        raise Failure("invalid-response") from error


def accounts(payload):
    if not isinstance(payload, list):
        raise Failure("invalid-response")
    result = []
    for row in payload:
        if not isinstance(row, dict) or type(row.get("selected")) is not bool:
            raise Failure("invalid-response")
        result.append(
            {
                "id": identifier(row.get("id")),
                "label": text(row.get("account")),
                "tailnet": text(row.get("tailnet")),
                "selected": row["selected"],
            }
        )
    if (
        len({row["id"] for row in result}) != len(result)
        or sum(row["selected"] for row in result) > 1
    ):
        raise Failure("invalid-response")
    return result


def location(value):
    """Mullvad-style exit location, or None for an ordinary tailnet exit node."""
    if value is None:
        return None
    if not isinstance(value, dict):
        raise Failure("invalid-response")
    priority = value.get("Priority", 0)
    if type(priority) is not int:
        raise Failure("invalid-response")
    code = text(value.get("CountryCode", ""))
    if not re.fullmatch(r"[A-Za-z]{2}", code):
        raise Failure("invalid-response")
    return {
        "country": text(value.get("Country", "")) or code.upper(),
        "countryCode": code.upper(),
        "city": text(value.get("City", "")),
        "cityCode": text(value.get("CityCode", "")),
        "priority": priority,
    }


def suggested_name(output):
    """DNS name from `tailscale exit-node suggest`, which has no JSON form."""
    match = re.search(r"^Suggested exit node: (\S+?)\.?$", output or "", re.MULTILINE)
    return match.group(1).rstrip(".").lower() if match else ""


def profile(rows):
    return next((row["id"] for row in rows if row["selected"]), "")


def normalize(status, prefs, rows, suggestion=""):
    if (
        not isinstance(status, dict)
        or not isinstance(status.get("BackendState"), str)
        or status["BackendState"] not in STATES
    ):
        raise Failure("invalid-response")
    if not isinstance(prefs, dict) or any(
        type(prefs.get(key)) is not bool for key in PREFERENCES
    ):
        raise Failure("invalid-response")
    exit_node = text(prefs.get("exit-node"))
    health = status.get("Health")
    if health is not None and (
        not isinstance(health, list) or any(not isinstance(x, str) for x in health)
    ):
        raise Failure("invalid-response")
    tailnet = status.get("CurrentTailnet")
    if tailnet is not None and not isinstance(tailnet, dict):
        raise Failure("invalid-response")
    peers = status.get("Peer")
    if peers is None:
        peers = {}
    if not isinstance(peers, dict):
        raise Failure("invalid-response")
    exits = []
    for peer in peers.values():
        if not isinstance(peer, dict):
            raise Failure("invalid-response")
        if peer.get("ExitNodeOption") is not True:
            continue
        if type(peer.get("Online")) is not bool:
            raise Failure("invalid-response")
        ips = addresses(peer.get("TailscaleIPs"))
        if not ips:
            continue
        exits.append(
            {
                "id": identifier(peer.get("ID")),
                "address": ips[0],
                "label": text(peer.get("HostName")),
                "online": peer["Online"],
                "location": location(peer.get("Location")),
                "dnsName": text(peer.get("DNSName", "")).rstrip(".").lower(),
            }
        )
    state = STATES[status["BackendState"]]
    if len({row["id"] for row in exits}) != len(exits) or len(
        {row["address"] for row in exits}
    ) != len(exits):
        raise Failure("invalid-response")
    current = profile(rows)
    selected = next((row for row in rows if row["selected"]), None)
    self_peer = status.get("Self")
    if self_peer is not None and not isinstance(self_peer, dict):
        raise Failure("invalid-response")
    exit_status = status.get("ExitNodeStatus")
    if exit_status is not None and (
        not isinstance(exit_status, dict) or type(exit_status.get("Online")) is not bool
    ):
        raise Failure("invalid-response")
    suggested = next(
        (row["id"] for row in exits if suggestion and row["dnsName"] == suggestion), ""
    )
    for row in exits:
        del row["dnsName"]
    return {
        "tailscale": state,
        "profile": current,
        "accounts": rows,
        "tailnet": text(tailnet.get("Name", ""))
        if tailnet
        else (selected["tailnet"] if selected else ""),
        "ips": addresses(
            [] if status.get("TailscaleIPs") is None else status["TailscaleIPs"]
        ),
        "exits": exits,
        "exitNode": exit_node,
        "exitNodeOnline": exit_status["Online"] if exit_status else None,
        "suggested": suggested,
        "hostName": text((self_peer or {}).get("HostName", "")),
        "acceptDns": prefs["accept-dns"],
        "acceptRoutes": prefs["accept-routes"],
        "allowLan": prefs["exit-node-allow-lan-access"],
        "health": bool(health),
        "canToggle": bool(current)
        and status.get("HaveNodeKey") is True
        and state in ("connected", "disconnected"),
    }


def failure_code(stderr):
    lower = stderr.lower()
    if any(
        word in lower
        for word in (
            "permission denied",
            "access denied",
            "operation not permitted",
            "must be root",
            "as root",
        )
    ):
        return "permission-denied"
    if any(
        word in lower
        for word in (
            "failed to connect",
            "not running",
            "connection refused",
            "no such file",
        )
    ):
        return "service-unavailable"
    return "command-failed"


class Controller:
    def __init__(self, runner=subprocess.run):
        self.runner = runner
        self.snapshot = None
        self.error = ""
        self.action_error = ""
        self.request_id = 0

    def run(self, args, read=True):
        try:
            result = self.runner(
                ["tailscale", *args],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=TIMEOUT,
                check=False,
                env={**os.environ, "LC_ALL": "C"},
            )
        except FileNotFoundError as error:
            raise Failure("not-installed") from error
        except PermissionError as error:
            raise Failure("permission-denied") from error
        except subprocess.TimeoutExpired as error:
            raise Failure("timeout") from error
        except OSError as error:
            raise Failure("command-failed") from error
        code = failure_code(result.stderr)
        if result.returncode and (args[0] != "status" or code != "command-failed"):
            raise Failure(code)
        if not read:
            return None
        if read == "text":
            return result.stdout
        try:
            payload = json.loads(result.stdout)
        except (ValueError, TypeError) as error:
            raise Failure("invalid-response") from error
        if result.returncode and (
            not isinstance(payload, dict)
            or payload.get("BackendState")
            not in ("Stopped", "NeedsLogin", "NeedsMachineAuth")
        ):
            raise Failure("command-failed")
        return payload

    def collect(self):
        before = accounts(self.run(["switch", "--list", "--json"]))
        status = self.run(["status", "--json"])
        prefs = self.run(["get", "--json"])
        suggestion = self.suggestion(status)
        after = accounts(self.run(["switch", "--list", "--json"]))
        if profile(before) != profile(after):
            raise Failure("profile-changed")
        return normalize(status, prefs, after, suggestion)

    def suggestion(self, status):
        """Tailscale's recommended exit node, only where the tailnet enables it in GUIs."""
        caps = (status.get("Self") or {}).get("CapMap") if isinstance(status, dict) else None
        if (
            not isinstance(caps, dict)
            or SUGGEST_UI_CAP not in caps
            or status.get("BackendState") != "Running"
        ):
            return ""
        try:
            return suggested_name(self.run(["exit-node", "suggest"], read="text"))
        except Failure as error:
            # A missing recommendation must not hide the rest of the state.
            self.log("suggest", str(error))
            return ""

    def interval(self):
        connecting = bool(self.snapshot) and self.snapshot["tailscale"] == "connecting"
        return CONNECTING_INTERVAL if connecting else INTERVAL

    def poll(self):
        try:
            fresh = self.collect()
            if self.snapshot and self.snapshot["profile"] != fresh["profile"]:
                self.action_error = ""
            self.snapshot, self.error = fresh, ""
        except Failure as error:
            self.error = str(error)
            self.log("poll", self.error)

    @staticmethod
    def log(operation, code, target="", request_id=0):
        # Never forward CLI stderr, URLs, authentication material, or peer data.
        print(
            json.dumps(
                {
                    "operation": operation,
                    "target": target,
                    "requestId": request_id,
                    "error": code,
                }
            ),
            file=sys.stderr,
            flush=True,
        )

    def command(self, request, fresh):
        action, value = request.get("action"), request.get("value")
        if request.get("profile") != fresh["profile"]:
            raise Failure("profile-changed")
        if action == "switch":
            if value not in [row["id"] for row in fresh["accounts"]]:
                raise Failure("invalid-request")
            return ["switch", value]
        if not fresh["profile"] or not fresh["canToggle"]:
            raise Failure("setup-required")
        if action == "enabled" and type(value) is bool:
            if fresh["tailscale"] != ("disconnected" if value else "connected"):
                raise Failure("invalid-request")
            return ["up" if value else "down"]
        if action in PREFERENCES and type(value) is bool:
            if action == "exit-node-allow-lan-access" and not fresh["exitNode"]:
                raise Failure("invalid-request")
            return ["set", f"--{action}={str(value).lower()}"]
        if action == "exit-node" and isinstance(value, str):
            eligible = [
                row for row in fresh["exits"]
                if row["online"] and row["address"] == value
                and (not request.get("exitNodeId") or row["id"] == request["exitNodeId"])
            ]
            if value and not eligible:
                raise Failure("invalid-request")
            return ["set", "--exit-node=" + value]
        raise Failure("invalid-request")

    def act(self, request):
        self.action_error = ""
        operation = "action"
        target = ""
        try:
            if (
                not isinstance(request, dict)
                or type(request.get("requestId")) is not int
                or request["requestId"] <= self.request_id
            ):
                raise Failure("invalid-request")
            self.request_id = request["requestId"]
            if request.get("action") in (
                *PREFERENCES,
                "enabled",
                "switch",
                "exit-node",
            ):
                target = request["action"]
            fresh = self.collect()
            argv = self.command(request, fresh)
            operation = argv[0]
            if request["action"] == "exit-node":
                # Inventory and profile may change while the request is handed off.
                # Revalidate the exact node again, not just an address or label.
                fresh = self.collect()
                argv = self.command(request, fresh)
            # Recheck identity immediately before dispatch, never queue old intent.
            if (
                profile(accounts(self.run(["switch", "--list", "--json"])))
                != fresh["profile"]
            ):
                raise Failure("profile-changed")
            self.run(argv, read=False)
            confirmed = self.collect()
            expected = (
                request["value"] if request["action"] == "switch" else fresh["profile"]
            )
            if confirmed["profile"] != expected:
                raise Failure("profile-changed")
            self.snapshot, self.error = confirmed, ""
            key = {
                "enabled": "tailscale",
                "exit-node": "exitNode",
                "accept-dns": "acceptDns",
                "accept-routes": "acceptRoutes",
                "exit-node-allow-lan-access": "allowLan",
                "switch": "profile",
            }[request["action"]]
            desired = (
                ("connected" if request["value"] else "disconnected")
                if request["action"] == "enabled"
                else request["value"]
            )
            if confirmed[key] != desired:
                raise Failure("unconfirmed")
            if request["action"] == "exit-node" and desired and request.get("exitNodeId"):
                if not any(
                    row["id"] == request["exitNodeId"] and row["address"] == desired
                    for row in confirmed["exits"]
                ):
                    raise Failure("unconfirmed")
        except Failure as error:
            code = str(error)
            self.poll()  # Failed writes can still take effect; selection follows readback.
            self.action_error = code
            self.log(operation, code, target, self.request_id)

    def emit(self):
        print(
            json.dumps(
                {
                    "snapshot": self.snapshot,
                    "error": self.error,
                    "actionError": self.action_error,
                    "requestId": self.request_id,
                },
                allow_nan=False,
            ),
            flush=True,
        )


def main():
    # subprocess.run kills/reaps its child when unwound, including shell reload.
    def stop(_signum, _frame):
        raise SystemExit(0)

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    controller = Controller()
    selector = selectors.DefaultSelector()
    selector.register(sys.stdin, selectors.EVENT_READ)
    try:
        controller.poll()
        controller.emit()
        while True:
            if selector.select(controller.interval()):
                line = sys.stdin.readline(16384)
                if not line:
                    break
                try:
                    request = json.loads(line)
                except ValueError:
                    request = None
                controller.act(request)
            else:
                controller.poll()
            controller.emit()
    except BrokenPipeError:
        return 1
    finally:
        selector.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
