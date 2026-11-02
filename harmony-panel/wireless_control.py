"""Private JSON-lines wireless controller. No import-time bus or radio access.

One worker serializes writes and reads while asynchronous replies wait. GLib
dispatches agent invocations. Only normalized snapshots and prompts reach stdout.
Input values and arbitrary D-Bus errors must never be logged.
"""

import json
from pathlib import Path
import queue
import signal
import sys
import threading
import time
import uuid

from gi.repository import Gio, GLib

DBUS = "org.freedesktop.DBus"
PROPS = DBUS + ".Properties"
OBJECTS = DBUS + ".ObjectManager"
BLUEZ = "org.bluez"
IWD = "net.connman.iwd"
AGENT_PATH = "/org/harmony/WirelessAgent"
ADAPTER = BLUEZ + ".Adapter1"
DEVICE = BLUEZ + ".Device1"
STATION = IWD + ".Station"
NETWORK = IWD + ".Network"
KNOWN = IWD + ".KnownNetwork"
CALL_MS = 2000
OP_MS = 90000

BLUETOOTH_ICONS = frozenset({
    "audio-headset", "audio-headphones", "audio-card", "input-keyboard",
    "input-mouse", "input-gaming", "input-tablet", "phone", "computer",
    "video-display", "camera-photo", "camera-video", "printer", "multimedia-player",
})

ERROR_MESSAGES = {
    "Failed": "Wireless action failed or was not confirmed; retry or use external controls.",
    "Aborted": "Wireless operation was aborted.",
    "NotAvailable": "Radio unavailable or blocked.",
    "PermissionDenied": "Permission denied by the wireless service.",
    "InvalidFormat": "Invalid wireless request format.",
    "InvalidArguments": "Invalid wireless request arguments.",
    "AlreadyExists": "Wireless configuration already exists.",
    "NotConnected": "Network is not connected.",
    "AccessDenied": "Permission denied by the wireless service.",
    "NotAuthorized": "Permission denied by the wireless service.",
    "NotReady": "Radio unavailable or blocked.",
    "NoAgent": "Wireless authentication agent unavailable; use external controls.",
    "NotConfigured": "Network requires external configuration.",
    "Busy": "Another wireless operation is in progress.",
    "InProgress": "Another wireless operation is in progress.",
    "AuthenticationFailed": "Authentication failed; check the credential or code.",
    "AuthenticationRejected": "Authentication was rejected by the other device.",
    "AuthenticationCanceled": "Authentication was canceled by the other device.",
    "NotSupported": "This operation requires external wireless controls.",
    "Timeout": "Wireless operation timed out; state not confirmed.",
    "NoReply": "Wireless service did not reply; state not confirmed.",
    "AlreadyProvisioned": "This network is already saved. Scan and connect its saved entry, or use external controls if it remains hidden.",
    "ServiceSetOverlap": "Both open and personal networks use this name. Scan and choose the intended network explicitly.",
    "NotFound": "Network not found. Check the exact name and range, then retry.",
    "NotHidden": "This network is visible. Scan and select its network entry.",
}

WIFI_ERRORS = frozenset({
    "Failed", "Aborted", "NotAvailable", "InProgress", "PermissionDenied",
    "InvalidFormat", "InvalidArguments", "AlreadyExists", "NotConnected",
    "NoAgent", "NotConfigured", "NotSupported", "NotFound", "NotHidden",
    "AlreadyProvisioned", "ServiceSetOverlap", "Timeout", "NoReply",
})
BLUETOOTH_ERRORS = frozenset({
    "AccessDenied", "NotAuthorized", "NotReady", "NoAgent", "Busy", "InProgress",
    "AuthenticationFailed", "AuthenticationRejected", "AuthenticationCanceled",
    "NotSupported", "Timeout", "NoReply",
    "InvalidArguments", "Failed", "AlreadyExists", "AuthenticationTimeout",
    "ConnectionAttemptFailed", "UnknownObject", "AlreadyConnected",
})
BLUETOOTH_MESSAGES = {
    "InProgress": "Bluetooth is busy. Try again.",
    "NotReady": "Bluetooth isn't ready. Try again.",
    "AuthenticationTimeout": "Pairing timed out. Try again.",
    "ConnectionAttemptFailed": "Could not reach it. Try again.",
    "UnknownObject": "Device not found. Try again.",
    "AlreadyConnected": "Device is already connected.",
}
LOCAL_ERRORS = {
    "Deadline": ERROR_MESSAGES["Timeout"],
    "Unconfirmed": ERROR_MESSAGES["Timeout"],
    "AgentUnavailable": ERROR_MESSAGES["NoAgent"],
    "Gone": ERROR_MESSAGES["NoReply"],
    "ServiceRestarted": ERROR_MESSAGES["NoReply"],
    "Cancelled": "",
    "Superseded": "",
}


class Deadline(TimeoutError):
    pass


class Unconfirmed(TimeoutError):
    pass


class ControllerError(Exception):
    def __init__(self, code):
        self.code = code
        super().__init__(code)


def error_code(error, kind):
    if isinstance(error, (Deadline, Unconfirmed)):
        return type(error).__name__
    if isinstance(error, ControllerError):
        return error.code if error.code in LOCAL_ERRORS else "Unknown"
    if isinstance(error, TimeoutError):
        return "Timeout"
    remote = (
        Gio.DBusError.get_remote_error(error) if isinstance(error, GLib.Error) else ""
    )
    code = (remote or "").rsplit(".", 1)[-1]
    # The allowlist prevents arbitrary error names becoming another data channel.
    allowed = WIFI_ERRORS if kind == "wifi" else BLUETOOTH_ERRORS
    return code if code in allowed else "Unknown"


def agent_xml(kind):
    methods = (
        {
            "Release": ("", ""),
            "Cancel": ("", ""),
            "RequestPinCode": ("o", "s"),
            "RequestPasskey": ("o", "u"),
            "RequestConfirmation": ("ou", ""),
            "RequestAuthorization": ("o", ""),
            "AuthorizeService": ("os", ""),
            "DisplayPinCode": ("os", ""),
            "DisplayPasskey": ("ouq", ""),
        }
        if kind == "bluetooth"
        else {
            "Release": ("", ""),
            "Cancel": ("s", ""),
            "RequestPassphrase": ("o", "s"),
            "RequestPrivateKeyPassphrase": ("o", "s"),
            "RequestUserNameAndPassword": ("o", "ss"),
            "RequestUserPassword": ("os", "s"),
        }
    )
    interface = BLUEZ + ".Agent1" if kind == "bluetooth" else IWD + ".Agent"
    body = ""
    for name, (inputs, outputs) in methods.items():
        args = "".join(
            f'<arg type="{t}" direction="{d}"/>'
            for d, types in (("in", inputs), ("out", outputs))
            for t in types
        )
        body += f'<method name="{name}">{args}</method>'
    return f'<node><interface name="{interface}">{body}</interface></node>'


