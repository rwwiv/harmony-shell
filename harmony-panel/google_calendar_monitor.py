#!/usr/bin/env python3
"""Google Calendar bridge through GNOME Online Accounts. Read-only.

Speaks the panel's v2 calendar protocol: stdin takes
six-week range requests, stdout carries snapshots. Events come from the Google
Calendar API for every calendar ticked in Google Calendar's sidebar, using the
OAuth token GOA already holds; nothing here stores credentials. Each event adds
`color` (its own Google color, else its calendar's) and `url` (meeting link,
else the event page). Snapshots stay in memory only.

Diagnostics on stderr are only {"operation": <reason>} records; no event text,
tokens or exception messages are logged.
"""

import hashlib
import json
import os
import select
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import date, datetime, timedelta

API = "https://www.googleapis.com/calendar/v3"
HTTP_TIMEOUT = 10
MAX_EVENTS = 2048
MAX_BYTES = 1024 * 1024
BUFFER_MONTHS = 12
# Refetch the shown range this often, and treat a cached range as fresh this long.
REFRESH_SECONDS = 300
# The panel restarts a reader silent for 95s; resend the shown snapshot this often.
HEARTBEAT_SECONDS = 60
FRESH_SECONDS = 60
CALENDAR_LIST_SECONDS = 600
MAX_CACHED_RANGES = 8
# Google Calendar's modern event palette ("1".."11"), as its web UI shows them.
EVENT_COLORS = {
    "1": "#7986cb", "2": "#33b679", "3": "#8e24aa", "4": "#e67c73", "5": "#f6bf26",
    "6": "#f4511e", "7": "#039be5", "8": "#616161", "9": "#3f51b5", "10": "#0b8043",
    "11": "#d50000",
}


def diagnostic(operation):
    print(json.dumps({"operation": operation}), file=sys.stderr, flush=True)


def month_grids(first):
    """Nearest-first civil month grids, using the request's weekday alignment."""
    viewed = first + timedelta(days=14)
    month = viewed.year * 12 + viewed.month - 1
    grids = []
    for offset in [0, *(step for n in range(1, BUFFER_MONTHS + 1) for step in (n, -n))]:
        year, index = divmod(month + offset, 12)
        if not 1971 <= year <= 2100:
            continue
        start = date(year, index + 1, 1)
        start -= timedelta(days=(start.weekday() - first.weekday()) % 7)
        end = start + timedelta(days=42)
        if start.year >= 1971 and end.year <= 2100:
            grids.append((start.isoformat(), end.isoformat()))
    return grids


def clean_text(value):
    def forbidden(character):
        return unicodedata.category(character) in {"Cc", "Cs", "Co"} or character in (
            "\u202a\u202b\u202c\u202d\u202e\u2066\u2067\u2068\u2069"
        )

    return " ".join(
        "".join(
            " " if forbidden(c) else c
            for c in (value or "")[:640]
        ).split()
    )[:160]


def validate_request(value):
    if not isinstance(value, dict) or set(value) != {"version", "op", "id", "first", "last"}:
        raise ValueError("request shape")
    if value["version"] != 2 or value["op"] != "range":
        raise ValueError("request version")
    if type(value["id"]) is not int or not 0 <= value["id"] <= 2147483647:
        raise ValueError("request id")
    first, last = (date.fromisoformat(value[key]) for key in ("first", "last"))
    if (
        first.isoformat() != value["first"]
        or last.isoformat() != value["last"]
        or (last - first).days != 42
    ):
        raise ValueError("request range")


