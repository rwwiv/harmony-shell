#!/usr/bin/env python3
"""Read-only Linux/iwd JSON-lines monitor (Python 3, PyGObject/Gio, iproute2).

Selection: only sysfs physical devices or wireless devices are candidates;
loopback, tunnels, veth, bridges and other software interfaces are excluded.
Publish every candidate; select the summary from the lowest-metric physical
main-table defaults, IPv4 before IPv6, then interface name. This describes a local link,
not Internet reachability or policy-routing/VPN egress. Disconnected candidates
remain available. No candidates or failed link inventory means unavailable.

iwd APIs: official iwd doc/{device,station,station-diagnostic,network}-api.txt
at https://kernel.googlesource.com/pub/scm/network/wireless/iwd/+/master/doc/.
ConnectedNetwork also exists during association: State is authoritative.
GetOrderedNetworks only reads cached scan results; its strength is 100*dBm.
Diagnostics are optional/experimental; Frequency is MHz, RSSI is dBm.
Diagnostic TxBitrate/RxBitrate (documented as TxRate/RxRate) are 100 kbit/s,
converted to decimal Mb/s. Sysfs speed is Mb/s.
Signal percentage uses the conventional clamped 2*(dBm+100) approximation.

No imports open sockets, read interfaces, spawn commands, or connect to D-Bus.
With --kernel-only, no iwd connection is constructed: QML overlays native
NetworkManager association and signal data onto the kernel observations.
Only main() starts collection. stdout is the contract; stderr contains generic
structured failure codes, never exception text, SSIDs, addresses or bus payloads.
"""

import ipaddress
import json
import math
import os
from pathlib import Path
import re
import signal
import socket
import subprocess
import sys
import threading
import time


IWD = "net.connman.iwd"
DEVICE = IWD + ".Device"
STATION = IWD + ".Station"
NETWORK = IWD + ".Network"
DIAGNOSTIC = IWD + ".StationDiagnostic"
OBJECT_MANAGER = "org.freedesktop.DBus.ObjectManager"
PROPERTIES = "org.freedesktop.DBus.Properties"
DBUS = "org.freedesktop.DBus"
CALL_TIMEOUT_MS = 1500
IP_TIMEOUT = 2


def log_failure(operation, error):
    # The exception class is useful; its message may contain private data.
    print(json.dumps({"level": "warning", "operation": operation,
                      "error": type(error).__name__}), file=sys.stderr, flush=True)


def empty_status(message="Network status unavailable"):
    return {"available": False, "connected": False, "kind": "none",
            "interface": "", "name": "", "address": "", "signal": None,
            "frequencyMHz": None, "downBytesPerSecond": None,
            "upBytesPerSecond": None, "message": message,
            "addresses": [], "mtu": None, "mac": "",
            "interfaces": [], "primaryInterface": "", "primaryFamilies": [],
            "linkSpeedMbps": None, "txBitrateMbps": None, "rxBitrateMbps": None}


def numeric(value):
    return (isinstance(value, (int, float)) and not isinstance(value, bool)
            and math.isfinite(value))


def strength(dbm):
    return max(0, min(100, 2 * (dbm + 100))) if numeric(dbm) else None


def diagnostic_rate(diagnostics, direction):
    # iwd src/diagnostic.c exports *Bitrate, src/netdev.c passes through
    # NL80211_RATE_INFO_BITRATE32 (linux/nl80211.h: 100 kbit/s). The official
    # station-diagnostic-api.txt calls the same units *Rate. Prefer actual API.
    value = diagnostics.get(direction + "Bitrate", diagnostics.get(direction + "Rate"))
    return value / 10 if numeric(value) and value > 0 else None


def address_entries(addresses):
    """Skip malformed inventory records before either address consumer sees them."""
    if not isinstance(addresses, list):
        return
    for item in addresses:
        if not isinstance(item, dict) or not isinstance(item.get("local"), str):
            continue
        flags = item.get("flags", [])
        if not isinstance(flags, list) or any(not isinstance(flag, str) for flag in flags):
            continue
        yield item


def first_address(addresses):
    for item in address_entries(addresses):
        if item.get("tentative") or item.get("dadfailed"):
            continue
        if set(item.get("flags", [])) & {"tentative", "dadfailed"}:
            continue
        value = item.get("local", "")
        try:
            address = ipaddress.ip_address(value)
        except ValueError:
            continue
        if not (address.is_link_local or address.is_loopback
                or address.is_unspecified or address.is_multicast):
            return value
    return ""


