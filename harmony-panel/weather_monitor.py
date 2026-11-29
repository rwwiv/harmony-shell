#!/usr/bin/env python3
"""Current weather for the Controls footer. Location from GeoClue, forecast from Open-Meteo.

Writes one JSON object per update to stdout:
  {"version": 1, "available": true, "temperature": 54.1, "high": 58.0, "low": 44.2,
   "code": 3, "unit": "F"}
or {"version": 1, "available": false, "reason": "no_location" | "offline" | "bad_response"}.
Usage: weather_monitor.py [fahrenheit|celsius]. Refreshes every 15 minutes; the
location is looked up once per run. No coordinates are logged.
"""

import json
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

REFRESH_SECONDS = 900
RETRY_SECONDS = 120
HTTP_TIMEOUT = 10
GEOCLUE_TIMEOUT = 20
# GeoClue accuracy level 4 (city) is enough for weather.
ACCURACY_CITY = 4


def emit(payload):
    sys.stdout.write(json.dumps(dict(version=1, **payload), separators=(",", ":")) + "\n")
    sys.stdout.flush()


def locate():
    """(latitude, longitude) from GeoClue, or None if it isn't available or allowed."""
    try:
        import gi

        gi.require_version("Gio", "2.0")
        from gi.repository import Gio, GLib
    except (ImportError, ValueError):
        return None
    try:
        bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)

        def call(path, interface, method, args=None, signature=None):
            return bus.call_sync("org.freedesktop.GeoClue2", path, interface, method, args,
                                 GLib.VariantType(signature) if signature else None,
                                 Gio.DBusCallFlags.NONE, 5000, None)

        client = call("/org/freedesktop/GeoClue2/Manager", "org.freedesktop.GeoClue2.Manager",
                      "GetClient", None, "(o)").unpack()[0]
        props = "org.freedesktop.DBus.Properties"
        iface = "org.freedesktop.GeoClue2.Client"
        call(client, props, "Set", GLib.Variant("(ssv)", (iface, "DesktopId", GLib.Variant("s", "harmony"))))
        call(client, props, "Set", GLib.Variant("(ssv)", (iface, "RequestedAccuracyLevel", GLib.Variant("u", ACCURACY_CITY))))
        call(client, iface, "Start")
        deadline = time.monotonic() + GEOCLUE_TIMEOUT
        location = "/"
        while location == "/" and time.monotonic() < deadline:
            location = call(client, props, "Get", GLib.Variant("(ss)", (iface, "Location")), "(v)").unpack()[0]
            if location == "/":
                GLib.MainContext.default().iteration(False)
                time.sleep(0.5)
        if location == "/":
            return None
        get = lambda name: call(location, props, "Get", GLib.Variant("(ss)", ("org.freedesktop.GeoClue2.Location", name)), "(v)").unpack()[0]
        coordinates = (round(get("Latitude"), 2), round(get("Longitude"), 2))
        call(client, iface, "Stop")
        return coordinates
    except Exception:  # GLib.Error: GeoClue absent, or Harmony not allowed in geoclue.conf.
        return None


def forecast(latitude, longitude, unit):
    query = urllib.parse.urlencode({
        "latitude": latitude, "longitude": longitude,
        "current": "temperature_2m,weather_code", "daily": "temperature_2m_max,temperature_2m_min",
        "forecast_days": 1, "timezone": "auto", "temperature_unit": unit,
    })
    with urllib.request.urlopen("https://api.open-meteo.com/v1/forecast?" + query, timeout=HTTP_TIMEOUT) as response:
        body = json.load(response)
    return {
        "available": True,
        "temperature": float(body["current"]["temperature_2m"]),
        "code": int(body["current"]["weather_code"]),
        "high": float(body["daily"]["temperature_2m_max"][0]),
        "low": float(body["daily"]["temperature_2m_min"][0]),
        "unit": "F" if unit == "fahrenheit" else "C",
    }


def main(argv):
    unit = argv[0] if argv and argv[0] in ("fahrenheit", "celsius") else "celsius"
    coordinates = None
    # GeoClue answers only once a location agent is registered; keep asking.
    while coordinates is None:
        coordinates = locate()
        if coordinates is None:
            emit({"available": False, "reason": "no_location"})
            time.sleep(RETRY_SECONDS)
    while True:
        try:
            emit(forecast(*coordinates, unit))
            time.sleep(REFRESH_SECONDS)
        except (urllib.error.URLError, OSError, TimeoutError):
            emit({"available": False, "reason": "offline"})
            time.sleep(RETRY_SECONDS)
        except (KeyError, ValueError, TypeError, IndexError):
            emit({"available": False, "reason": "bad_response"})
            time.sleep(REFRESH_SECONDS)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
