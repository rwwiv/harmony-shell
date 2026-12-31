#!/usr/bin/env python3
"""Resident, bounded JSON-lines worker for the active Wi-Fi profile's zone."""

import json
import subprocess
import sys
import uuid

from gi.repository import Gio, GLib

NM = "org.freedesktop.NetworkManager"
NM_PATH = "/org/freedesktop/NetworkManager"
PROFILE = NM + ".Settings.Connection"
FW = "org.fedoraproject.FirewallD1"
FW_PATH = "/org/fedoraproject/FirewallD1"
MAX_FRAME = 4096


class Rejected(Exception):
    pass


class Worker:
    def __init__(self):
        self.bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)

    def call(self, name, path, interface, method, signature, args, reply):
        return self.bus.call_sync(
            name, path, interface, method,
            GLib.Variant(signature, args) if signature else None,
            GLib.VariantType.new(reply), Gio.DBusCallFlags.NO_AUTO_START, 500, None,
        ).unpack()[0]

    def owner(self, name):
        return self.call("org.freedesktop.DBus", "/org/freedesktop/DBus",
                         "org.freedesktop.DBus", "GetNameOwner", "(s)", (name,), "(s)")

    def properties(self, owner, path, interface):
        return self.call(owner, path, "org.freedesktop.DBus.Properties",
                         "GetAll", "(s)", (interface,), "(a{sv})")

    def property(self, owner, path, interface, name):
        return self.call(owner, path, "org.freedesktop.DBus.Properties",
                         "Get", "(ss)", (interface, name), "(v)")

    def firewall(self, interface):
        try:
            owner = self.owner(FW)
        except GLib.Error as error:
            if Gio.DBusError.get_remote_error(error) == "org.freedesktop.DBus.Error.NameHasNoOwner":
                raise Rejected("firewalld-off") from error
            raise
        zones = self.call(owner, FW_PATH, FW + ".zone", "getZones", None, (), "(as)")
        default = self.call(owner, FW_PATH, FW, "getDefaultZone", None, (), "(s)")
        active = self.call(owner, FW_PATH, FW + ".zone",
                           "getZoneOfInterface", "(s)", (interface,), "(s)")
        return owner, {"zones": sorted(set(zones)), "defaultZone": default,
                       "activeZone": active or default}

    def profile(self, interface, ssid):
        owner = self.owner(NM)
        device = self.call(owner, NM_PATH, NM, "GetDeviceByIpIface", "(s)", (interface,), "(o)")
        props = self.properties(owner, device, NM + ".Device")
        active = props.get("ActiveConnection", "/")
        # NM_DEVICE_STATE_ACTIVATED, NM_DEVICE_TYPE_WIFI.
        if props.get("State") != 100 or props.get("DeviceType") != 2 or active == "/":
            raise Rejected("changed")
        wireless = self.properties(owner, device, NM + ".Device.Wireless")
        ap = wireless.get("ActiveAccessPoint", "/")
        if wireless.get("Mode") != 2 or ap == "/":
            raise Rejected("changed")  # Infrastructure station, not a hotspot.
        raw_ssid = self.properties(owner, ap, NM + ".AccessPoint").get("Ssid", [])
        if bytes(raw_ssid).decode("utf-8", errors="replace") != ssid:
            raise Rejected("changed")
        connection = self.properties(owner, active, NM + ".Connection.Active")
        path = connection.get("Connection", "/")
        if (connection.get("State") != 2 or connection.get("Type") != "802-11-wireless"
                or connection.get("Devices") != [device] or path == "/"):
            raise Rejected("changed")
        if self.properties(owner, path, PROFILE).get("Unsaved") is not False:
            raise Rejected("unsaved")
        settings = self.call(owner, path, PROFILE, "GetSettings", None, (), "(a{sa{sv}})")
        saved = settings["connection"]
        profile_id = str(uuid.UUID(saved["uuid"]))
        if (profile_id != connection.get("Uuid")
                or self.property(owner, device, NM + ".Device", "ActiveConnection") != active):
            raise Rejected("changed")
        return [owner, active, path, profile_id], saved.get("zone", "")

    def request(self, request):
        operation, interface, ssid = (request[key] for key in ("operation", "interface", "ssid"))
        if (operation not in ("read", "apply") or not isinstance(interface, str)
                or not 0 < len(interface.encode()) < 16 or "\0" in interface
                or not isinstance(ssid, str) or not 0 < len(ssid) <= 32):
            raise Rejected("invalid")
        firewall, status = self.firewall(interface)
        identity, zone = self.profile(interface, ssid)
        if operation == "apply":
            selected = request.get("zone")
            if (not isinstance(selected, str) or selected and selected not in status["zones"]
                    or selected == zone):
                raise Rejected("invalid")
            if (request.get("identity") != [firewall, *identity]
                    or request.get("previous") != zone
                    or not selected and request.get("defaultZone") != status["defaultZone"]):
                raise Rejected("changed")
            # Zone names are customizable. Check only the chosen runtime policy,
            # including when reverting to a permissive system default.
            policy = self.call(firewall, FW_PATH, FW + ".zone", "getZoneSettings2",
                               "(s)", (selected or status["defaultZone"],), "(a{sv})")
            if policy.get("target") == "ACCEPT" and request.get("confirmed") is not True:
                return {**status, "zone": zone, "identity": [firewall, *identity],
                        "confirmZone": selected}
            self.apply(identity[-1], selected)
            try:
                new_identity, zone = self.profile(interface, ssid)
                firewall_now, status = self.firewall(interface)
            except (Rejected, GLib.Error) as error:
                raise Rejected("unconfirmed") from error
            if identity != new_identity or firewall != firewall_now or zone != selected:
                raise Rejected("unconfirmed")
        return {**status, "zone": zone, "identity": [firewall, *identity]}

    @staticmethod
    def apply(profile_id, zone):
        # Let NetworkManager handle saving and Polkit. No elevation, reconnect,
        # interface-wide override or direct changes to firewalld.
        try:
            result = subprocess.run(
                ["/usr/bin/nmcli", "--wait", "20", "connection", "modify",
                 "uuid", profile_id, "connection.zone", zone],
                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL, timeout=22, check=False,
            )
        except subprocess.TimeoutExpired as error:
            raise Rejected("unconfirmed") from error
        if result.returncode:
            print(f"wifi_zone: nmcli exit={result.returncode}", file=sys.stderr, flush=True)
            raise Rejected("unconfirmed" if result.returncode == 3 else "apply-failed")


def main():
    worker = None
    while frame := sys.stdin.buffer.readline(MAX_FRAME + 1):
        if len(frame) > MAX_FRAME or not frame.endswith(b"\n"):
            print("wifi_zone: invalid frame size", file=sys.stderr, flush=True)
            return 1
        request_id = None
        try:
            request = json.loads(frame)
            if not isinstance(request, dict) or type(request.get("id")) is not int:
                raise Rejected("invalid")
            request_id = request["id"]
            if worker is None or worker.bus.is_closed():
                worker = Worker()
            reply = {"status": worker.request(request)}
        except Rejected as error:
            reply = {"error": str(error)}
        except (GLib.Error, OSError, ValueError, KeyError, TypeError) as error:
            print(f"wifi_zone: request={request_id} error={type(error).__name__}",
                  file=sys.stderr, flush=True)
            reply = {"error": "unavailable"}
        print(json.dumps({"id": request_id, **reply}), flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