def address_details(addresses):
    """Usable, preferred addresses in inventory order; preserve legacy primary selection."""
    result = []
    for item in address_entries(addresses):
        flags = item.get("flags", [])
        if item.get("deprecated") or "deprecated" in flags:
            continue
        lifetimes = [item.get(key, "forever") for key in
                     ("valid_life_time", "preferred_life_time")]
        if any(value != "forever" and (not numeric(value) or value <= 0)
               for value in lifetimes):
            continue
        value = first_address([item])
        if not value:
            continue
        version = ipaddress.ip_address(value).version
        family = "inet" if version == 4 else "inet6"
        if item.get("family", family) != family:
            continue
        prefix = item.get("prefixlen")
        if (not isinstance(prefix, int) or isinstance(prefix, bool)
                or not 0 <= prefix <= (32 if version == 4 else 128)):
            prefix = None
        detail = {"address": value, "family": family, "prefixlen": prefix}
        if detail not in result:
            result.append(detail)
    return result


def mac_address(value):
    if not isinstance(value, str) or not re.fullmatch(r"(?:[0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}", value):
        return ""
    if value == "00:00:00:00:00:00" or int(value[:2], 16) & 1:
        return ""
    return value.lower()


def stations(objects):
    result = {}
    for path, interfaces in objects.items():
        device = interfaces.get(DEVICE, {})
        station = interfaces.get(STATION)
        if not device.get("Name") or station is None:
            continue
        state = station.get("State")
        if state not in ("disconnected", "connecting", "connected", "disconnecting", "roaming"):
            state = None
        connected = state in ("connected", "roaming")
        network = station.get("ConnectedNetwork") if connected or state == "connecting" else None
        result[device["Name"]] = {
            "path": path, "connected": connected, "network": network, "state": state,
            "name": objects.get(network, {}).get(NETWORK, {}).get("Name", ""),
            "diagnostic": DIAGNOSTIC in interfaces,
        }
    return result


def choose_status(links, addresses, routes, devices, wifi, partial=False):
    """Pure physical-link observations, independent of main-table default selection."""
    candidates = []
    for link in links:
        name = link.get("ifname", "")
        facts = devices.get(name, {})
        if "LOOPBACK" in link.get("flags", []) or not (
                facts.get("physical") or facts.get("wireless")):
            continue
        wireless = facts.get("wireless") or name in wifi
        kind = "wifi" if wireless else (
            "ethernet" if link.get("link_type") == "ether" else "other")
        station = wifi.get(name)
        connected = ("LOWER_UP" in link.get("flags", []) and "UP" in link.get("flags", [])
                     and (not wireless or station is None or station["connected"]))
        result = empty_status()
        del result["interfaces"], result["primaryInterface"]
        result.update(available=True, connected=bool(connected), kind=kind,
                      interface=name, name=(station["name"] if station and connected
                                            else "") if kind == "wifi" else name)
        if connected:
            mtu = link.get("mtu")
            result.update(address=first_address(addresses.get(name, [])),
                          addresses=address_details(addresses.get(name, [])),
                          mtu=mtu if isinstance(mtu, int) and not isinstance(mtu, bool)
                          and mtu > 0 else None,
                          mac=mac_address(link.get("address")))
        incomplete = partial or (kind == "wifi" and (station is None or
                                                   (connected and not result["name"])))
        result["message"] = "Connected locally" if connected else "Disconnected"
        if incomplete:
            result["message"] += "; some details unavailable"
        candidates.append(result)
    if not candidates:
        return empty_status("No supported network interfaces")
    defaults = physical_defaults(routes, {item["interface"] for item in candidates
                                          if item["connected"]})
    for item in candidates:
        item["primaryFamilies"] = [family for family in (4, 6)
                                   if item["interface"] in defaults[family]]
    primary = min(defaults[4] or defaults[6], default="")
    candidates.sort(key=lambda item: item["interface"])
    selected = min(candidates, key=lambda item: (item["interface"] != primary,
                                                not item["connected"], item["interface"]))
    return dict(selected, interfaces=candidates, primaryInterface=primary)