def pairing_connection():
    cancel = Gio.Cancellable()
    deadline = threading.Timer(3, cancel.cancel)
    deadline.start()
    try:
        address = Gio.dbus_address_get_for_bus_sync(Gio.BusType.SYSTEM, cancel)
        connection = Gio.DBusConnection.new_for_address_sync(
            address, Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT
            | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION, None, cancel,
        )
        connection.set_exit_on_close(False)
        return connection
    finally:
        deadline.cancel()
        deadline.join()


def bluetooth_rfkill(adapter, sysfs=Path("/sys")):
    """Read this adapter's radio and platform Bluetooth switches only."""
    soft, hard = False, False
    for entry in (sysfs / "class/rfkill").iterdir():
        if (entry / "type").read_text().strip() != "bluetooth":
            continue
        name = (entry / "name").read_text().strip()
        if name != adapter.rsplit("/", 1)[-1]:
            if name.startswith("hci"):
                continue
            device = (entry / "device").resolve(strict=True)
            if sysfs / "devices/platform" not in device.parents:
                continue
        flags = [(entry / field).read_text().strip() for field in ("soft", "hard")]
        if any(value not in ("0", "1") for value in flags):
            raise ValueError("Invalid rfkill reading")
        soft, hard = soft or flags[0] == "1", hard or flags[1] == "1"
    return "hard" if hard else "soft" if soft else None


def inventory(kind, objects, ordered):
    """Normalize allowlisted fields. Never expose arbitrary daemon properties."""
    adapters, entries = [], []
    if kind == "bluetooth":
        for path, interfaces in objects.items():
            if ADAPTER in interfaces:
                item = interfaces[ADAPTER]
                adapters.append(
                    {
                        "path": path,
                        "name": item.get("Alias", "Bluetooth"),
                        "powered": bool(item.get("Powered")),
                        "powerState": item.get("PowerState"),
                        "scanning": bool(item.get("Discovering")),
                    }
                )
            if DEVICE in interfaces:
                item = interfaces[DEVICE]
                address = item.get("Address", "").replace("-", ":")
                alias = item.get("Alias", "")
                entries.append(
                    {
                        "path": path,
                        "adapter": item.get("Adapter", ""),
                        "name": item.get("Alias")
                        or item.get("Name")
                        or "Unnamed device",
                        "named": bool(item.get("Name") or (
                            alias and alias.casefold() != address.replace(":", "-").casefold()
                        )),
                        "address": address,
                        "icon": item.get("Icon") if item.get("Icon") in BLUETOOTH_ICONS else None,
                        "connected": bool(item.get("Connected")),
                        "saved": bool(item.get("Paired")),
                        "trusted": bool(item.get("Trusted")),
                        "blocked": bool(item.get("Blocked")),
                        "security": "",
                        "signal": item.get("RSSI"),
                        "known": "",
                    }
                )
        entries.sort(
            key=lambda item: (not item["connected"], not item["saved"], item["name"])
        )
    else:
        for path, interfaces in objects.items():
            if IWD + ".Device" not in interfaces:
                continue
            device = interfaces[IWD + ".Device"]
            if device.get("Mode", "station") != "station":
                continue
            station = interfaces.get(STATION, {})
            state = station.get("State")
            if state not in ("disconnected", "connecting", "connected", "disconnecting", "roaming"):
                state = None
            connected = state in ("connected", "roaming")
            adapters.append(
                {
                    "path": path,
                    "name": device.get("Name", "Wi-Fi"),
                    "powered": bool(device.get("Powered")),
                    "scanning": bool(station.get("Scanning")),
                    "connected": connected,
                    "state": state,
                    "network": station.get("ConnectedNetwork") if connected or state == "connecting" else None,
                }
            )
            for network_path, strength in ordered.get(path, []):
                item = objects.get(network_path, {}).get(NETWORK)
                if not item or item.get("Device") != path:
                    continue
                known = item.get("KnownNetwork", "")
                entries.append(
                    {
                        "path": network_path,
                        "adapter": path,
                        "name": item.get("Name", "Unnamed network"),
                        "connected": connected
                        and station.get("ConnectedNetwork") == network_path,
                        "saved": bool(known),
                        "available": True,
                        "known": known,
                        "trusted": False,
                        "blocked": False,
                        "security": item.get("Type", "unknown"),
                        "signal": max(0, min(100, round(2 * (strength / 100 + 100)))),
                    }
                )
        visible_known = {entry["known"] for entry in entries}
        for known_path, interfaces in objects.items():
            known = interfaces.get(KNOWN)
            if not known or known_path in visible_known:
                continue
            # KnownNetwork is daemon-wide, not attached to a station. Show saved
            # entries on each adapter, but never attempt Connect without a Network.
            for adapter in adapters:
                entries.append(
                    {
                        "path": known_path,
                        "adapter": adapter["path"],
                        "name": known.get("Name", "Unnamed network"),
                        "connected": False,
                        "saved": True,
                        "available": False,
                        "known": known_path,
                        "trusted": False,
                        "blocked": False,
                        "security": known.get("Type", "unknown"),
                        "signal": 0,
                    }
                )
    return {"adapters": adapters, "entries": entries}


def manual_network(value):
    """Keep SSID bytes intact; credentials belong exclusively to agent replies."""
    if not isinstance(value, dict):
        raise ValueError("Invalid manual network fields")
    fields = {"ssid", "security"}
    if value.get("security") == "auto":
        fields.add("allowUnsecured")
        if value.get("allowUnsecured") is not True:
            raise ValueError("Automatic security requires explicit consent")
    if set(value) != fields:
        raise ValueError("Invalid manual network fields")
    ssid, security = value["ssid"], value["security"]
    if not isinstance(ssid, str) or any(
        ord(char) < 32 or ord(char) == 127 for char in ssid
    ):
        raise ValueError("Invalid SSID")
    if not 1 <= len(ssid.encode("utf-8")) <= 32:
        raise ValueError("Invalid SSID length")
    if security not in ("open", "psk", "auto"):
        raise ValueError("Unsupported network security")
    return ssid, security


