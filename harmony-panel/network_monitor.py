#!/usr/bin/env python3
"""Read-only Linux kernel JSON-lines monitor (Python 3, PyGObject, iproute2).

Selection: only sysfs physical devices or wireless devices are candidates;
loopback, tunnels, veth, bridges and other software interfaces are excluded.
Publish every candidate; select the summary from the lowest-metric physical
main-table defaults, IPv4 before IPv6, then interface name. This describes a local link,
not Internet reachability or policy-routing/VPN egress. Disconnected candidates
remain available. No candidates or failed link inventory means unavailable.
QML overlays NetworkManager association and signal on these kernel observations.
The monitor supplements them with the active access point's frequency and
the device's current bitrate, neither exposed by Quickshell.Networking.

Only main() starts collection. stdout is the contract; stderr contains generic
structured failure codes, never exception text or addresses.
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


IP_TIMEOUT = 2
NM = "org.freedesktop.NetworkManager"
NM_PATH = "/org/freedesktop/NetworkManager"
NM_TIMEOUT_MS = 300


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
            "linkSpeedMbps": None}


def numeric(value):
    return (isinstance(value, (int, float)) and not isinstance(value, bool)
            and math.isfinite(value))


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


def choose_status(links, addresses, routes, devices, partial=False):
    """Pure physical-link observations, independent of main-table default selection."""
    candidates = []
    for link in links:
        name = link.get("ifname", "")
        facts = devices.get(name, {})
        if "LOOPBACK" in link.get("flags", []) or not (
                facts.get("physical") or facts.get("wireless")):
            continue
        kind = "wifi" if facts.get("wireless") else (
            "ethernet" if link.get("link_type") == "ether" else "other")
        flags = link.get("flags", [])
        connected = "LOWER_UP" in flags and "UP" in flags
        result = empty_status()
        del result["interfaces"], result["primaryInterface"]
        result.update(available=True, connected=connected, kind=kind,
                      interface=name, name="" if kind == "wifi" else name)
        if connected:
            mtu = link.get("mtu")
            result.update(address=first_address(addresses.get(name, [])),
                          addresses=address_details(addresses.get(name, [])),
                          mtu=mtu if isinstance(mtu, int) and not isinstance(mtu, bool)
                          and mtu > 0 else None,
                          mac=mac_address(link.get("address")))
        result["message"] = "Connected locally" if connected else "Disconnected"
        if partial:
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


def wifi_details(bus, name):
    from gi.repository import Gio, GLib

    def call(path, interface, method, argument, reply):
        return bus.call_sync(
            NM, path, interface, method, GLib.Variant("(s)", (argument,)),
            GLib.VariantType.new(reply), Gio.DBusCallFlags.NO_AUTO_START,
            NM_TIMEOUT_MS, None,
        ).unpack()[0]

    device = call(NM_PATH, NM, "GetDeviceByIpIface", name, "(o)")
    properties = "org.freedesktop.DBus.Properties"
    wireless = call(device, properties, "GetAll", NM + ".Device.Wireless", "(a{sv})")
    path = wireless.get("ActiveAccessPoint", "/")
    if path == "/":
        return {}
    ap = call(path, properties, "GetAll", NM + ".AccessPoint", "(a{sv})")
    # Match this observation to Quickshell's current association before display.
    ssid = bytes(ap.get("Ssid", [])).decode("utf-8")
    frequency = ap.get("Frequency")
    bitrate = wireless.get("Bitrate")  # Current kb/s, not the AP's MaxBitrate.
    return {"name": ssid,
            "frequencyMHz": frequency if numeric(frequency) and frequency > 0 else None,
            "linkSpeedMbps": bitrate / 1000 if numeric(bitrate) and bitrate > 0 else None}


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


class Monitor:
    def __init__(self, glib, glib_unix, output=None):
        self.glib = glib
        self.glib_unix = glib_unix
        self.output = output if output is not None else sys.stdout
        self.loop = glib.MainLoop()
        self.rates = Rates()
        self.last = None
        self.netlink = None
        self.netlink_watch = None
        self.pending = None
        self.sources = []
        self.stopped = False
        self.rfkill_failed = False
        self.bus = None
        self.wifi_failed = False
        self.firewalld = False

    def firewall_changed(self, bus, name, owner=None):
        self.firewalld = bool(owner)
        self.schedule()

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
        facts = {}
        for row in links:
            try:
                facts[row["ifname"]] = device_facts(row["ifname"])
            except Exception as error:
                log_failure("interface_facts", error)
                partial = True
        status = choose_status(links, addresses, routes if routes_known else [], facts, partial)
        rfkill_failed = False
        wifi_failed = False
        for item in status["interfaces"]:
            if item["kind"] == "wifi":
                item["blocked"] = None
                try:
                    item["blocked"] = rfkill_for(item["interface"])
                except (OSError, ValueError) as error:
                    if not self.rfkill_failed and not rfkill_failed:
                        log_failure("rfkill_read", error)
                    rfkill_failed = True
                if item["connected"]:
                    try:
                        if self.bus is None or self.bus.is_closed():
                            from gi.repository import Gio
                            self.bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
                        item.update(wifi_details(self.bus, item["interface"]))
                    except Exception as error:
                        if not self.wifi_failed and not wifi_failed:
                            log_failure("wifi_details", error)
                        wifi_failed = True
            if not item["connected"] or item["kind"] != "ethernet":
                continue
            try:
                item["linkSpeedMbps"] = link_speed_for(item["interface"])
            except Exception as error:
                log_failure("interface_details", error)
                item["message"] = "Connected locally; some details unavailable"
        self.rfkill_failed = rfkill_failed
        self.wifi_failed = wifi_failed
        selected = next((item for item in status["interfaces"]
                         if item["interface"] == status["interface"]), None)
        if selected:
            status.update(selected)
        name = status["interface"]
        if not status["connected"]:
            self.rates.previous = None
            return status
        counters = None
        try:
            counters = counters_for(name)
        except Exception as error:
            log_failure("interface_counters", error)
            partial = True
        index = next(row.get("ifindex") for row in links if row["ifname"] == name)
        down, up = self.rates.sample((name, index), counters, time.monotonic())
        status.update(downBytesPerSecond=down, upBytesPerSecond=up)
        if partial and "unavailable" not in status["message"]:
            status["message"] += "; some details unavailable"
        return status

    def refresh(self):
        self.pending = None
        if self.stopped:
            return False
        try:
            self.emit(dict(self.collect(), firewalld=self.firewalld))
        except Exception as error:
            log_failure("snapshot", error)
            self.rates.previous = None
            self.emit(empty_status())
        return False

    def tick(self):
        self.open_netlink()
        self.schedule()
        return not self.stopped

    def stop(self, *args):
        self.stopped = True
        self.loop.quit()
        # Keep signal sources installed until the common cleanup path.
        return True

    def run(self):
        from gi.repository import Gio

        # Observe ownership without starting an optional firewall daemon.
        watch = Gio.bus_watch_name(
            Gio.BusType.SYSTEM, "org.fedoraproject.FirewallD1", Gio.BusNameWatcherFlags.NONE,
            self.firewall_changed, self.firewall_changed)
        try:
            self.sources.extend(self.glib_unix.signal_add(
                self.glib.PRIORITY_DEFAULT, sig, self.stop)
                for sig in (signal.SIGTERM, signal.SIGINT))
            self.open_netlink()
            self.refresh()
            self.sources.append(self.glib.timeout_add_seconds(10, self.tick))
            if not self.stopped:
                self.loop.run()
        finally:
            Gio.bus_unwatch_name(watch)
            self.stopped = True
            for source in self.sources + [self.pending, self.netlink_watch]:
                if source is not None:
                    self.glib.source_remove(source)
            if self.netlink is not None:
                self.netlink.close()


def main():
    import argparse
    argparse.ArgumentParser(description=__doc__).parse_args()
    try:
        import gi
        gi.require_version("GLibUnix", "2.0")
        from gi.repository import GLib, GLibUnix  # type: ignore[attr-defined]
    except (ImportError, ValueError) as error:
        log_failure("dependency", error)
        print(json.dumps(empty_status("Network monitor requires PyGObject/GLib")), flush=True)
        return 1
    monitor = Monitor(GLib, GLibUnix)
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
