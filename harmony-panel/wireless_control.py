"""Private JSON-lines BlueZ controller. No import-time bus or radio access.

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
import unicodedata
import uuid

from gi.repository import Gio, GLib

DBUS = "org.freedesktop.DBus"
PROPS = DBUS + ".Properties"
OBJECTS = DBUS + ".ObjectManager"
BLUEZ = "org.bluez"
AGENT_ERROR = BLUEZ + ".Error.Canceled"
AGENT_MANAGER = BLUEZ + ".AgentManager1"
AGENT_PATH = "/org/harmony/WirelessAgent"
ADAPTER = BLUEZ + ".Adapter1"
DEVICE = BLUEZ + ".Device1"
HID_SERVICES = frozenset({
    "00001124-0000-1000-8000-00805f9b34fb",  # Classic HID
    "00001812-0000-1000-8000-00805f9b34fb",  # HID over GATT
})
CALL_MS = 2000
OP_MS = 90000

BLUETOOTH_ICONS = frozenset({
    "audio-headset", "audio-headphones", "audio-card", "input-keyboard",
    "input-mouse", "input-gaming", "input-tablet", "phone", "computer",
    "video-display", "camera-photo", "camera-video", "printer", "multimedia-player",
})

ERROR_MESSAGES = {
    "Failed": "Wireless action failed or was not confirmed; retry or use external controls.",
    "InvalidArguments": "Invalid wireless request arguments.",
    "AlreadyExists": "Wireless configuration already exists.",
    "AccessDenied": "Permission denied by the wireless service.",
    "NotAuthorized": "Permission denied by the wireless service.",
    "NotReady": "Radio unavailable or blocked.",
    "NoAgent": "Wireless authentication agent unavailable; use external controls.",
    "Busy": "Another wireless operation is in progress.",
    "InProgress": "Another wireless operation is in progress.",
    "AuthenticationFailed": "Authentication failed; check the credential or code.",
    "AuthenticationRejected": "Authentication was rejected by the other device.",
    "AuthenticationCanceled": "Authentication was canceled by the other device.",
    "NotSupported": "This operation requires external wireless controls.",
    "Timeout": "Wireless operation timed out; state not confirmed.",
    "NoReply": "Wireless service did not reply; state not confirmed.",
}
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
}


class Deadline(TimeoutError):
    pass


class Unconfirmed(TimeoutError):
    pass


class ControllerError(Exception):
    def __init__(self, code):
        self.code = code
        super().__init__(code)


def error_code(error):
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
    return code if code in BLUETOOTH_ERRORS else "Unknown"


def agent_xml():
    methods = {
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
    body = ""
    for name, (inputs, outputs) in methods.items():
        args = "".join(
            f'<arg type="{t}" direction="{d}"/>'
            for d, types in (("in", inputs), ("out", outputs))
            for t in types
        )
        body += f'<method name="{name}">{args}</method>'
    return f'<node><interface name="{BLUEZ}.Agent1">{body}</interface></node>'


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


class PopupAgent:
    """Default agent for a visible Bluetooth popup, separate from Pair's sender.

    All mutations run on the GLib thread. Output uses a replacement snapshot so
    the UI never has to reconstruct an outstanding authorization from events.
    """

    def __init__(self, controller):
        self.controller = controller
        self.bus = controller.bus
        self.lease = ""
        self.owner = ""
        self.registration = None
        self.status = ""
        self.prompt = None
        self.target = ""
        self.invocation = None
        self.expiry = 0

    def manager_call(self, owner, method, signature, args, completed):
        self.bus.call(
            owner, "/org/bluez", AGENT_MANAGER, method, GLib.Variant(signature, args),
            None, Gio.DBusCallFlags.NO_AUTO_START, CALL_MS, None, completed, None,
        )

    def set_scope(self, lease, owner):
        if (lease, owner) == (self.lease, self.owner):
            return
        self.release()
        self.lease, self.owner = lease, owner
        if not lease or not owner:
            self.controller.publish()
            return
        path = AGENT_PATH + "/popup" + uuid.uuid4().hex
        info = Gio.DBusNodeInfo.new_for_xml(agent_xml())
        self.status = "starting"

        def completed(connection, result, _unused, step="register"):
            try:
                connection.call_finish(result)
            except GLib.Error as error:
                if self.registration == registration:
                    self.controller.failure("default-agent-" + step, error)
                    self.release()
                    self.status = "unavailable"
                    self.controller.publish()
                return
            if self.registration != registration:
                return
            if step == "register":
                self.manager_call(
                    owner, "RequestDefaultAgent", "(o)", (path,),
                    lambda conn, reply, unused: completed(conn, reply, unused, "claim"),
                )
            else:
                self.status = "ready"
                self.controller.publish()

        try:
            export_id = self.bus.register_object(
                path, info.interfaces[0], self.call, None, None,
            )
        except GLib.Error as error:
            self.controller.failure("default-agent-export", error)
            self.status = "unavailable"
        else:
            registration = self.registration = (owner, path, export_id)
            self.manager_call(owner, "RegisterAgent", "(os)", (path, "KeyboardDisplay"), completed)
        self.controller.publish()

    def release(self, already_released=False):
        self.finish(False)
        registration, self.registration = self.registration, None
        self.status = ""
        if not registration:
            return
        owner, path, export_id = registration
        self.bus.unregister_object(export_id)
        if already_released or self.bus.is_closed():
            return

        def completed(connection, result, _unused):
            try:
                connection.call_finish(result)
            except GLib.Error as error:
                if Gio.DBusError.get_remote_error(error) not in (
                    BLUEZ + ".Error.DoesNotExist", DBUS + ".Error.NameHasNoOwner",
                    DBUS + ".Error.ServiceUnknown",
                ):
                    self.controller.failure("default-agent-unregister", error)

        self.manager_call(owner, "UnregisterAgent", "(o)", (path,), completed)

    def finish(self, allow):
        if self.expiry:
            GLib.source_remove(self.expiry)
            self.expiry = 0
        invocation, self.invocation = self.invocation, None
        self.prompt = None
        self.target = ""
        if invocation:
            if allow:
                invocation.return_value(GLib.Variant("()", ()))
            else:
                invocation.return_dbus_error(BLUEZ + ".Error.Rejected", "Authorization declined")

    def expire(self):
        self.expiry = 0
        self.finish(False)
        self.controller.publish()
        return False

    def respond(self, value):
        if (not self.prompt or value.get("lease") != self.lease
                or value.get("promptId") != self.prompt["id"]):
            return
        allow = False
        if value.get("value") is True:
            try:
                if self.controller.verified_owner() == self.owner:
                    props = self.device(self.owner, self.target)
                    if props["Address"] == self.prompt["address"]:
                        self.trust(self.owner, self.target, props)
                        allow = True
            except (GLib.Error, PermissionError) as error:
                self.controller.failure("default-agent-response", error)
        self.finish(allow)
        self.controller.publish()

    def device(self, owner, target):
        props = self.controller.call(owner, target, PROPS, "GetAll", "(s)", (DEVICE,))[0]
        if props.get("Blocked") or not props.get("Address"):
            raise PermissionError("Not an eligible device")
        return props

    def trust(self, owner, target, props):
        if not props.get("Trusted"):
            self.controller.call(
                owner, target, PROPS, "Set", "(ssv)",
                (DEVICE, "Trusted", GLib.Variant("b", True)),
            )

    def call(self, connection, sender, path, interface, method, parameters, invocation):
        try:
            if (not self.registration or connection != self.bus
                    or (sender, path) != self.registration[:2]
                    or self.controller.verified_owner() != sender):
                raise PermissionError("Default agent sender")
            if method in ("Release", "Cancel"):
                if method == "Release":
                    self.release(already_released=True)
                    self.status = "unavailable"
                else:
                    self.finish(False)
                invocation.return_value(GLib.Variant("()", ()))
                self.controller.publish()
                return
            if self.status != "ready" or method != "AuthorizeService":
                raise PermissionError("No authorization slot")
            target, service = parameters.unpack()
            service = str(uuid.UUID(service))
            props = self.device(sender, target)
            # Pairing is consent. A controller can connect its profile before
            # the Pair caller has had time to set Trusted itself.
            if props.get("Paired"):
                self.trust(sender, target, props)
                invocation.return_value(GLib.Variant("()", ()))
                return
            if service not in HID_SERVICES:
                raise PermissionError("Unpaired non-HID device")
            if props.get("Trusted"):
                invocation.return_value(GLib.Variant("()", ()))
                return
            if self.invocation:
                raise PermissionError("Overlapping authorization prompt")
            # Device names are remote-controlled; don't let a control or bidi
            # format character alter the address or the approval text.
            name = "".join(ch for ch in props.get("Alias", "")[:128]
                           if not unicodedata.category(ch).startswith("C")).strip()
            self.prompt = {
                "id": uuid.uuid4().hex, "lease": self.lease,
                "name": name or "Unnamed device",
                "address": props["Address"],
            }
            self.target = target
            self.invocation = invocation
            self.expiry = GLib.timeout_add_seconds(25, self.expire)
            self.controller.publish()
        except (GLib.Error, PermissionError, ValueError) as error:
            self.controller.failure("default-agent-rejected", error)
            invocation.return_dbus_error(BLUEZ + ".Error.Rejected", "Authorization unavailable")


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


def inventory(objects):
    """Normalize allowlisted fields. Never expose arbitrary daemon properties."""
    adapters, entries = [], []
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
    return {"adapters": adapters, "entries": entries}


class Controller:
    def __init__(self, bus, emit):
        self.bus, self.emit = bus, emit
        self.lock = threading.RLock()
        self.tasks = queue.Queue(maxsize=1)
        self.stop = threading.Event()
        self.owner = ""
        self.snapshot = {"adapters": [], "entries": []}
        self.ready = False
        self.service_state = None
        self.rfkill_failed = False
        self.error = ""
        self.code = ""
        self.phase = ""
        self.code_sent = False
        self.prompt_withdrawal = 0
        self.read_error = ""
        self.read_code = ""
        self.active = None
        self.prompt = None
        self.invocation = None
        self.registered = False
        self.unregistering = False
        self.agent_path = ""
        self.export_id = 0
        self.pairing_bus = None
        self.discovery = ""
        self.discovery_lease = ""
        self.discovery_stop_requested = False
        self.pending_discovery = None
        self.discovery_start = None
        self.request_id = 0
        self.last_accepted_id = 0
        self.cancellable = None
        self.popup_agent = PopupAgent(self)

    def publish(self, outcome=None):
        with self.lock:
            self.emit(
                {
                    "snapshot": self.snapshot,
                    "ready": self.ready,
                    "service": self.service_state,
                    "error": self.error or self.read_error,
                    "code": self.code or self.read_code,
                    "phase": self.phase,
                    "codeSent": self.code_sent,
                    "promptWithdrawal": self.prompt_withdrawal,
                    "busy": self.active is not None,
                    "requestId": self.request_id,
                    "prompt": self.prompt,
                    "authorization": self.popup_agent.prompt,
                    "defaultAgent": self.popup_agent.status,
                    "defaultAgentLease": self.popup_agent.lease,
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
                    "backend": "bluetooth",
                    "requestId": self.request_id,
                    "error": type(error).__name__,
                    "code": code if code is not None else error_code(error),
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
            DBUS, "/org/freedesktop/DBus", DBUS, "GetNameOwner", "(s)", (BLUEZ,)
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

    def pump_discovery(self):
        with self.lock:
            request = self.pending_discovery
            if not request or self.active or not self.ready:
                return
            self.request_id = request["requestId"]
            adapter = next((item for item in self.snapshot["adapters"]
                            if item["path"] == request["target"]), None)
            if not adapter or not adapter["powered"]:
                self.pending_discovery = None
                self.failure("scan", ControllerError("Gone"))
                self.publish({"requestId": request["requestId"], "code": "Gone"})
                return
            if self.discovery and self.discovery != request["target"]:
                # Keep the new request queued until the worker releases the
                # previous adapter's reference.
                self.discovery_stop_requested = True
                return
            self.pending_discovery = None
            if self.discovery == request["target"]:
                self.discovery_lease = request["lease"]
                self.discovery_stop_requested = False
                if self.discovery_start:
                    self.discovery_start.update(request)
                self.publish()
                return
            self.discovery, self.discovery_lease = request["target"], request["lease"]
            self.discovery_stop_requested = False
            self.discovery_start = request

            def completed(connection, result, unused):
                try:
                    connection.call_finish(result)
                except Exception as error:
                    with self.lock:
                        if self.discovery_start is not request:
                            return
                        code = error_code(error)
                        if code != "InProgress":
                            wanted = not self.discovery_stop_requested
                            self.discovery_stop_requested = True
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
        connection = self.pairing_bus if method == "Pair" else self.bus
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
        try:
            owner = self.verified_owner()
        except Exception as error:
            self.service_state = None
            if (not isinstance(error, GLib.Error)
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
        if self.verified_owner() != owner:
            raise ControllerError("ServiceRestarted")
        snapshot = inventory(objects)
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
            owner_changed = not self.ready or self.owner != owner
            self.owner, self.snapshot = owner, snapshot
            if self.discovery and not any(
                item["path"] == self.discovery and item["powered"]
                for item in snapshot["adapters"]
            ):
                # BlueZ drops discovery when an adapter powers off or vanishes.
                self.discovery = self.discovery_lease = ""
                self.discovery_start = None
                self.discovery_stop_requested = False
            self.ready = True
            self.read_error = ""
            self.read_code = ""
        if owner_changed:
            GLib.idle_add(self.sync_popup_agent)
        self.pump_discovery()

    def sync_popup_agent(self):
        self.popup_agent.set_scope(self.popup_agent.lease, self.owner if self.ready else "")
        return False

    def owner_changed(
        self, connection, sender, path, interface, signal_name, parameters
    ):
        name, old, new = parameters.unpack()
        if name != BLUEZ or old == new:
            return
        with self.lock:
            self.ready = False
            self.popup_agent.set_scope(self.popup_agent.lease, "")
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
                invocation.return_dbus_error(AGENT_ERROR, "Request canceled")

    def agent_call(
        self, connection, sender, path, interface, method, parameters, invocation
    ):
        try:
            if (
                path != self.agent_path
                or connection != self.pairing_bus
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
                if not self.registered:
                    raise PermissionError("Agent inactive")
                if (
                    not op
                    or not op.get("dispatched")
                    or op["action"] != "pair"
                    or op.get("cancelled")
                    or op.get("ownerLost")
                    or self.phase != "pairing"
                    or not values
                    or values[0] != op["target"]
                ):
                    raise PermissionError("Unrelated agent request")
                allowed = {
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
            invocation.return_dbus_error(AGENT_ERROR, "Request not authorized")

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
                    valid = isinstance(answer, str) and "\x00" not in answer and 1 <= len(answer) <= 16
                    if not valid:
                        self.error = "Invalid credential length or format."
                        self.publish()
                        return
                    result = GLib.Variant("(s)", (answer,))
                self.invocation.return_value(result)
                if kind in ("RequestPinCode", "RequestPasskey"):
                    self.code_sent = True
                self.invocation, self.prompt = None, None
                self.error = ""
            except Exception as error:  # noqa: BLE001 - never let credential payloads reach a traceback
                self.failure("agent-response", error)
                self.reject_prompt()
                code = error_code(error)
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
        if action == "popupAgent":
            lease = value.get("lease")
            if isinstance(lease, str) and len(lease) <= 128:
                self.popup_agent.set_scope(lease, self.owner if self.ready else "")
            return
        if action == "authorizeService":
            self.popup_agent.respond(value)
            return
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
                "disconnect",
                "pair",
                "trust",
                "forget",
                "stopScan",
            }:
                return
            if action == "scan":
                self.last_accepted_id = value["requestId"]
                if not self.active:
                    self.request_id = value["requestId"]
                    self.code, self.error = "", ""
                self.pending_discovery = dict(value)
                self.pump_discovery()
                return
            if self.active:
                return
            self.last_accepted_id = value["requestId"]
            self.start_write(value)

    def start_write(self, value):
        self.request_id = value["requestId"]
        self.code = ""
        self.code_sent = False
        self.phase = "pairing" if value["action"] == "pair" else ""
        if not self.ready:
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

    def cancel(self, lease):
        with self.lock:
            if self.pending_discovery and self.pending_discovery["lease"] == lease:
                self.pending_discovery = None
            if self.active and self.active["lease"] == lease:
                self.active["cancelled"] = True
                self.code = "Cancelled"
                self.error = ""
                self.reject_prompt()
                self.cancellable.cancel()
            if self.discovery and self.discovery_lease == lease:
                self.discovery_stop_requested = True
            self.publish()

    def register_agent(self):
        # A distinct object path prevents delayed callbacks from an earlier
        # registration from authorizing a new operation on the same target.
        self.agent_path = AGENT_PATH + "/g" + uuid.uuid4().hex
        info = Gio.DBusNodeInfo.new_for_xml(agent_xml())
        try:
            self.pairing_bus = pairing_connection()
        except Exception as error:
            raise ControllerError("AgentUnavailable") from error
        connection = self.pairing_bus
        self.export_id = connection.register_object(
            self.agent_path, info.interfaces[0], self.agent_call, None, None
        )
        # Mark before RegisterAgent returns: daemon may call us immediately.
        self.registered = True
        try:
            self.call(
                self.owner,
                "/org/bluez",
                AGENT_MANAGER,
                "RegisterAgent",
                "(os)",
                (self.agent_path, "KeyboardDisplay"),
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
            if self.registered:
                self.registered = False
                try:
                    self.call(
                        self.owner,
                        "/org/bluez",
                        AGENT_MANAGER,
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
                    if remote != BLUEZ + ".Error.DoesNotExist":
                        raise
        finally:
            if self.export_id:
                self.pairing_bus.unregister_object(self.export_id)
                self.export_id = 0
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

    def stop_discovery(self, requested_only=False):
        with self.lock:
            if requested_only and not self.discovery_stop_requested:
                return
            if self.discovery:
                path = self.discovery
                self.call(self.owner, path, ADAPTER, "StopDiscovery")
                self.discovery = ""
                self.discovery_lease = ""
                self.discovery_start = None
                self.discovery_stop_requested = False

    def run_action(self, op, phase_action=None):
        self.refresh()
        if op.get("cancelled") or op.get("ownerLost"):
            return
        target, action = op["target"], phase_action or op["action"]
        value = True if phase_action == "trust" else op["value"]
        adapters = {item["path"]: item for item in self.snapshot["adapters"]}
        entries = {item["path"]: item for item in self.snapshot["entries"]}
        item = entries.get(target)
        if self.verified_owner() != self.owner:
            raise ControllerError("ServiceRestarted")
        if target not in adapters and not item:
            raise ControllerError("Gone")
        adapter = (
            adapters.get(target)
            if action in {"power", "stopScan"}
            else adapters.get(item["adapter"] if item else "")
        )
        if not adapter or (not adapter["powered"] and action != "power"):
            raise ValueError("Target unavailable or radio disabled")
        args, signature, timeout = (), "()", CALL_MS
        if action == "power":
            if type(op["value"]) is not bool:
                raise ValueError("Power value")
            interface, method = PROPS, "Set"
            signature = "(ssv)"
            args = (
                ADAPTER,
                "Powered",
                GLib.Variant("b", op["value"]),
            )
        elif action == "stopScan":
            if target != self.discovery or op["lease"] != self.discovery_lease:
                raise ValueError("Discovery not owned")
            self.stop_discovery()
            return
        else:
            if not item or item["blocked"]:
                raise ValueError("Device unavailable")
            op["name"] = item["name"]
            interface = DEVICE
            if action == "connect":
                if not item["saved"]:
                    raise ValueError("Pair first")
                method, timeout = "Connect", OP_MS
            elif action == "disconnect":
                if not item["connected"]:
                    raise ValueError("Connection changed")
                method, timeout = "Disconnect", 15000
            elif action == "pair":
                self.stop_discovery()
                self.register_agent()
                method, timeout = "Pair", OP_MS
            elif action == "trust":
                if not item["saved"] or type(value) is not bool:
                    raise ValueError("Trust value")
                if item["trusted"] == value:
                    return
                interface, method, signature = PROPS, "Set", "(ssv)"
                args = (DEVICE, "Trusted", GLib.Variant("b", value))
            elif action == "forget" and item["saved"]:
                target, interface, method, signature = (
                    item["adapter"],
                    ADAPTER,
                    "RemoveDevice",
                    "(o)",
                )
                args = (op["target"],)
            else:
                raise ValueError("Unsupported action")
        # Registration can block while the view closes or the daemon changes.
        if op.get("cancelled") or op.get("ownerLost"):
            return
        op["dispatched"] = True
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
            if (
                (action == "pair" and error_code(error) == "AlreadyExists")
                or (action == "connect" and error_code(error) == "AlreadyConnected")
            ):
                # Observe the daemon's idempotent success below.
                pass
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
                raise
        deadline = time.monotonic() + 8
        while True:
            self.refresh()
            self.publish()
            confirmed_op = dict(op, action=action, value=value) if phase_action else op
            if self.confirmed(confirmed_op):
                if action == "pair" and not op.get("cancelled") and not op.get("ownerLost"):
                    self.phase = "trusting"
                    self.reject_prompt()
                    self.publish()
                    self.run_action(op, "trust")
                    if not op.get("cancelled") and not op.get("ownerLost"):
                        self.phase = "connecting"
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
                if entry["path"] == op["target"]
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
        if action == "power":
            return adapter and adapter["powered"] == op["value"]
        if action == "forget":
            return not item or not item["saved"]
        if action == "disconnect":
            return not item or not item["connected"]
        if action in ("connect", "pair", "trust"):
            key = {"connect": "connected", "pair": "saved", "trust": "trusted"}[action]
            return item and item[key] == (op["value"] if action == "trust" else True)
        return True

    def cancel_remote(self, op):
        if not op.get("dispatched") or op.get("ownerLost"):
            return
        if op["action"] == "pair":
            # BlueZ binds the bonding-request disconnect watch to Pair's sender.
            # Closing that connection cancels only our pending bonding request;
            # CancelPairing itself is global and can race another client's Pair.
            self.close_pairing_connection()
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
                if self.discovery and self.discovery_stop_requested:
                    try:
                        self.stop_discovery(requested_only=True)
                    except Exception as error:
                        self.failure("stop-discovery", error)
            except Exception as error:  # noqa: BLE001 - worker reports sanitized failures and retains state
                if not op:
                    self.ready = False
                if not op or not op.get("cancelled"):
                    code = (
                        op.get("errorCode", error_code(error))
                        if op else error_code(error)
                    )
                    self.failure("action" if op else "read", error, code)
                    if op:
                        self.code = code
                        messages = dict(ERROR_MESSAGES)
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
    if sys.argv[1:] != ["bluetooth"]:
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

    controller = Controller(bus, emit)
    subscription = bus.signal_subscribe(
        DBUS,
        DBUS,
        "NameOwnerChanged",
        "/org/freedesktop/DBus",
        BLUEZ,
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
        controller.popup_agent.set_scope("", "")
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