class Controller:
    def __init__(self, kind, bus, emit):
        self.kind, self.bus, self.emit = kind, bus, emit
        self.service = BLUEZ if kind == "bluetooth" else IWD
        self.lock = threading.RLock()
        self.tasks = queue.Queue(maxsize=1)
        self.stop = threading.Event()
        self.owner = ""
        self.objects = {}
        self.snapshot = {"adapters": [], "entries": []}
        self.ready = False
        self.service_state = None
        self.rfkill_failed = False
        self.error = ""
        self.code = ""
        self.passphrase_sent = False
        self.phase = ""
        self.code_sent = False
        self.prompt_withdrawal = 0
        self.read_error = ""
        self.read_code = ""
        self.active = None
        self.successor = None
        self.prompt = None
        self.invocation = None
        self.registered = False
        self.unregistering = False
        self.agent_path = ""
        self.export_id = 0
        self.pairing_bus = None
        self.discovery = ""
        self.discovery_lease = ""
        self.discovery_until = 0
        self.pending_discovery = None
        self.scan_result = None
        self.discovery_start = None
        self.request_id = 0
        self.last_accepted_id = 0
        self.cancellable = None
        self.retired = False

    def publish(self, outcome=None):
        with self.lock:
            self.emit(
                {
                    "snapshot": self.snapshot,
                    "ready": self.ready,
                    **({"service": self.service_state} if self.kind == "bluetooth" else {}),
                    "error": self.error or self.read_error,
                    "code": self.code or self.read_code,
                    **(
                        {"passphraseSent": self.passphrase_sent}
                        if self.kind == "wifi" else {"phase": self.phase, "codeSent": self.code_sent, "promptWithdrawal": self.prompt_withdrawal}
                    ),
                    "busy": self.active is not None,
                    "requestId": self.request_id,
                    "prompt": self.prompt,
                    "discovering": bool(self.discovery),
                    **(outcome or {}),
                }
            )

    def failure(self, operation, error, code=None):
        # Deliberately omit exception text and all arguments/identifiers.
        print(
            json.dumps(
                {
                    "operation": operation,
                    "backend": self.kind,
                    "requestId": self.request_id,
                    "error": type(error).__name__,
                    "code": code if code is not None else error_code(error, self.kind),
                }
            ),
            file=sys.stderr,
            flush=True,
        )

    def call(
        self,
        destination,
        path,
        interface,
        method,
        signature="()",
        args=(),
        timeout=CALL_MS,
        cancellable=None,
        connection=None,
    ):
        return (connection or self.bus).call_sync(
            destination,
            path,
            interface,
            method,
            GLib.Variant(signature, args),
            None,
            Gio.DBusCallFlags.NO_AUTO_START,
            timeout,
            cancellable,
        ).unpack()

    def verified_owner(self):
        owner = self.call(
            DBUS, "/org/freedesktop/DBus", DBUS, "GetNameOwner", "(s)", (self.service,)
        )[0]
        uid = self.call(
            DBUS,
            "/org/freedesktop/DBus",
            DBUS,
            "GetConnectionUnixUser",
            "(s)",
            (owner,),
        )[0]
        if uid != 0:
            raise PermissionError("Daemon UID")
        return owner

    def scan(self, request):
        """Wi-Fi scans hold no write slot and cannot cancel another request."""
        adapter = next((item for item in self.snapshot["adapters"]
                        if item["path"] == request["target"]), None)
        if not adapter or not adapter["powered"]:
            self.failure("scan", ControllerError("Gone"))
            self.publish({"requestId": request["requestId"], "code": "Gone"})
            return
        scan = dict(lease=request["lease"], requestId=request["requestId"],
                    target=request["target"], owner=self.owner, complete=False)
        self.scan_result = scan
        if adapter["scanning"]:
            self.scan_result = dict(scan, complete=True)
            self.publish()
            return

        def completed(connection, result, unused):
            complete = False
            try:
                connection.call_finish(result)
                complete = True
            except Exception as error:  # noqa: BLE001 - sanitized read boundary
                code = error_code(error, self.kind)
                # iwd may have begun a scan between our reading and dispatch.
                if code == "InProgress":
                    complete = True
                    return
                self.failure("scan", error, code)
                with self.lock:
                    if self.request_id == request["requestId"] and not self.active:
                        self.code = code
                self.publish({"requestId": request["requestId"], "code": code})
            finally:
                if complete:
                    with self.lock:
                        if self.scan_result is scan and self.owner == scan["owner"]:
                            self.scan_result = dict(scan, complete=True)

        self.bus.call(
            self.owner, request["target"], STATION, "Scan", GLib.Variant("()", ()),
            None, Gio.DBusCallFlags.NO_AUTO_START, 15000, None, completed, None,
        )
        self.publish()

    def pump_discovery(self):
        with self.lock:
            request = self.pending_discovery
            if not request or self.active or not self.ready or self.retired:
                return
            self.pending_discovery = None
            self.request_id = request["requestId"]
            adapter = next((item for item in self.snapshot["adapters"]
                            if item["path"] == request["target"]), None)
            if not adapter or not adapter["powered"]:
                self.failure("scan", ControllerError("Gone"))
                self.publish({"requestId": request["requestId"], "code": "Gone"})
                return
            if self.discovery == request["target"]:
                self.discovery_lease = request["lease"]
                self.discovery_until = time.monotonic() + 45
                if self.discovery_start:
                    self.discovery_start.update(request)
                self.publish()
                return
            self.discovery, self.discovery_lease = request["target"], request["lease"]
            self.discovery_until = time.monotonic() + 45
            self.discovery_start = request

            def completed(connection, result, unused):
                try:
                    connection.call_finish(result)
                except Exception as error:
                    with self.lock:
                        if self.discovery_start is not request:
                            return
                        code = error_code(error, self.kind)
                        if code != "InProgress":
                            wanted = self.discovery_until > 0
                            self.discovery_until = 0
                            remote = Gio.DBusError.get_remote_error(error) if isinstance(error, GLib.Error) else ""
                            if remote and code not in ("Timeout", "NoReply"):
                                self.discovery, self.discovery_lease = "", ""
                            self.failure("scan", error, code)
                            if wanted and self.request_id == request["requestId"] and not self.active:
                                self.code = code
                                self.error = BLUETOOTH_MESSAGES.get(code, ERROR_MESSAGES.get(code, ERROR_MESSAGES["Failed"]))
                                self.publish()
                finally:
                    with self.lock:
                        if self.discovery_start is request:
                            self.discovery_start = None
                        self.publish()

            self.bus.call(self.owner, request["target"], ADAPTER, "StartDiscovery",
                          GLib.Variant("()", ()), None, Gio.DBusCallFlags.NO_AUTO_START,
                          15000, None, completed, None)
            self.publish()

    def call_observing(self, *args):
        """Keep observing while the operation's asynchronous reply is pending."""
        done, errors = threading.Event(), []

        def completed(connection, result, unused):
            try:
                connection.call_finish(result)
            except Exception as error:  # noqa: BLE001 - returned to the worker
                errors.append(error)
            finally:
                done.set()

        destination, path, interface, method, signature, values, timeout, cancel = args
        cancel = cancel or Gio.Cancellable()
        connection = self.pairing_bus if self.kind == "bluetooth" and method == "Pair" else self.bus
        connection.call(
            destination, path, interface, method, GLib.Variant(signature, values),
            None, Gio.DBusCallFlags.NO_AUTO_START, timeout, cancel, completed, None,
        )
        try:
            while not done.wait(0.25):
                if self.stop.is_set():
                    cancel.cancel()
                    return
                self.refresh()
                self.publish()
        finally:
            if not done.is_set():
                cancel.cancel()
        if errors:
            raise errors[0]

    def refresh(self):
        scan = self.scan_result
        try:
            owner = self.verified_owner()
        except Exception as error:
            self.service_state = None
            if (self.kind != "bluetooth" or not isinstance(error, GLib.Error)
                    or Gio.DBusError.get_remote_error(error) != DBUS + ".Error.NameHasNoOwner"):
                raise
            with self.lock:
                self.service_state = "absent"
                self.ready = False
                self.reject_prompt()
                self.read_error, self.read_code = "", ""
            return
        self.service_state = None
        if self.owner and self.owner != owner:
            self.ready = False
            self.reject_prompt()
            self.registered = False
            self.discovery = ""
            self.discovery_start = None
            if self.active:
                raise ControllerError("ServiceRestarted")
        objects = self.call(owner, "/", OBJECTS, "GetManagedObjects")[0]
        ordered = {}
        if self.kind == "wifi":
            for path, interfaces in objects.items():
                if STATION in interfaces and interfaces.get(IWD + ".Device", {}).get(
                    "Powered"
                ):
                    ordered[path] = self.call(
                        owner, path, STATION, "GetOrderedNetworks"
                    )[0]
        if self.verified_owner() != owner:
            raise ControllerError("ServiceRestarted")
        snapshot = inventory(self.kind, objects, ordered)
        if (
            self.kind == "wifi" and scan and scan["complete"] and scan["owner"] == owner
            and any(a["path"] == scan["target"] and a["powered"] and not a["scanning"]
                    for a in snapshot["adapters"])
        ):
            snapshot["scanCompleted"] = {
                key: scan[key] for key in ("lease", "requestId", "target")
            }
        if self.kind == "bluetooth":
            rfkill_failed = False
            for adapter in snapshot["adapters"]:
                adapter["blocked"] = None
                try:
                    adapter["blocked"] = bluetooth_rfkill(adapter["path"])
                except (OSError, ValueError) as error:
                    if not self.rfkill_failed and not rfkill_failed:
                        self.failure("rfkill_read", error)
                    rfkill_failed = True
            self.rfkill_failed = rfkill_failed
        with self.lock:
            self.owner, self.objects, self.snapshot = owner, objects, snapshot
            self.ready = True
            self.read_error = ""
            self.read_code = ""
        self.pump_discovery()

    def owner_changed(
        self, connection, sender, path, interface, signal_name, parameters
    ):
        name, old, new = parameters.unpack()
        if name != self.service or old == new:
            return
        with self.lock:
            self.ready = False
            self.reject_prompt()
            self.registered = False
            self.discovery = ""
            self.discovery_start = None
            if self.active:
                self.active["ownerLost"] = True
                self.cancellable.cancel()
            self.read_error = "Wireless daemon changed; operation interrupted."
            self.read_code = "ServiceRestarted"
            if self.active:
                self.active["errorCode"] = "ServiceRestarted"
            self.publish()

    def reject_prompt(self):
        with self.lock:
            invocation, self.invocation = self.invocation, None
            self.prompt = None
            if invocation:
                invocation.return_dbus_error(self.agent_error, "Request canceled")

    @property
    def agent_error(self):
        return (
            BLUEZ + ".Error.Canceled"
            if self.kind == "bluetooth"
            else IWD + ".Agent.Error.Canceled"
        )

    def agent_call(
        self, connection, sender, path, interface, method, parameters, invocation
    ):
        try:
            if (
                path != self.agent_path
                or (self.kind == "bluetooth" and connection != self.pairing_bus)
                or sender != self.owner
                or self.verified_owner() != sender
            ):
                raise PermissionError("Agent sender")
            values = parameters.unpack()
            with self.lock:
                op = self.active
                if method in ("Cancel", "Release"):
                    self.prompt_withdrawal += 1
                    self.reject_prompt()
                    if method == "Release":
                        self.registered = False
                        if not self.unregistering:
                            self.code = "AgentUnavailable"
                            if op:
                                op["errorCode"] = self.code
                            self.error = LOCAL_ERRORS[self.code]
                    invocation.return_value(GLib.Variant("()", ()))
                    self.publish()
                    return
                if not self.registered or self.retired:
                    raise PermissionError("Agent inactive")
                expected = (
                    ("pair",)
                    if self.kind == "bluetooth"
                    else ("connect", "connect-hidden")
                )
                if (
                    not op
                    or not op.get("dispatched")
                    or op["action"] not in expected
                    or op.get("cancelled")
                    or op.get("ownerLost")
                    or (self.kind == "bluetooth" and self.phase != "pairing")
                    or not values
                ):
                    raise PermissionError("Unrelated agent request")
                if op["action"] == "connect-hidden":
                    if method != "RequestPassphrase":
                        raise PermissionError("Enterprise enrollment unsupported")
                    self.verify_manual_target(op, values[0], require_psk=True)
                elif values[0] != op["target"]:
                    raise PermissionError("Unrelated agent request")
                if self.kind == "wifi" and (
                    method != "RequestPassphrase" or op.get("security") != "psk"
                ):
                    raise PermissionError("Enterprise enrollment unsupported")
                allowed = {
                    "RequestPassphrase",
                    "RequestPinCode",
                    "RequestPasskey",
                    "RequestConfirmation",
                    "DisplayPinCode",
                    "DisplayPasskey",
                }
                if method not in allowed:
                    raise PermissionError("Unsolicited authorization")
                if self.invocation:
                    raise PermissionError("Overlapping agent prompt")
                display = method.startswith("Display")
                code = (
                    str(values[1])
                    if method == "DisplayPinCode"
                    else (
                        f"{values[1]:06d}"
                        if method in ("DisplayPasskey", "RequestConfirmation")
                        else ""
                    )
                )
                previous = self.prompt
                same_display = (method == "DisplayPasskey" and previous
                                and previous["kind"] == method
                                and previous["requestId"] == op["requestId"]
                                and previous["lease"] == op["lease"])
                self.prompt = {
                    "id": previous["id"] if same_display else uuid.uuid4().hex,
                    "requestId": op["requestId"],
                    "lease": op["lease"],
                    "kind": method,
                    "code": code,
                    "name": op.get("name", ""),
                    "display": display,
                    **({"entered": values[2]} if method == "DisplayPasskey" else {}),
                }
                if display:
                    invocation.return_value(GLib.Variant("()", ()))
                else:
                    self.invocation = invocation
                self.publish()
        except Exception as error:  # noqa: BLE001 - agent boundary must return a sanitized D-Bus error
            self.failure("agent-rejected", error)
            invocation.return_dbus_error(self.agent_error, "Request not authorized")

    def response(self, value):
        with self.lock:
            prompt, op = self.prompt, self.active
            if (
                not prompt
                or not op
                or not self.invocation
                or op.get("cancelled")
                or op.get("ownerLost")
                or value.get("lease") != op["lease"]
                or value.get("requestId") != op["requestId"]
                or value.get("promptId") != prompt["id"]
            ):
                return
            try:
                if self.verified_owner() != self.owner:
                    raise PermissionError("Owner changed")
                if self.retired:
                    raise PermissionError("Controller retired")
                if op["action"] == "connect-hidden":
                    self.verify_manual_target(op, require_psk=True)
                answer = value.get("value", "")
                kind = prompt["kind"]
                if kind == "RequestConfirmation":
                    if answer is not True:
                        raise ValueError("Confirmation declined")
                    result = GLib.Variant("()", ())
                elif kind == "RequestPasskey":
                    if (
                        not isinstance(answer, str)
                        or not answer.isascii()
                        or not answer.isdecimal()
                        or not 1 <= len(answer) <= 6
                    ):
                        raise ValueError("Invalid passkey")
                    result = GLib.Variant("(u)", (int(answer),))
                else:
                    valid = isinstance(answer, str) and "\x00" not in answer
                    if kind == "RequestPinCode":
                        valid = valid and 1 <= len(answer) <= 16
                    else:
                        valid = valid and 8 <= len(answer.encode("utf-8")) <= 63
                    if not valid:
                        self.error = "Invalid credential length or format."
                        self.publish()
                        return
                    result = GLib.Variant("(s)", (answer,))
                self.invocation.return_value(result)
                if kind == "RequestPassphrase":
                    self.passphrase_sent = True
                elif kind in ("RequestPinCode", "RequestPasskey"):
                    self.code_sent = True
                self.invocation, self.prompt = None, None
                self.error = ""
            except Exception as error:  # noqa: BLE001 - never let credential payloads reach a traceback
                self.failure("agent-response", error)
                self.reject_prompt()
                code = error_code(error, self.kind)
                if code in LOCAL_ERRORS:
                    op["errorCode"] = self.code = code
                    self.error = LOCAL_ERRORS[code]
                else:
                    self.error = "Authentication response rejected."
            self.publish()

    def submit(self, value):
        if not isinstance(value, dict):
            return
        action = value.get("action")
        if action == "respond":
            self.response(value)
            return
        if action == "cancel":
            self.cancel(value.get("lease"))
            return
        with self.lock:
            if (
                type(value.get("requestId")) is not int
                or value["requestId"] <= self.last_accepted_id
            ):
                return
            if (
                not isinstance(value.get("lease"), str)
                or not 1 <= len(value["lease"]) <= 128
            ):
                return
            if action not in {
                "power",
                "scan",
                "connect",
                "connect-hidden",
                "disconnect",
                "pair",
                "trust",
                "forget",
                "stopScan",
            }:
                return
            if self.kind == "bluetooth" and action == "scan":
                self.last_accepted_id = value["requestId"]
                if not self.active:
                    self.request_id = value["requestId"]
                    self.code, self.error = "", ""
                self.pending_discovery = dict(value)
                self.pump_discovery()
                return
            if self.active:
                if not (
                    self.kind == "wifi" and action == "connect"
                    and self.active["action"] == "connect"
                    and value["lease"] == self.active["lease"]
                    and not self.active.get("ownerLost")
                    and (not self.active.get("cancelled") or self.active.get("superseded"))
                ):
                    return
                if self.successor:
                    self.publish({"requestId": self.successor["requestId"],
                                  "code": "Superseded", "error": "", "busy": False})
                self.successor = dict(value)
                self.last_accepted_id = value["requestId"]
                self.active["superseded"] = True
                self.cancel(value["lease"], superseding=True)
                return
            if self.kind == "wifi" and action == "scan":
                if not self.ready or self.retired:
                    return
                # A read has its own correlation, never the write's identity.
                self.request_id = value["requestId"]
                self.last_accepted_id = value["requestId"]
                self.code, self.error = "", ""
                self.scan(value)
                return
            self.last_accepted_id = value["requestId"]
            self.start_write(value)

    def start_write(self, value):
        self.request_id = value["requestId"]
        self.code = ""
        self.passphrase_sent = False
        self.code_sent = False
        self.phase = "pairing" if self.kind == "bluetooth" and value["action"] == "pair" else ""
        if not self.ready or self.retired:
            self.code = "Unknown"
            self.error = "Wireless state changed; wait for a confirmed reading before retrying."
            self.publish()
            return
        self.active = {
            key: value.get(key)
            for key in ("action", "requestId", "lease", "target", "value")
        }
        self.cancellable = Gio.Cancellable()
        self.error = ""
        self.tasks.put_nowait(self.active)
        self.publish()

    def cancel(self, lease, superseding=False):
        with self.lock:
            if self.pending_discovery and self.pending_discovery["lease"] == lease:
                self.pending_discovery = None
            if self.successor and self.successor["lease"] == lease and not superseding:
                # Keep its correlation until the old wait has really released
                # the write slot, but never dispatch the cancelled intent.
                self.successor["cancelled"] = True
            if self.active and self.active["lease"] == lease:
                self.active["cancelled"] = True
                self.code = "Superseded" if self.active.get("superseded") else "Cancelled"
                self.error = ""
                self.reject_prompt()
                self.cancellable.cancel()
            if self.discovery and self.discovery_lease == lease:
                self.discovery_until = 0
            self.publish()

    def register_agent(self):
        interface = self.service + (
            ".AgentManager1" if self.kind == "bluetooth" else ".AgentManager"
        )
        path = "/org/bluez" if self.kind == "bluetooth" else "/net/connman/iwd"
        # A distinct object path prevents delayed callbacks from an earlier
        # registration from authorizing a new operation on the same target.
        self.agent_path = AGENT_PATH + "/g" + uuid.uuid4().hex
        info = Gio.DBusNodeInfo.new_for_xml(agent_xml(self.kind))
        if self.kind == "bluetooth":
            try:
                self.pairing_bus = pairing_connection()
            except Exception as error:
                raise ControllerError("AgentUnavailable") from error
        connection = self.pairing_bus or self.bus
        self.export_id = connection.register_object(
            self.agent_path, info.interfaces[0], self.agent_call, None, None
        )
        # Mark before RegisterAgent returns: daemon may call us immediately.
        self.registered = True
        try:
            self.call(
                self.owner,
                path,
                interface,
                "RegisterAgent",
                "(os)" if self.kind == "bluetooth" else "(o)",
                (self.agent_path, "KeyboardDisplay")
                if self.kind == "bluetooth"
                else (self.agent_path,),
                connection=connection,
            )
        except Exception as error:
            # The daemon may have registered us despite a lost reply. Keep the
            # path and possible ownership until bounded cleanup in finally.
            raise ControllerError("AgentUnavailable") from error

    def unregister_agent(self):
        self.reject_prompt()
        self.unregistering = True
        try:
            if self.registered and not self.retired:
                self.registered = False
                try:
                    self.call(
                        self.owner,
                        "/org/bluez"
                        if self.kind == "bluetooth"
                        else "/net/connman/iwd",
                        self.service
                        + (
                            ".AgentManager1"
                            if self.kind == "bluetooth"
                            else ".AgentManager"
                        ),
                        "UnregisterAgent",
                        "(o)",
                        (self.agent_path,),
                        connection=self.pairing_bus,
                    )
                except Exception as error:
                    remote = (
                        Gio.DBusError.get_remote_error(error)
                        if isinstance(error, GLib.Error)
                        else ""
                    )
                    if remote not in (BLUEZ + ".Error.DoesNotExist", IWD + ".NotFound"):
                        if self.kind != "bluetooth":
                            self.retire()
                        raise
        finally:
            if self.export_id:
                (self.pairing_bus or self.bus).unregister_object(self.export_id)
                self.export_id = 0
            if self.kind == "bluetooth":
                self.close_pairing_connection()
            self.agent_path = ""
            self.unregistering = False

    def close_pairing_connection(self):
        connection, self.pairing_bus = self.pairing_bus, None
        if connection is None:
            return
        self.reject_prompt()
        self.registered = False
        if self.export_id:
            connection.unregister_object(self.export_id)
            self.export_id = 0
        cancel = Gio.Cancellable()
        deadline = threading.Timer(2, cancel.cancel)
        deadline.start()
        try:
            connection.close_sync(cancel)
        finally:
            deadline.cancel()
            deadline.join()

    def stop_discovery(self, expired_only=False):
        with self.lock:
            if expired_only and time.monotonic() < self.discovery_until:
                return
            if self.discovery and not self.retired:
                path = self.discovery
                self.call(self.owner, path, ADAPTER, "StopDiscovery")
                self.discovery = ""
                self.discovery_lease = ""
                self.discovery_start = None

    def resolve_manual_target(self, op):
        try:
            ssid, security = manual_network(op["value"])
        except (ValueError, UnicodeError):
            self.error = "Invalid network name or security options. Automatic security requires explicit unsecured-network confirmation."
            raise
        op.update(
            name=ssid,
            security=security,
            requestedSecurity=security,
            operationOwner=self.owner,
            adapterName=self.objects.get(op["target"], {})
            .get(IWD + ".Device", {})
            .get("Name"),
        )
        allowed = ("open", "psk") if security == "auto" else (security,)
        matches = [
            path
            for path, interfaces in self.objects.items()
            if interfaces.get(NETWORK, {}).get("Device") == op["target"]
            and interfaces[NETWORK].get("Name") == ssid
            and interfaces[NETWORK].get("Type") in allowed
        ]
        if security == "auto" and not matches:
            if any(
                interfaces.get(KNOWN, {}).get("Name") == ssid
                and interfaces[KNOWN].get("Type") in allowed
                for interfaces in self.objects.values()
            ):
                self.error = ERROR_MESSAGES["AlreadyProvisioned"]
                raise ValueError("Known hidden network undiscovered")
            return None
        if len(matches) != 1:
            # station-api.txt ConnectHiddenNetwork(ssid) auto-selects security.
            # An open connection can complete without any agent challenge, so
            # checking afterwards cannot enforce the requested security type.
            self.error = (
                ERROR_MESSAGES["ServiceSetOverlap"]
                if security == "auto"
                else "No unique discovered network matches this name and security. Unseen hidden networks require external controls."
            )
            raise ValueError("Manual network unavailable")
        self.verify_manual_target(op, matches[0])
        return matches[0]

    def verify_manual_station(self, op):
        owner = op["operationOwner"]
        if time.monotonic() >= op.get("authDeadline", float("inf")):
            raise Deadline("Manual authentication expired")
        if self.owner != owner or self.verified_owner() != owner:
            raise ControllerError("ServiceRestarted")
        device = self.call(
            owner, op["target"], PROPS, "GetAll", "(s)", (IWD + ".Device",)
        )[0]
        if (
            not device.get("Powered")
            or device.get("Mode", "station") != "station"
            or not op["adapterName"]
            or device.get("Name") != op["adapterName"]
        ):
            raise PermissionError("Manual station unavailable")
        if (
            self.verified_owner() != owner
            or op.get("cancelled")
            or op.get("ownerLost")
            or self.retired
        ):
            raise PermissionError("Manual operation no longer owned")
        if time.monotonic() >= op.get("authDeadline", float("inf")):
            raise Deadline("Manual authentication expired")

    def verify_manual_target(self, op, target=None, require_psk=False):
        target = target or op.get("networkTarget")
        if not target or (op.get("networkTarget") and target != op["networkTarget"]):
            raise PermissionError("Unrelated manual network")
        self.verify_manual_station(op)
        item = self.call(
            op["operationOwner"], target, PROPS, "GetAll", "(s)", (NETWORK,)
        )[0]
        security = item.get("Type")
        allowed = (
            ("open", "psk")
            if op["requestedSecurity"] == "auto"
            else (op["requestedSecurity"],)
        )
        if (
            item.get("Device") != op["target"]
            or item.get("Name") != op["name"]
            or security not in allowed
            or (require_psk and security != "psk")
            or (op.get("networkTarget") and security != op["security"])
        ):
            raise PermissionError("Manual network changed")
        self.verify_manual_station(op)
        op.update(networkTarget=target, security=security)

    def run_action(self, op, phase_action=None):
        self.refresh()
        if op.get("cancelled") or op.get("ownerLost") or self.retired:
            return
        target, action = op["target"], phase_action or op["action"]
        adapters = {item["path"]: item for item in self.snapshot["adapters"]}
        entries = {item["path"]: item for item in self.snapshot["entries"]}
        item = entries.get(target)
        wifi_disconnect = self.kind == "wifi" and action == "disconnect"
        wifi_forget = self.kind == "wifi" and action == "forget"
        if self.verified_owner() != self.owner:
            raise ControllerError("ServiceRestarted")
        if wifi_forget:
            if KNOWN not in self.objects.get(target, {}):
                return
        if not wifi_forget and target not in adapters and not item:
            raise ControllerError("Gone")
        adapter = (
            adapters.get(target)
            if wifi_disconnect or action in {"power", "scan", "stopScan", "connect-hidden"}
            else adapters.get(item["adapter"] if item else "")
        )
        if wifi_disconnect:
            if not isinstance(op["value"], str) or not op["value"].startswith("/"):
                raise ValueError("Network path required")
            if adapter and (adapter["state"] not in ("connected", "roaming")
                            or adapter["network"] != op["value"]):
                return
        if not wifi_forget and (not adapter or (not adapter["powered"] and action != "power")):
            raise ValueError("Target unavailable or radio disabled")
        args, signature, timeout = (), "()", CALL_MS
        if wifi_disconnect:
            interface, method, timeout = STATION, "Disconnect", 15000
        elif wifi_forget:
            interface, method = KNOWN, "Forget"
        elif action == "connect-hidden":
            if self.kind != "wifi" or STATION not in self.objects.get(target, {}):
                raise ValueError("Station unavailable")
            target = self.resolve_manual_target(op)
            self.register_agent()
            timeout = OP_MS
            if target:
                interface, method = NETWORK, "Connect"
            else:
                target, interface, method = (
                    op["target"],
                    STATION,
                    "ConnectHiddenNetwork",
                )
                signature, args = "(s)", (op["name"],)
        elif action == "power":
            if type(op["value"]) is not bool:
                raise ValueError("Power value")
            interface, method = PROPS, "Set"
            signature = "(ssv)"
            args = (
                ADAPTER if self.kind == "bluetooth" else IWD + ".Device",
                "Powered",
                GLib.Variant("b", op["value"]),
            )
        elif action == "scan":
            if adapter["scanning"] and self.kind == "wifi":
                return
            if self.kind == "bluetooth" and self.discovery == target:
                self.discovery_lease = op["lease"]
                self.discovery_until = time.monotonic() + 45
                return
            interface, method = (
                (ADAPTER, "StartDiscovery")
                if self.kind == "bluetooth"
                else (STATION, "Scan")
            )
            timeout = 15000
        elif action == "stopScan":
            if (
                self.kind != "bluetooth"
                or target != self.discovery
                or op["lease"] != self.discovery_lease
            ):
                raise ValueError("Discovery not owned")
            self.stop_discovery()
            return
        else:
            if not item or item["blocked"]:
                raise ValueError("Device unavailable")
            op.update(name=item["name"], security=item["security"])
            interface = DEVICE if self.kind == "bluetooth" else NETWORK
            if action == "connect":
                if item.get("available") is False:
                    raise ValueError("Network out of range")
                if self.kind == "bluetooth" and not item["saved"]:
                    raise ValueError("Pair first")
                if self.kind == "wifi":
                    if item["security"] not in ("open", "psk") and not (
                        item["security"] == "8021x" and item["saved"]
                    ):
                        raise ValueError("External enrollment required")
                    self.register_agent()
                method, timeout = "Connect", OP_MS
            elif action == "disconnect":
                if not item["connected"]:
                    raise ValueError("Connection changed")
                method, timeout = "Disconnect", 15000
            elif action == "pair" and self.kind == "bluetooth":
                self.stop_discovery()
                self.register_agent()
                method, timeout = "Pair", OP_MS
            elif action == "trust" and self.kind == "bluetooth":
                if not item["saved"] or type(op["value"]) is not bool:
                    raise ValueError("Trust value")
                interface, method, signature = PROPS, "Set", "(ssv)"
                args = (DEVICE, "Trusted", GLib.Variant("b", op["value"]))
            elif action == "forget" and item["saved"]:
                if self.kind == "bluetooth":
                    target, interface, method, signature = (
                        item["adapter"],
                        ADAPTER,
                        "RemoveDevice",
                        "(o)",
                    )
                    args = (op["target"],)
            else:
                raise ValueError("Unsupported action")
        if action == "scan" and self.kind == "bluetooth":
            # StopDiscovery is scoped by caller connection. Record the reference
            # before dispatch so even an ambiguous timed-out start is released.
            self.discovery, self.discovery_lease = target, op["lease"]
            self.discovery_until = 0
        # Registration can block while the view closes or the daemon changes.
        if op.get("cancelled") or op.get("ownerLost") or self.retired:
            return
        if action == "connect-hidden":
            if self.verified_owner() != self.owner:
                raise ControllerError("ServiceRestarted")
            self.verify_manual_station(op)
            if op.get("networkTarget"):
                self.verify_manual_target(op)
        op["dispatched"] = True
        if action == "connect-hidden":
            op["authDeadline"] = time.monotonic() + timeout / 1000
        try:
            self.call_observing(
                self.owner,
                target,
                interface,
                method,
                signature,
                args,
                timeout,
                self.cancellable,
            )
        except Exception as error:
            if (self.kind == "bluetooth" and (
                (action == "scan" and error_code(error, self.kind) == "InProgress")
                or (action == "pair" and error_code(error, self.kind) == "AlreadyExists")
                or (action == "connect" and error_code(error, self.kind) == "AlreadyConnected")
            )):
                # Observe the daemon's idempotent success below.
                pass
            elif (wifi_disconnect and isinstance(error, GLib.Error)
                    and Gio.DBusError.get_remote_error(error) == IWD + ".NotConnected"):
                self.refresh()
                self.publish()
                return
            elif timeout == OP_MS and (
                isinstance(error, TimeoutError)
                or (
                    isinstance(error, GLib.Error)
                    and not Gio.DBusError.get_remote_error(error)
                    and error.matches(Gio.io_error_quark(), Gio.IOErrorEnum.TIMED_OUT)
                )
            ):
                raise Deadline("Operation deadline") from error
            else:
                if action == "connect-hidden":
                    self.error = ERROR_MESSAGES.get(error_code(error, self.kind), self.error)
                raise
        if action == "scan" and self.kind == "bluetooth":
            self.discovery, self.discovery_lease = target, op["lease"]
            self.discovery_until = (
                time.monotonic() + 45 if not op.get("cancelled") else 0
            )
        deadline = time.monotonic() + (20 if action == "scan" else 8)
        while True:
            self.refresh()
            self.publish()
            confirmed_op = dict(op, action=action) if phase_action else op
            if self.confirmed(confirmed_op):
                if action == "pair" and not op.get("cancelled") and not op.get("ownerLost"):
                    self.phase = "connecting"
                    self.reject_prompt()
                    self.publish()
                    self.run_action(op, "connect")
                return
            if op.get("cancelled"):
                return
            if time.monotonic() >= deadline:
                raise Unconfirmed("Readback not confirmed")
            self.stop.wait(0.25)

    def confirmed(self, op):
        item = next(
            (
                entry
                for entry in self.snapshot["entries"]
                if entry["path"] == op.get("networkTarget", op["target"])
            ),
            None,
        )
        adapter = next(
            (
                entry
                for entry in self.snapshot["adapters"]
                if entry["path"] == op["target"]
            ),
            None,
        )
        action = op["action"]
        if action == "connect-hidden":
            # Readback is from the refreshed object inventory, not cached scan
            # rows: a newly enrolled hidden network need not be in that list yet.
            station = self.objects.get(op["target"], {}).get(STATION, {})
            path = station.get("ConnectedNetwork")
            network = self.objects.get(path, {}).get(NETWORK, {})
            allowed = (
                ("open", "psk")
                if op["requestedSecurity"] == "auto"
                else (op["requestedSecurity"],)
            )
            return (
                not op.get("cancelled")
                and not op.get("ownerLost")
                and not self.retired
                and self.owner == op["operationOwner"]
                and adapter
                and adapter["powered"]
                and adapter["name"] == op["adapterName"]
                and station.get("State") in ("connected", "roaming")
                and (not op.get("networkTarget") or path == op["networkTarget"])
                and network.get("Device") == op["target"]
                and network.get("Name") == op["name"]
                and network.get("Type") in allowed
                and (
                    not op.get("networkTarget") or network.get("Type") == op["security"]
                )
            )
        if action == "power":
            return adapter and adapter["powered"] == op["value"]
        if action == "scan":
            return self.kind == "bluetooth" or (adapter and not adapter["scanning"])
        if action == "forget":
            if self.kind == "wifi":
                return not any(entry["saved"] and entry["known"] == op["target"]
                               for entry in self.snapshot["entries"])
            return not item or not item["saved"]
        if action == "disconnect":
            if self.kind == "wifi":
                station = self.objects.get(op["target"], {}).get(STATION, {})
                return station.get("State") == "disconnected" or station.get("ConnectedNetwork") != op["value"]
            return not item or not item["connected"]
        if action in ("connect", "pair", "trust"):
            key = {"connect": "connected", "pair": "saved", "trust": "trusted"}[action]
            return item and item[key] == (op["value"] if action == "trust" else True)
        return True

    def cancel_remote(self, op):
        if not op.get("dispatched") or op.get("ownerLost") or self.retired:
            return
        if op["action"] == "pair":
            # BlueZ binds the bonding-request disconnect watch to Pair's sender.
            # Closing that connection cancels only our pending bonding request;
            # CancelPairing itself is global and can race another client's Pair.
            self.close_pairing_connection()
        elif op["action"] in ("connect", "connect-hidden") and self.kind == "wifi":
            # iwd has no operation-scoped cancel. Station.Disconnect after a read
            # can tear down a completed or another client's connection. Reject
            # outstanding credentials, stop waiting, and keep observing instead.
            if op.get("cancelled"):
                self.code = "Superseded" if op.get("superseded") else "Cancelled"
                self.error = ""

    def retire(self):
        self.retired = True
        self.ready = False
        self.stop.set()
        self.reject_prompt()
        self.bus.close_sync(None)

    def work(self):
        while not self.stop.is_set():
            try:
                op = self.tasks.get(timeout=1)
            except queue.Empty:
                op = None
            try:
                if op:
                    try:
                        self.run_action(op)
                    except Exception:
                        # A timeout is also an ambiguous remote operation.
                        self.reject_prompt()
                        self.cancel_remote(op)
                        raise
                    finally:
                        try:
                            if op.get("cancelled"):
                                self.cancel_remote(op)
                        finally:
                            self.unregister_agent()
                else:
                    self.refresh()
                if self.discovery and time.monotonic() >= self.discovery_until:
                    try:
                        self.stop_discovery(expired_only=True)
                    except Exception as error:
                        self.failure("stop-discovery", error)
            except Exception as error:  # noqa: BLE001 - worker reports sanitized failures and retains state
                if not op:
                    self.ready = False
                if not op or not op.get("cancelled"):
                    code = (
                        op.get("errorCode", error_code(error, self.kind))
                        if op else error_code(error, self.kind)
                    )
                    self.failure("action" if op else "read", error, code)
                    if op:
                        self.code = code
                        messages = dict(ERROR_MESSAGES)
                        if self.kind == "bluetooth":
                            messages.update(BLUETOOTH_MESSAGES)
                        self.error = self.error or LOCAL_ERRORS.get(
                            self.code, messages.get(
                                self.code,
                                "Wireless action failed or was not confirmed; retry or use external controls.",
                            )
                        )
                    else:
                        self.read_code = code
                        self.read_error = "Wireless service unavailable."
            finally:
                if op:
                    self.reject_prompt()
                    with self.lock:
                        self.active, self.cancellable = None, None
                        self.publish()
                        successor, self.successor = self.successor, None
                        if successor and successor.get("cancelled"):
                            self.request_id = successor["requestId"]
                            self.code, self.error = "Cancelled", ""
                            self.passphrase_sent = False
                            self.publish()
                        elif successor and not self.stop.is_set():
                            self.start_write(successor)
                        self.pump_discovery()
                else:
                    self.publish()
        for operation in (self.unregister_agent, self.stop_discovery):
            try:
                operation()
            except Exception as error:  # noqa: BLE001 - cleanup failures are surfaced without bus payloads
                self.failure("shutdown", error)

    def shutdown(self):
        self.stop.set()
        with self.lock:
            if self.active:
                self.cancel(self.active["lease"])
        return False