def physical_defaults(routes, connected):
    """Lowest metric per family, retaining every equal-cost physical next hop."""
    ranked = {4: {}, 6: {}}
    for route in routes:
        if (route.get("dst") not in ("default", "0.0.0.0/0", "::/0")
                or route.get("type", "unicast") != "unicast"
                or route.get("table", "main") not in ("main", 254)
                or set(route.get("flags", [])) & {"dead", "linkdown"}):
            continue
        family, metric = route.get("family", 4), route.get("metric", 0)
        if family not in ranked or not numeric(metric) or metric < 0:
            continue
        for hop in route.get("nexthops", [route]):
            name = hop.get("dev")
            if name not in connected or set(hop.get("flags", [])) & {"dead", "linkdown"}:
                continue
            ranked[family][name] = min(ranked[family].get(name, metric), metric)
    return {family: {name for name, metric in values.items() if metric == min(values.values())}
            for family, values in ranked.items()}


class Rates:
    def __init__(self):
        self.previous = None

    def sample(self, identity, counters, now):
        previous, self.previous = self.previous, None
        if counters is None:
            return None, None
        self.previous = (identity, counters, now)
        if previous is None or previous[0] != identity or now <= previous[2]:
            return None, None
        delta = [current - old for current, old in zip(counters, previous[1])]
        if any(value < 0 for value in delta):
            return None, None
        return tuple(value / (now - previous[2]) for value in delta)


def ip_json(*args):
    completed = subprocess.run(["ip", "-j", *args], capture_output=True,
                               text=True, timeout=IP_TIMEOUT, check=True)
    value = json.loads(completed.stdout)
    if not isinstance(value, list) or any(not isinstance(row, dict) for row in value):
        raise ValueError("Invalid inventory")
    return value


def device_facts(name):
    # Kernel names cannot contain '/' but reject malformed command fixtures too.
    if not name or "/" in name or name in (".", ".."):
        return {}
    root = Path("/sys/class/net") / name
    return {"physical": (root / "device").exists(),
            "wireless": (root / "wireless").exists() or (root / "phy80211").exists()}


def counters_for(name):
    if not name or "/" in name or name in (".", ".."):
        raise ValueError("Invalid interface")
    root = Path("/sys/class/net") / name / "statistics"
    counters = tuple(int((root / field).read_text()) for field in ("rx_bytes", "tx_bytes"))
    if any(value < 0 for value in counters):
        raise ValueError("Invalid counters")
    return counters


def link_speed_for(name):
    """Linux ABI testing/sysfs-class-net: speed is decimal megabits per second."""
    if not name or "/" in name or name in (".", ".."):
        raise ValueError("Invalid interface")
    value = int((Path("/sys/class/net") / name / "speed").read_text())
    return value if 0 < value < 0xFFFFFFFF else None


def rfkill_for(name, sysfs=Path("/sys")):
    """Read only the wlan rfkill records belonging to this interface's phy."""
    if not name or "/" in name or name in (".", ".."):
        raise ValueError("Invalid interface")
    try:
        phy = (sysfs / "class/net" / name / "phy80211").resolve(strict=True)
    except FileNotFoundError:
        return None
    soft, hard = False, False
    for entry in (sysfs / "class/rfkill").iterdir():
        if (entry / "type").read_text().strip() != "wlan":
            continue
        if (entry / "device").resolve(strict=True) != phy:
            continue
        flags = [(entry / field).read_text().strip() for field in ("soft", "hard")]
        if any(value not in ("0", "1") for value in flags):
            raise ValueError("Invalid rfkill reading")
        soft, hard = soft or flags[0] == "1", hard or flags[1] == "1"
    return "hard" if hard else "soft" if soft else None