def event_record(source, uid, recurrence, title, start, end, all_day, first, last):
    """Project an expanded occurrence into civil days, with an exclusive end.

    Timed inputs are aware datetimes in the display zone.
    All-day inputs are dates: never shift them through UTC.
    """
    if not isinstance(uid, str) or not uid:
        raise ValueError("missing uid")
    if (end < start) if all_day else (end.timestamp() < start.timestamp()):
        raise ValueError("negative duration")
    if all_day:
        end = max(end, start + timedelta(days=1))
        day_first, day_last = start, end
        start_ms = end_ms = 0
    else:
        day_first = start.date()
        final_instant = datetime.fromtimestamp(
            max(start.timestamp(), end.timestamp() - 0.000001), end.tzinfo
        )
        day_last = final_instant.date() + timedelta(days=1)
        start_ms, end_ms = int(start.timestamp() * 1000), int(end.timestamp() * 1000)
    if day_first >= last or day_last <= first:
        return None
    identity = json.dumps([source, uid, recurrence or start.isoformat()], ensure_ascii=True)
    record = {
        "id": hashlib.sha256(identity.encode()).hexdigest(),
        "title": clean_text(title) or "Untitled event",
        "allDay": all_day,
        "start": start_ms,
        "end": end_ms,
        "first": max(day_first, first).isoformat(),
        "last": min(day_last, last).isoformat(),
    }
    if all_day:
        record.update(spanFirst=day_first.isoformat(), spanLast=day_last.isoformat())
    return record


class SignInNeeded(Exception):
    pass


class ReadFailed(Exception):
    pass


class Accounts:
    """GOA Google accounts with calendars enabled, and their access tokens."""

    def __init__(self):
        import gi

        gi.require_version("Gio", "2.0")
        from gi.repository import Gio, GLib

        self.Gio, self.GLib = Gio, GLib
        self.bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)

    def call(self, path, interface, method, signature):
        return self.bus.call_sync(
            "org.gnome.OnlineAccounts", path, interface, method, None,
            self.GLib.VariantType(signature), self.Gio.DBusCallFlags.NONE, 5000, None,
        ).unpack()

    def paths(self):
        objects = self.call(
            "/org/gnome/OnlineAccounts", "org.freedesktop.DBus.ObjectManager",
            "GetManagedObjects", "(a{oa{sa{sv}}})",
        )[0]
        found = []
        for path, interfaces in objects.items():
            account = interfaces.get("org.gnome.OnlineAccounts.Account", {})
            if (account.get("ProviderType") == "google" and not account.get("CalendarDisabled", True)
                    and "org.gnome.OnlineAccounts.OAuth2Based" in interfaces):
                found.append(path)
        return sorted(found)

    def token(self, path):
        try:
            return self.call(path, "org.gnome.OnlineAccounts.OAuth2Based", "GetAccessToken", "(si)")[0]
        except Exception as error:  # GLib.Error: GOA needs the user to sign in again.
            raise SignInNeeded() from error


def get(token, path, params):
    url = API + path + "?" + urllib.parse.urlencode(params)
    request = urllib.request.Request(url, headers={"Authorization": "Bearer " + token})
    try:
        with urllib.request.urlopen(request, timeout=HTTP_TIMEOUT) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        if error.code in (401, 403):
            raise SignInNeeded() from error
        raise ReadFailed() from error


def local_midnight(day):
    return datetime(day.year, day.month, day.day).astimezone()


def event_url(item):
    for entry in (item.get("conferenceData") or {}).get("entryPoints") or []:
        if entry.get("entryPointType") == "video" and str(entry.get("uri", "")).startswith("https://"):
            return entry["uri"]
    for key in ("hangoutLink", "htmlLink"):
        value = item.get(key) or ""
        if value.startswith("https://"):
            return value
    return ""


def declined(item):
    return any(a.get("self") and a.get("responseStatus") == "declined" for a in item.get("attendees") or [])


def project(calendar, item, first, last):
    """One API event to a panel record, or None when it falls outside or was declined."""
    if item.get("status") == "cancelled" or declined(item):
        return None
    start, end = item.get("start") or {}, item.get("end") or {}
    all_day = "date" in start
    if all_day:
        begin = date.fromisoformat(start["date"])
        finish = date.fromisoformat(end.get("date", start["date"]))
    else:
        begin = datetime.fromisoformat(start["dateTime"]).astimezone()
        finish = datetime.fromisoformat(end.get("dateTime", start["dateTime"])).astimezone()
    record = event_record(
        calendar["id"], item.get("iCalUID") or item["id"], item["id"],
        item.get("summary"), begin, finish, all_day, first, last,
    )
    if record is None:
        return None
    record["color"] = EVENT_COLORS.get(item.get("colorId", ""), calendar.get("backgroundColor") or "")
    url = event_url(item)
    if url:
        record["url"] = url[:2048]
    return record