def main():
    if len(sys.argv) != 2 or sys.argv[1] not in ("wifi", "bluetooth"):
        return 2
    loop = GLib.MainLoop()
    connect_cancel = Gio.Cancellable()
    connect_deadline = threading.Timer(3, connect_cancel.cancel)
    connect_deadline.start()
    try:
        bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, connect_cancel)
    except GLib.Error:
        print("Wireless system bus connection failed", file=sys.stderr, flush=True)
        return 1
    finally:
        connect_deadline.cancel()
        connect_deadline.join()
    bus.set_exit_on_close(False)
    output_lock = threading.Lock()
    output_closed = False

    def emit(value):
        nonlocal output_closed
        with output_lock:
            if output_closed:
                return
            try:
                print(json.dumps(value, ensure_ascii=True), flush=True)
                return
            except BrokenPipeError:
                output_closed = True
        # shutdown may publish cancellation; never reenter the output lock.
        controller.shutdown()
        GLib.idle_add(loop.quit)

    controller = Controller(sys.argv[1], bus, emit)
    subscription = bus.signal_subscribe(
        DBUS,
        DBUS,
        "NameOwnerChanged",
        "/org/freedesktop/DBus",
        controller.service,
        Gio.DBusSignalFlags.NONE,
        controller.owner_changed,
    )
    worker = threading.Thread(target=controller.work, daemon=True)
    worker.start()

    def heartbeat():
        if controller.active:
            controller.publish()
        return True

    heartbeat_id = GLib.timeout_add(1000, heartbeat)

    def shutdown():
        controller.shutdown()
        loop.quit()
        return False

    def read_input():
        while not controller.stop.is_set():
            line = sys.stdin.buffer.readline(16385)
            if not line or len(line) > 16384 or not line.endswith(b"\n"):
                GLib.idle_add(shutdown)
                return
            try:
                value = json.loads(line)
            except (ValueError, UnicodeError):
                controller.failure("invalid-input", ValueError())
                continue
            GLib.idle_add(controller.submit, value)

    threading.Thread(target=read_input, daemon=True).start()
    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, shutdown)
    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, shutdown)
    bus.connect("closed", lambda *_: shutdown())
    loop.run()
    controller.shutdown()
    worker.join(10)
    GLib.source_remove(heartbeat_id)
    bus.signal_unsubscribe(subscription)
    if not bus.is_closed():
        bus.close_sync(None)
    return 0


if __name__ == "__main__":
    sys.exit(main())