class Iwd:
    """Private Gio bus connection; all iwd calls target a pinned unique owner."""

    def __init__(self, gio, glib, changed):
        self.gio, self.glib, self.changed = gio, glib, changed
        self.bus = None
        self.owner = ""
        self.objects = {}
        self.dirty = True
        self.subscriptions = []
        self.owner_subscription = None
        self.connecting = None
        self.connect_timeout = None
        self.closed = False

    def connect(self):
        if self.closed or self.bus is not None or self.connecting is not None:
            return
        try:
            address = self.gio.dbus_address_get_for_bus_sync(self.gio.BusType.SYSTEM, None)
            self.connecting = self.gio.Cancellable()
            self.connect_timeout = self.glib.timeout_add(3000, self.cancel_connect)
            flags = (self.gio.DBusConnectionFlags.AUTHENTICATION_CLIENT
                     | self.gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION)
            self.gio.DBusConnection.new_for_address(
                address, flags, None, self.connecting, self.connected, None)
        except Exception as error:
            log_failure("bus_open", error)
            if self.connect_timeout is not None:
                self.glib.source_remove(self.connect_timeout)
            self.cancel_connect()
            self.connecting = None

    def cancel_connect(self):
        self.connect_timeout = None
        if self.connecting is not None:
            self.connecting.cancel()
        return False

    def connected(self, source, result, data):
        if self.connect_timeout is not None:
            self.glib.source_remove(self.connect_timeout)
            self.connect_timeout = None
        self.connecting = None
        try:
            bus = self.gio.DBusConnection.new_for_address_finish(result)
            bus.set_exit_on_close(False)
            if self.closed:
                self.close_bus(bus)
                return
            self.bus = bus
            bus.connect("closed", self.bus_closed)
            self.owner_subscription = bus.signal_subscribe(
                DBUS, DBUS, "NameOwnerChanged", "/org/freedesktop/DBus", IWD,
                self.gio.DBusSignalFlags.NONE, self.owner_changed, None)
            self.resolve_owner()
        except Exception as error:
            log_failure("bus_setup", error)
        self.changed()

    def call(self, destination, path, interface, method, parameters=None):
        if self.bus is None:
            raise RuntimeError("Bus unavailable")
        return self.bus.call_sync(
            destination, path, interface, method, parameters, None,
            self.gio.DBusCallFlags.NO_AUTO_START, CALL_TIMEOUT_MS, None).unpack()[0]

    def resolve_owner(self):
        if self.bus is None or self.closed:
            return
        try:
            owner = self.call(DBUS, "/org/freedesktop/DBus", DBUS, "GetNameOwner",
                              self.glib.Variant("(s)", (IWD,)))
            self.set_owner(owner)
        except Exception as error:
            log_failure("iwd_owner", error)
            self.set_owner("")

    def set_owner(self, owner):
        if self.bus is None:
            self.owner = ""
            self.objects = {}
            self.dirty = True
            self.subscriptions = []
            return
        for subscription in self.subscriptions:
            self.bus.signal_unsubscribe(subscription)
        self.subscriptions = []
        self.owner = owner if isinstance(owner, str) and owner.startswith(":") else ""
        self.objects = {}
        self.dirty = True
        if self.owner:
            for interface, member in ((PROPERTIES, "PropertiesChanged"),
                                      (OBJECT_MANAGER, "InterfacesAdded"),
                                      (OBJECT_MANAGER, "InterfacesRemoved")):
                self.subscriptions.append(self.bus.signal_subscribe(
                    self.owner, interface, member, None, None,
                    self.gio.DBusSignalFlags.NONE, self.object_changed, None))

    def owner_changed(self, bus, sender, path, interface, member, parameters, data):
        # Resolve rather than trusting a queued old owner-change notification.
        self.resolve_owner()
        self.changed()

    def object_changed(self, bus, sender, path, interface, member, parameters, data):
        if sender == self.owner:
            self.dirty = True
            self.changed()

    def bus_closed(self, bus, remote, error):
        if bus is not self.bus:
            return
        log_failure("bus_closed", error)
        self.bus = None
        self.owner = ""
        self.objects = {}
        self.subscriptions = []
        self.owner_subscription = None
        self.changed()

    def snapshot(self):
        if not self.owner or self.bus is None:
            return {}
        if self.dirty:
            try:
                self.objects = self.call(self.owner, "/", OBJECT_MANAGER, "GetManagedObjects")
                self.dirty = False
            except Exception as error:
                self.objects = {}
                log_failure("iwd_objects", error)
        return stations(self.objects)

    def radio(self, station):
        quality, frequency = None, None
        tx, rx = None, None
        if not station or not station["connected"] or not self.owner:
            return quality, frequency, tx, rx
        if station["diagnostic"]:
            try:
                diagnostics = self.call(self.owner, station["path"], DIAGNOSTIC, "GetDiagnostics")
                quality = strength(diagnostics.get("RSSI"))
                value = diagnostics.get("Frequency")
                frequency = value if numeric(value) and value > 0 else None
                tx, rx = (diagnostic_rate(diagnostics, direction) for direction in ("Tx", "Rx"))
            except Exception as error:
                log_failure("iwd_diagnostics", error)
        if quality is None:
            try:
                cached = self.call(self.owner, station["path"], STATION, "GetOrderedNetworks")
                for path, value in cached:
                    if path == station["network"] and numeric(value):
                        quality = strength(value / 100)
                        break
            except Exception as error:
                log_failure("iwd_cached_strength", error)
        return quality, frequency, tx, rx

    def close_bus(self, bus):
        cancel = self.gio.Cancellable()
        timer = threading.Timer(2, cancel.cancel)
        timer.start()
        try:
            bus.close_sync(cancel)
        except Exception as error:
            log_failure("bus_close", error)
        finally:
            timer.cancel()
            timer.join()

    def close(self):
        self.closed = True
        if self.connect_timeout is not None:
            self.glib.source_remove(self.connect_timeout)
            self.connect_timeout = None
        if self.connecting is not None:
            self.connecting.cancel()
            # Complete a pending private-connection result so a successful
            # connection racing shutdown is also explicitly closed.
            deadline = time.monotonic() + 3
            context = self.glib.MainContext.default()
            while self.connecting is not None and time.monotonic() < deadline:
                context.iteration(False)
                time.sleep(0.01)
            if self.connecting is not None:
                log_failure("bus_open_cancel", TimeoutError())
        if self.bus is not None:
            bus, self.bus = self.bus, None
            for subscription in self.subscriptions:
                bus.signal_unsubscribe(subscription)
            if self.owner_subscription is not None:
                bus.signal_unsubscribe(self.owner_subscription)
            self.close_bus(bus)