class Monitor:
    def __init__(self):
        self.accounts = None
        self.request = None
        self.generation = 0
        self.cache = {}  # (first, last) -> (fetched_at, events)
        self.calendars = {}  # account path -> (fetched_at, [calendar])
        self.last_refresh = 0.0
        self.last_emit = 0.0
        self.pool = ThreadPoolExecutor(max_workers=4)

    def emit(self, payload):
        text = json.dumps(payload, ensure_ascii=True, separators=(",", ":"))
        if len(text) > MAX_BYTES:
            diagnostic("output_limit")
            return
        sys.stdout.write(text + "\n")
        sys.stdout.flush()
        if not payload.get("preload"):
            self.last_emit = time.monotonic()

    def frame(self, status, events, reason=None, accounts=(), offline=False, preload=None):
        request = preload or self.request
        payload = {
            "version": 2, "id": request["id"], "first": request["first"], "last": request["last"],
            "status": status, "events": events, "accounts": list(accounts), "offline": offline,
            "unreadable": 0, "generation": self.generation,
        }
        if preload:
            payload["preload"] = True
        if reason:
            payload["reason"] = reason
        return payload

    def calendar_list(self, path, token):
        held = self.calendars.get(path)
        if held and time.monotonic() - held[0] < CALENDAR_LIST_SECONDS:
            return held[1]
        items = get(token, "/users/me/calendarList", {
            "fields": "items(id,backgroundColor,selected,hidden)", "minAccessRole": "reader",
        }).get("items", [])
        calendars = [c for c in items if c.get("selected") and not c.get("hidden")]
        self.calendars[path] = (time.monotonic(), calendars)
        return calendars

    def calendar_events(self, token, calendar, first, last):
        params = {
            "timeMin": local_midnight(first).isoformat(), "timeMax": local_midnight(last).isoformat(),
            "singleEvents": "true", "maxResults": "2500",
            "fields": "items(id,iCalUID,status,summary,start,end,colorId,htmlLink,hangoutLink,"
                      "conferenceData/entryPoints(entryPointType,uri),attendees(self,responseStatus)),nextPageToken",
        }
        records, page = [], None
        while True:
            if page:
                params["pageToken"] = page
            body = get(token, "/calendars/" + urllib.parse.quote(calendar["id"], safe="") + "/events", params)
            for item in body.get("items", []):
                record = project(calendar, item, first, last)
                if record:
                    records.append(record)
            page = body.get("nextPageToken")
            if not page or len(records) >= MAX_EVENTS:
                return records

    def fetch(self, first_text, last_text):
        """All selected calendars' events for a range. Raises SignInNeeded, OSError, ReadFailed."""
        if self.accounts is None:
            self.accounts = Accounts()
        first, last = date.fromisoformat(first_text), date.fromisoformat(last_text)
        paths = self.accounts.paths()
        if not paths:
            return None
        jobs = []
        for path in paths:
            token = self.accounts.token(path)
            for calendar in self.calendar_list(path, token):
                jobs.append(self.pool.submit(self.calendar_events, token, calendar, first, last))
        events = [record for job in jobs for record in job.result()]
        events.sort(key=lambda e: (e["first"], not e["allDay"], e["start"], e["title"]))
        return events[:MAX_EVENTS]

    def observe(self, key, quiet=False, preload=None):
        """Fetch one range and publish it. Returns True when Google answered."""
        cached = self.cache.get(key)
        try:
            events = self.fetch(*key)
        except SignInNeeded:
            if not preload:
                signin = [{"provider": "google", "selected": True, "state": "signin"}]
                self.emit(self.frame("ready", [], accounts=signin))
            return False
        except (OSError, TimeoutError):
            if not preload:
                diagnostic("calendar_offline")
                if cached:
                    self.emit(self.frame("stale", cached[1], "calendar_offline", offline=True))
                else:
                    self.emit(self.frame("unavailable", [], "calendar_offline", offline=True))
            return False
        except (ReadFailed, ValueError, KeyError):
            if not preload:
                diagnostic("calendar_read_failed")
                self.emit(self.frame("stale" if cached else "unavailable",
                                     cached[1] if cached else [], "calendar_read_failed"))
            return False
        if events is None:
            if not preload:
                self.emit(self.frame("unavailable", [], "no_calendars"))
            return True
        changed = not cached or cached[1] != events
        self.cache[key] = (time.monotonic(), events)
        while len(self.cache) > MAX_CACHED_RANGES:
            self.cache.pop(next(iter(self.cache)))
        if preload:
            self.emit(self.frame("ready", events, preload=preload))
        elif changed or not quiet:
            self.emit(self.frame("ready", events, "events_changed" if quiet and changed else None))
        return True

    def handle(self, request):
        self.request = request
        key = (request["first"], request["last"])
        cached = self.cache.get(key)
        if cached:
            self.emit(self.frame("ready", cached[1]))
            if time.monotonic() - cached[0] < FRESH_SECONDS:
                self.prefetch()
                return
        else:
            self.emit(self.frame("loading", []))
        if self.observe(key, quiet=bool(cached)):
            self.last_refresh = time.monotonic()
            self.prefetch()

    def prefetch(self):
        """Neighbouring months as preload frames, so navigation shows events at once."""
        first = date.fromisoformat(self.request["first"])
        for begin, end in month_grids(first)[1:3]:
            key = (begin, end)
            held = self.cache.get(key)
            if held and time.monotonic() - held[0] < REFRESH_SECONDS:
                self.emit(self.frame("ready", held[1], preload={"id": self.request["id"], "first": begin, "last": end}))
                continue
            if pending_input():
                return
            self.observe(key, preload={"id": self.request["id"], "first": begin, "last": end})

    def tick(self):
        """Refetch when due; otherwise resend the shown range so the panel knows we're alive."""
        if not self.request:
            return
        if time.monotonic() - self.last_refresh >= REFRESH_SECONDS:
            self.refresh()
            return
        key = (self.request["first"], self.request["last"])
        if key in self.cache:
            self.emit(self.frame("ready", self.cache[key][1]))
        else:
            self.observe(key)

    def refresh(self):
        if not self.request:
            return
        self.generation += 1
        key = (self.request["first"], self.request["last"])
        self.cache = {key: self.cache[key]} if key in self.cache else {}
        self.calendars.clear()
        self.observe(key, quiet=True)
        self.last_refresh = time.monotonic()


def pending_input():
    return bool(select.select([sys.stdin], [], [], 0)[0])


def main():
    monitor = Monitor()
    buffer = b""
    while True:
        wait = max(1.0, HEARTBEAT_SECONDS - (time.monotonic() - monitor.last_emit)) if monitor.request else None
        ready = select.select([sys.stdin], [], [], wait)[0]
        if not ready:
            monitor.tick()
            continue
        chunk = os.read(sys.stdin.fileno(), 65536)
        if not chunk:
            return 0
        buffer += chunk
        lines = buffer.split(b"\n")
        buffer = lines.pop()
        if len(buffer) > 4096:
            diagnostic("invalid_request")
            return 1
        latest = None
        for line in lines:
            if not line.strip():
                continue
            try:
                value = json.loads(line)
                validate_request(value)
                latest = value
            except (ValueError, TypeError, KeyError):
                diagnostic("invalid_request")
        # Only the newest pending range matters; earlier ones were navigated past.
        if latest:
            monitor.handle(latest)


if __name__ == "__main__":
    sys.exit(main())