class Monitor:
    def __init__(self, gio, glib, glib_unix, output=None, *, kernel_only=False):
        self.glib = glib
        self.glib_unix = glib_unix
        self.output = output if output is not None else sys.stdout
        self.loop = glib.MainLoop()
        self.iwd = None if kernel_only else Iwd(gio, glib, self.schedule)
        self.rates = Rates()
        self.last = None
        self.netlink = None
        self.netlink_watch = None
        self.pending = None
        self.sources = []
        self.stopped = False
        self.rfkill_failed = False

    def emit(self, status):
        if status == self.last or self.stopped:
            return
        try:
            self.output.write(json.dumps(status, ensure_ascii=True, allow_nan=False) + "\n")
            self.output.flush()
            self.last = status
        except OSError as error:
            log_failure("stdout_write", error)
            self.stop()

    def open_netlink(self):
        if self.netlink is not None:
            return
        sock = None
        try:
            sock = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, socket.NETLINK_ROUTE)
            sock.setblocking(False)
            # RTMGRP_LINK, IPv4/IPv6 IFADDR and ROUTE. Never send requests.
            sock.bind((0, 1 | 0x10 | 0x40 | 0x100 | 0x400))
            self.netlink_watch = self.glib.io_add_watch(
                sock.fileno(), self.glib.IO_IN | self.glib.IO_ERR | self.glib.IO_HUP,
                self.netlink_ready)
            self.netlink = sock
        except Exception as error:
            if sock is not None:
                sock.close()
            log_failure("netlink_open", error)

    def netlink_ready(self, fd, condition):
        if self.netlink is None:
            return False
        failed = bool(condition & (self.glib.IO_ERR | self.glib.IO_HUP))
        if failed:
            log_failure("netlink_watch", OSError())
        try:
            # Bound each dispatch so a busy host cannot starve timers/signals.
            for _ in range(64):
                data = self.netlink.recv(262144)
                if not data:
                    failed = True
                    break
        except BlockingIOError:
            pass
        except OSError as error:
            log_failure("netlink_receive", error)
            failed = True
        self.schedule()
        if failed:
            self.netlink.close()
            self.netlink = None
            self.netlink_watch = None
        return not failed

    def schedule(self):
        if not self.stopped and self.pending is None:
            self.pending = self.glib.timeout_add(150, self.refresh)

    def collect(self):
        try:
            links = ip_json("-d", "link", "show")
        except Exception as error:
            log_failure("ip_links", error)
            self.rates.previous = None
            return empty_status()
        partial = self.netlink is None
        addresses, routes = {}, []
        try:
            addresses = {row["ifname"]: row.get("addr_info", [])
                         for row in ip_json("address", "show")}
        except Exception as error:
            log_failure("ip_addresses", error)
            partial = True
        routes_known = True
        for family in (4, 6):
            try:
                routes.extend(dict(row, family=family) for row in ip_json(
                    "-" + str(family), "route", "show", "table", "main"))
            except Exception as error:
                log_failure("ip_routes", error)
                partial = True
                routes_known = False
        try:
            wifi = self.iwd.snapshot() if self.iwd is not None else {}
        except Exception as error:
            log_failure("iwd_snapshot", error)
            wifi = {}
        facts = {}
        for row in links:
            try:
                facts[row["ifname"]] = device_facts(row["ifname"])
            except Exception as error:
                log_failure("interface_facts", error)
                partial = True
        status = choose_status(links, addresses, routes if routes_known else [], facts, wifi, partial)
        rfkill_failed = False
        for item in status["interfaces"]:
            if item["kind"] == "wifi":
                item["blocked"] = None
                try:
                    item["blocked"] = rfkill_for(item["interface"])
                except (OSError, ValueError) as error:
                    if not self.rfkill_failed and not rfkill_failed:
                        log_failure("rfkill_read", error)
                    rfkill_failed = True
            if not item["connected"]:
                continue
            try:
                if item["kind"] == "wifi" and self.iwd is not None:
                    (item["signal"], item["frequencyMHz"], item["txBitrateMbps"],
                     item["rxBitrateMbps"]) = self.iwd.radio(wifi.get(item["interface"]))
                elif item["kind"] == "ethernet":
                    item["linkSpeedMbps"] = link_speed_for(item["interface"])
            except Exception as error:
                log_failure("interface_details", error)
                item["message"] = "Connected locally; some details unavailable"
        self.rfkill_failed = rfkill_failed
        selected = next((item for item in status["interfaces"]
                         if item["interface"] == status["interface"]), None)
        if selected:
            status.update(selected)
        name = status["interface"]
        if not status["connected"]:
            self.rates.previous = None
            return status
        if status["kind"] == "wifi":
            partial = partial or status["signal"] is None or status["frequencyMHz"] is None
        counters = None
        try:
            counters = counters_for(name)
        except Exception as error:
            log_failure("interface_counters", error)
            partial = True
        index = next(row.get("ifindex") for row in links if row["ifname"] == name)
        identity = (name, index, self.iwd.owner if status["kind"] == "wifi" and self.iwd is not None else "",
                    wifi.get(name, {}).get("network"))
        down, up = self.rates.sample(identity, counters, time.monotonic())
        status.update(downBytesPerSecond=down, upBytesPerSecond=up)
        if partial and "unavailable" not in status["message"]:
            status["message"] += "; some details unavailable"
        return status

    def refresh(self):
        self.pending = None
        if self.stopped:
            return False
        try:
            self.emit(self.collect())
        except Exception as error:
            log_failure("snapshot", error)
            self.rates.previous = None
            self.emit(empty_status())
        return False

    def tick(self):
        if self.iwd is not None:
            self.iwd.connect()
            if self.iwd.bus is not None and not self.iwd.owner:
                self.iwd.resolve_owner()
        self.open_netlink()
        self.schedule()
        return not self.stopped

    def stop(self, *args):
        self.stopped = True
        self.loop.quit()
        # Keep signal sources installed until the common cleanup path.
        return True

    def run(self):
        try:
            self.sources.extend(self.glib_unix.signal_add(
                self.glib.PRIORITY_DEFAULT, sig, self.stop)
                for sig in (signal.SIGTERM, signal.SIGINT))
            self.open_netlink()
            if self.iwd is not None:
                self.iwd.connect()
            self.refresh()
            self.sources.append(self.glib.timeout_add_seconds(10, self.tick))
            if not self.stopped:
                self.loop.run()
        finally:
            self.stopped = True
            for source in self.sources + [self.pending, self.netlink_watch]:
                if source is not None:
                    self.glib.source_remove(source)
            if self.netlink is not None:
                self.netlink.close()
            if self.iwd is not None:
                self.iwd.close()


def main():
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--kernel-only", action="store_true",
                        help="Collect kernel observations without opening an iwd bus connection")
    arguments = parser.parse_args()
    try:
        import gi
        gi.require_version("Gio", "2.0")
        gi.require_version("GLibUnix", "2.0")
        from gi.repository import Gio, GLib, GLibUnix  # type: ignore[attr-defined]
    except (ImportError, ValueError) as error:
        log_failure("dependency", error)
        print(json.dumps(empty_status("Network monitor requires PyGObject/Gio")), flush=True)
        return 1
    monitor = Monitor(Gio, GLib, GLibUnix, kernel_only=arguments.kernel_only)
    try:
        monitor.run()
    except Exception as error:
        log_failure("monitor", error)
        monitor.emit(empty_status())
        return 1
    finally:
        if monitor.stopped:
            # Avoid a second BrokenPipeError during Python's final stdout flush.
            try:
                sys.stdout.flush()
            except BrokenPipeError:
                fd = os.open(os.devnull, os.O_WRONLY)
                try:
                    os.dup2(fd, sys.stdout.fileno())
                finally:
                    os.close(fd)
    return 0


if __name__ == "__main__":
    sys.exit(main())
