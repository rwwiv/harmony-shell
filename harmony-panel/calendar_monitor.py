#!/usr/bin/env python3
"""Read-only EDS calendar bridge. Events live only in memory and stdout IPC.

No import opens accounts or D-Bus. stdin accepts only versioned six-week ranges.
The GLib owner watches source membership; one cancellable background query owns
ECal clients. A hard deadline bounds ECal's non-cancellable internal UID reads.
Diagnostics never contain exception messages, source IDs or calendar content.
"""

import hashlib
import json
import os
import signal
import sys
import threading
import unicodedata
from datetime import date, datetime, time, timedelta, timezone
from dataclasses import dataclass, field
from zoneinfo import ZoneInfo

MAX_EVENTS = 2048
MAX_BYTES = 1024 * 1024
DEADLINE_SECONDS = 25
MAX_BUFFER_EVENTS = 8192
MAX_BUFFER_BYTES = 8 * MAX_BYTES
BUFFER_MONTHS = 12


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


class RangeBuffer:
    """Main-loop-owned, bounded event chunks. Never retains account identity/state."""
    def __init__(self):
        self.ranges = []
        self.chunks = {}
        self.attempted = set()

    def recenter(self, first):
        self.ranges = month_grids(first)
        self.chunks = {key: value for key, value in self.chunks.items() if key in self.ranges}
        self.attempted.intersection_update(self.ranges)

    def clear(self):
        self.chunks.clear()
        self.attempted.clear()

    def next_range(self):
        return next((key for key in self.ranges if key not in self.chunks and key not in self.attempted), None)

    def put(self, key, events, offline):
        self.attempted.add(key)
        size = len(json.dumps(events, ensure_ascii=True, separators=(",", ":")).encode())
        others = [value for other, value in self.chunks.items() if other != key]
        self.chunks.pop(key, None)
        if (key not in self.ranges or len(events) > MAX_EVENTS or size > MAX_BYTES
                or sum(len(value[0]) for value in others) + len(events) > MAX_BUFFER_EVENTS
                or sum(value[2] for value in others) + size > MAX_BUFFER_BYTES):
            return False
        self.chunks[key] = (events, offline, size)
        return True


@dataclass
class CalendarClient:
    client: object
    generation: int
    dead: threading.Event = field(default_factory=threading.Event)
    active: threading.Event = field(default_factory=threading.Event)
    invalidated: threading.Event = field(default_factory=threading.Event)
    ready: threading.Event = field(default_factory=threading.Event)
    handlers: list = field(default_factory=list)
    view: object = None


def clean_text(value, version=2):
    def forbidden(character):
        category = unicodedata.category(character)
        if version == 1:
            return category.startswith("C")
        return category in {"Cc", "Cs", "Co"} or character in (
            "\u202a\u202b\u202c\u202d\u202e\u2066\u2067\u2068\u2069"
        )

    return " ".join(
        "".join(
            " " if forbidden(c) else c
            for c in (value or "")[:640]
        ).split()
    )[:160]


def parse_request(value):
    if not isinstance(value, dict) or set(value) != {
        "version",
        "op",
        "id",
        "first",
        "last",
    }:
        raise ValueError("request shape")
    if value["version"] not in (1, 2) or value["op"] != "range":
        raise ValueError("request version")
    if type(value["id"]) is not int or not 0 <= value["id"] <= 2147483647:
        raise ValueError("request id")
    first, last = (date.fromisoformat(value[key]) for key in ("first", "last"))
    if (
        first.isoformat() != value["first"]
        or last.isoformat() != value["last"]
        or (value["version"] == 1 and (first.year < 1971 or last.year > 2100))
        or (last - first).days != 42
    ):
        raise ValueError("request range")
    return first, last


def event_record(source, uid, recurrence, title, start, end, all_day, first, last, version=1):
    """Project an expanded occurrence into civil days, with an exclusive end.

    Timed inputs are aware datetimes in the display zone, not fixed UTC offsets.
    All-day inputs are dates: never shift them through UTC.
    """
    if version == 2 and (not isinstance(uid, str) or not uid):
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
    identity = json.dumps(
        [source, uid, recurrence or start.isoformat()], ensure_ascii=True
    )
    record = {
        "id": hashlib.sha256(identity.encode()).hexdigest(),
        "title": clean_text(title, version) or "Untitled event",
        "allDay": all_day,
        "start": start_ms,
        "end": end_ms,
        "first": max(day_first, first).isoformat(),
        "last": min(day_last, last).isoformat(),
    }
    if version == 2 and all_day:
        record.update(spanFirst=day_first.isoformat(), spanLast=day_last.isoformat())
    return record


def load_gi():
    import gi

    gi.require_version("EDataServer", "1.2")
    gi.require_version("ECal", "2.0")
    # EDS 3.60 on this system uses libical 4; older EDS uses libical 3.
    from gi.repository import ECal, EDataServer, Gio, GLib, ICalGLib

    return ECal, EDataServer, Gio, GLib, ICalGLib


def component_record(
    component, begins, ends, source, first, last, zone, display_zone, cancelled_status,
    version=1,
):
    if component.get_status() == cancelled_status:
        return None
    all_day = begins.is_date()

    def convert(value):
        if all_day:
            return date(value.get_year(), value.get_month(), value.get_day())
        return datetime.fromtimestamp(
            value.as_timet_with_zone(value.get_timezone() or zone), display_zone
        )

    rid = component.get_recurrenceid()
    recurrence = "" if rid.is_null_time() else rid.as_ical_string()
    return event_record(
        source,
        component.get_uid(),
        recurrence,
        component.get_summary(),
        convert(begins),
        convert(ends),
        all_day,
        first,
        last,
        version,
    )


class Bridge:
    def __init__(self, api, emit, diagnostic):
        self.ECal, self.EDS, self.Gio, self.GLib, self.ICal = api
        self.emit = emit
        self.diagnostic = diagnostic
        self.loop = self.GLib.MainLoop()
        self.registry = None
        self.registry_handlers = []
        self.source_handlers = []
        self.request = None
        self.epoch = 0
        self.busy = False
        self.pending = False
        self.cancel = self.Gio.Cancellable()
        self.events = []
        self.has_snapshot = False
        self.last_failure = None
        self.native_failure = False
        self.input_buffer = b""
        self.deadline = 0
        self.debounce = 0
        self.closed = False
        self.accounts = []
        self.offline = False
        self.unreadable = 0
        self.connecting = set()
        # Workers own clients; stop may release idle clients under the same lock.
        # Main-loop invalidations only advance a generation while reads unwind.
        self.source_generation = 0
        self.client_generation = 0
        self.clients = {}
        self.client_lock = threading.Lock()
        self.buffer = RangeBuffer()
        self.prefetch_idle = 0
        self.replay_idle = 0
        self.replay_owner = None
        self.replay_keys = []
        self.refresh_invalidation = False
        self.watch_lost = False
        self.coverage_lost = False
        self.watch_retry = True
        self.watch_failures = 0
        self.account_dirty = False

    def publish(self, status, reason=None):
        if self.request is None:
            return
        payload = {
            "version": self.request["version"],
            "id": self.request["id"],
            "first": self.request["first"],
            "last": self.request["last"],
            "status": status,
            "events": self.events,
        }
        if self.request["version"] == 2:
            payload.update(accounts=self.accounts, offline=self.offline, unreadable=self.unreadable,
                           generation=self.epoch)
            if reason or status in {"stale", "unavailable"}:
                payload["reason"] = reason or self.last_failure or "no_calendars"
        text = json.dumps(payload, ensure_ascii=True, separators=(",", ":"))
        if len(text) > MAX_BYTES:
            self.clear_buffer()
            self.events = []
            self.has_snapshot = False
            self.accounts = []
            self.offline = False
            self.failure("output_limit")
            return
        self.emit(text)
        if self.request["version"] == 2 and status == "ready":
            self.queue_replay()

    def cancel_replay(self):
        if self.replay_idle:
            self.GLib.source_remove(self.replay_idle)
            self.replay_idle = 0
        self.replay_owner = None
        self.replay_keys = []

    def clear_buffer(self):
        self.cancel_replay()
        self.buffer.clear()

    def queue_replay(self):
        self.cancel_replay()
        if self.closed or not self.request or self.request["version"] != 2:
            return
        foreground = (self.request["first"], self.request["last"])
        self.replay_keys = [key for key in self.buffer.ranges
                            if key != foreground and key in self.buffer.chunks]
        if self.replay_keys:
            self.replay_owner = (self.request.copy(), self.epoch)
            self.replay_idle = self.GLib.idle_add(
                self.replay_held, self.replay_owner, priority=self.GLib.PRIORITY_LOW)

    def publish_preload(self, request, epoch, key):
        # Old writes already in the pipe are deliberately rejected by the UI.
        # A held chunk can be admitted again only under the current foreground.
        if (self.closed or request != self.request or epoch != self.epoch
                or request["version"] != 2 or not self.has_snapshot or self.pending):
            return False
        held = self.buffer.chunks.get(key)
        if held is None:
            return False
        events, client_offline, _size = held
        accounts = list(self.account_state(self.selected_sources()).values())
        payload = dict(version=2, id=request["id"], first=key[0], last=key[1], status="ready",
                       events=events, accounts=accounts, unreadable=0, preload=True, generation=epoch,
                       offline=client_offline or any(account["selected"] and account["state"] == "offline"
                                                     for account in accounts))
        text = json.dumps(payload, ensure_ascii=True, separators=(",", ":"))
        if len(text) > MAX_BYTES:
            self.diagnostic("prefetch_limit")
            return False
        self.emit(text)
        return True

    def replay_held(self, owner):
        # Identity also fences a cancelled/replaced queue in the same epoch.
        if owner is not self.replay_owner:
            return False
        self.replay_idle = 0
        request, epoch = owner
        if (self.closed or request != self.request or epoch != self.epoch
                or not self.has_snapshot or self.pending):
            self.cancel_replay()
            return False
        key = self.replay_keys.pop(0)
        # Recheck membership and current account facts on each turn. At most one
        # bounded reply per low-priority idle; input and foreground work go first.
        self.publish_preload(request, epoch, key)
        if self.replay_keys:
            self.replay_idle = self.GLib.idle_add(self.replay_held, owner, priority=self.GLib.PRIORITY_LOW)
        else:
            self.replay_owner = None
        return False

    def failure(self, operation):
        if operation != self.last_failure:
            self.diagnostic(operation)
            self.last_failure = operation
        self.publish("stale" if self.has_snapshot else "unavailable")

    def native_log(self, *_args):
        # ECal's UID expansion logs some failures instead of returning GError.
        # Never forward that message: it can include a source name or UID.
        self.native_failure = True

    def clear_deadline(self):
        if self.deadline:
            self.GLib.source_remove(self.deadline)
            self.deadline = 0

    def expired(self):
        self.deadline = 0
        self.cancel.cancel()
        self.failure("query_timeout")
        # Some internal ECal reads ignore cancellable. Exit only this helper;
        # The client clears its snapshot on helper exit and restarts with backoff.
        os._exit(2)

    def start(self):
        for domain in (None, "libecal", "libedataserver", "GLib", "GLib-GIO"):
            self.GLib.log_set_handler(
                domain, self.GLib.LogLevelFlags.LEVEL_MASK, self.native_log, None
            )
        os.set_blocking(sys.stdin.fileno(), False)
        self.GLib.io_add_watch(
            sys.stdin.fileno(), self.GLib.IO_IN | self.GLib.IO_HUP, self.read_input
        )
        for signum in (signal.SIGTERM, signal.SIGINT):
            self.GLib.unix_signal_add(self.GLib.PRIORITY_DEFAULT, signum, self.stop)
        self.GLib.timeout_add_seconds(60, self.refresh)
        self.loop.run()

    def stop(self):
        self.closed = True
        for source, handler in self.source_handlers:
            source.disconnect(handler)
        self.source_handlers.clear()
        if self.registry:
            for handler in self.registry_handlers:
                self.registry.disconnect(handler)
        self.registry_handlers.clear()
        self.clear_buffer()
        if self.prefetch_idle:
            self.GLib.source_remove(self.prefetch_idle)
            self.prefetch_idle = 0
        self.cancel.cancel()
        self.clear_deadline()
        if self.debounce:
            self.GLib.source_remove(self.debounce)
            self.debounce = 0
        if self.client_lock.acquire(blocking=False):
            try:
                self.clear_clients()
            finally:
                self.client_lock.release()
        self.loop.quit()
        return False

    def read_input(self, fd, condition):
        try:
            chunk = os.read(fd, 4096)
            if not chunk:
                return self.stop()
            self.input_buffer += chunk
            if len(self.input_buffer) > 8192:
                raise ValueError("input limit")
            while b"\n" in self.input_buffer:
                line, self.input_buffer = self.input_buffer.split(b"\n", 1)
                value = json.loads(line)
                first, last = parse_request(value)
                if value == self.request:
                    continue
                self.cancel_replay()
                self.request = value
                self.epoch += 1
                self.events = []
                self.has_snapshot = False
                self.accounts = []
                self.offline = False
                self.unreadable = 0
                if self.registry is not None:
                    self.cancel.cancel()
                if value["version"] == 2 and (first.year < 1971 or last.year > 2100):
                    self.publish("unavailable", "range")
                    continue
                if value["version"] == 2:
                    self.buffer.recenter(first)
                    held = self.buffer.chunks.get((value["first"], value["last"]))
                    if held is not None and self.registry is not None:
                        self.publish_held(held)
                        self.pending = False
                        self.queue_prefetch()
                        continue
                self.publish("loading" if value["version"] == 2 else "unavailable")
                if self.registry is None and not self.busy:
                    self.open_registry()
                else:
                    self.schedule(navigation=value["version"] == 2)
        except (ValueError, TypeError, OSError):
            self.diagnostic("invalid_request")
            return self.stop()
        return True

    def open_registry(self):
        self.busy = True
        self.cancel = self.Gio.Cancellable()
        self.deadline = self.GLib.timeout_add_seconds(DEADLINE_SECONDS, self.expired)
        self.EDS.SourceRegistry.new(self.cancel, self.registry_ready)

    def registry_ready(self, _source, result):
        self.clear_deadline()
        self.busy = False
        try:
            self.registry = self.EDS.SourceRegistry.new_finish(result)
            if self.closed:
                return
            for name in (
                "source-added",
                "source-removed",
                "source-changed",
                "source-enabled",
                "source-disabled",
            ):
                self.registry_handlers.append(self.registry.connect(name, self.sources_changed))
            self.watch_source_status()
            self.schedule()
        except Exception:  # noqa: BLE001 - GI boundary; never log private exception text.
            if not self.closed:
                self.failure("registry_unavailable")

    def sources_changed(self, *_args):
        if self.closed:
            return
        # Drop old details before reconnecting, including on account disable.
        self.epoch += 1
        self.source_generation += 1
        self.watch_failures = 0
        self.watch_source_status()
        self.clear_buffer()
        self.events = []
        self.has_snapshot = False
        self.accounts = []
        self.offline = False
        self.unreadable = 0
        self.cancel.cancel()
        self.publish("loading" if self.request and self.request["version"] == 2 else "unavailable", "sources_changed")
        self.schedule(source_change=True)

    def watch_source_status(self):
        for source, handler in self.source_handlers:
            source.disconnect(handler)
        self.source_handlers.clear()
        if self.registry and self.request and self.request["version"] == 2:
            for source in self.registry.list_sources(None):
                handler = source.connect_after("notify::connection-status", self.account_status_changed)
                self.source_handlers.append((source, handler))

    def account_status_changed(self, *_args):
        if not self.closed:
            # Status is transient, not a source configuration change. Retiring
            # the last client here could itself disconnect/reconnect the backend.
            if self.has_snapshot or self.buffer.chunks:
                self.invalidate_events()
            else:
                # Nothing is held yet. Cancelling initial client setup here can
                # cause the last client to disconnect and repeat its own startup.
                self.account_dirty = True

    def refresh(self):
        if self.closed:
            return False
        if self.request:
            if self.request["version"] == 2:
                # A missed notification cannot keep a buffered chunk indefinitely.
                self.clear_buffer()
                self.refresh_invalidation = True
                self.watch_failures = 0
                self.cancel.cancel()
            if self.registry is None and not self.busy:
                self.open_registry()
            else:
                self.schedule()
        return True

    def schedule(self, source_change=False, navigation=False):
        if self.closed:
            return
        self.pending = True
        if self.request and self.request["version"] == 1:
            if not self.debounce:
                self.debounce = self.GLib.timeout_add(150, self.dispatch)
        elif source_change:
            if self.debounce:
                self.GLib.source_remove(self.debounce)
            self.debounce = self.GLib.timeout_add(150, self.dispatch)
        elif navigation:
            if self.debounce:
                self.GLib.source_remove(self.debounce)
                self.debounce = 0
            self.dispatch()
        elif not self.debounce:
            self.dispatch()

    def selected_sources(self):
        return [source for source in self.registry.list_sources(self.EDS.SOURCE_EXTENSION_CALENDAR)
                if self.source_enabled(source)]

    def publish_held(self, held):
        events, client_offline, _size = held
        accounts = self.account_state(self.selected_sources())
        self.events = events
        self.accounts = list(accounts.values())
        self.offline = client_offline or any(account["selected"] and account["state"] == "offline"
                                            for account in self.accounts)
        self.unreadable = 0
        self.has_snapshot = True
        self.last_failure = None
        self.publish("ready")

    def queue_prefetch(self):
        if not self.closed and not self.prefetch_idle:
            self.prefetch_idle = self.GLib.idle_add(self.prefetch)

    def prefetch(self):
        self.prefetch_idle = 0
        if not self.busy and not self.pending and self.has_snapshot and self.request and self.request["version"] == 2:
            self.dispatch(background=True)
        return False

    def source_enabled(self, source):
        if not self.registry.check_enabled(source):
            return False
        if not source.get_extension(self.EDS.SOURCE_EXTENSION_CALENDAR).get_selected():
            return False
        seen = set()
        while source:
            if source.get_uid() in seen:
                return False
            seen.add(source.get_uid())
            if (
                source.has_extension(self.EDS.SOURCE_EXTENSION_COLLECTION)
                and not source.get_extension(
                    self.EDS.SOURCE_EXTENSION_COLLECTION
                ).get_calendar_enabled()
            ):
                return False
            parent = source.get_parent()
            source = self.registry.ref_source(parent) if parent else None
            if parent and source is None:
                return False
        return True

    def dispatch(self, background=False):
        self.debounce = 0
        if self.busy or not self.registry or not self.request or self.closed:
            return False
        first, last = parse_request(self.request)
        if self.request["version"] == 2 and (first.year < 1971 or last.year > 2100):
            return False
        request = self.request.copy()
        if background:
            key = self.buffer.next_range()
            if key is None:
                return False
            self.buffer.attempted.add(key)
            request.update(first=key[0], last=key[1])
        self.pending = False
        self.busy = True
        self.cancel = self.Gio.Cancellable()
        sources = [
            s
            for s in self.registry.list_sources(self.EDS.SOURCE_EXTENSION_CALENDAR)
            if self.source_enabled(s)
        ]
        collections_ready = all(
            source.get_connection_status() == self.EDS.SourceConnectionStatus.CONNECTED
            for source in self.registry.list_sources(
                self.EDS.SOURCE_EXTENSION_COLLECTION
            )
            if self.registry.check_enabled(source)
            and source.get_extension(
                self.EDS.SOURCE_EXTENSION_COLLECTION
            ).get_calendar_enabled()
        )
        if self.request["version"] == 2:
            collections_ready = self.account_state(sources)
        self.deadline = self.GLib.timeout_add_seconds(DEADLINE_SECONDS, self.expired)
        threading.Thread(
            target=self.collect,
            args=(
                self.epoch,
                request,
                sources,
                self.cancel,
                collections_ready,
                background,
            ),
            daemon=True,
        ).start()
        return False

    def collect(self, epoch, request, sources, cancel, collections_ready, background=False):
        with self.client_lock:
            if self.client_generation != self.source_generation or request["version"] == 1:
                self.clear_clients()
                self.client_generation = self.source_generation
            try:
                if not self.closed:
                    self.collect_serial(epoch, request, sources, cancel, collections_ready, background)
            finally:
                if self.closed or self.client_generation != self.source_generation:
                    self.clear_clients()

    def clear_clients(self):
        for uid in list(self.clients):
            self.drop_client(uid)

    def drop_client(self, uid):
        held = self.clients.pop(uid, None)
        if held:
            if held.view is not None and held.ready.is_set():
                self.coverage_lost = True
            held.active.clear()
            for owner, handler in held.handlers:
                owner.disconnect(handler)
            held.handlers.clear()
            # ECalClientView.dispose releases the server view asynchronously.
            # Do not call stop(): its synchronous D-Bus call has no cancellable
            # and could block the main-loop shutdown/deadline owner.
            held.view = None

    def watch_notice(self, held, kind):
        if kind == "online" and not held.ready.is_set():
            # Constructor property notifications describe the initial state,
            # which the first read samples after the view becomes ready.
            return
        if kind in {"dead", "failed"}:
            held.dead.set()
        if kind in {"dead", "failed", "ready"}:
            held.ready.set()
        self.GLib.idle_add(self.watch_changed, held, kind)

    def watch_changed(self, held, kind):
        # Signal payloads never cross threads. Disconnected/old watches cannot
        # invalidate a replacement client or a new source generation.
        if self.closed or not held.active.is_set() or held.generation != self.source_generation:
            return False
        if kind == "ready":
            return False
        if held.dead.is_set() and kind not in {"dead", "failed"}:
            return False
        if kind in {"dead", "failed"}:
            if held.invalidated.is_set():
                return False
            held.invalidated.set()
        self.invalidate_events("calendar_watch_failed" if kind in {"dead", "failed"} else None)
        return False

    def invalidate_events(self, failure=None, retry=True):
        self.epoch += 1
        self.clear_buffer()
        self.events = []
        self.has_snapshot = False
        self.accounts = []
        self.offline = False
        self.unreadable = 0
        self.cancel.cancel()
        self.publish("loading", "events_changed")
        if failure:
            self.watch_failures += 1
            self.failure(failure)
            retry = retry and self.watch_failures <= 1
        if retry:
            self.schedule(source_change=True)
        else:
            self.pending = False
            if self.debounce:
                self.GLib.source_remove(self.debounce)
                self.debounce = 0

    def client_v2(self, source, cancel):
        uid = source.get_uid()
        held = self.clients.get(uid)
        if held and held.dead.is_set():
            self.watch_lost = self.watch_lost or not held.invalidated.is_set()
            self.diagnostic("calendar_watch_failed")
            self.drop_client(uid)
            held = None
        if not held:
            # guint32 -1 skips the remote-connected wait; 0 can wait.
            client = self.ECal.Client.connect_sync(source, self.ECal.ClientSourceType.EVENTS, 0xFFFFFFFF, cancel)
            held = CalendarClient(client, self.client_generation)
            held.active.set()
            # ECal.Client.connect is the asynchronous constructor, not the
            # GObject signal method. connect_after avoids that GI name clash.
            self.clients[uid] = held
            try:
                handler = client.connect_after("backend-died", lambda *_args: self.watch_notice(held, "dead"))
                held.handlers.append((client, handler))
                handler = client.connect_after("notify::online", lambda *_args: self.watch_notice(held, "online"))
                held.handlers.append((client, handler))
                ok, view = client.get_view_sync("#t", cancel)
                if not ok or view is None:
                    raise ValueError("view unavailable")
                held.view = view
                # Suppress the initial object dump. Every delivered object signal
                # is then a real change, not a new watch invalidating itself.
                view.set_flags(self.ECal.ClientViewFlags.NONE)
                for name in ("objects-added", "objects-modified", "objects-removed"):
                    handler = view.connect_after(name, lambda *_args: self.watch_notice(held, "changed"))
                    held.handlers.append((view, handler))
                handler = view.connect_after("complete", lambda _view, error: self.watch_notice(held, "failed" if error else "ready"))
                held.handlers.append((view, handler))
                view.start()
                # Read only after initial view processing finishes, closing the
                # gap between the first snapshot and live change coverage. This
                # wait has no minimum delay and shares the worker's hard deadline.
                while not held.ready.is_set():
                    if cancel.is_cancelled() or self.closed:
                        raise ValueError("cancelled watch setup")
                    held.ready.wait(0.05)
                if held.dead.is_set():
                    raise ValueError("watch setup failed")
            except Exception:  # noqa: BLE001 - A failed subscription cannot authorize caching.
                if not cancel.is_cancelled():
                    self.watch_lost = True
                    self.watch_retry = False
                    self.diagnostic("calendar_watch_failed")
                self.drop_client(uid)
                raise
        return held.client

    def collect_serial(self, epoch, request, sources, cancel, collections_ready, background=False):
        if request["version"] == 2:
            self.collect_v2(epoch, request, sources, cancel, collections_ready, background)
            return
        events = {}
        failure = None
        online = collections_ready
        self.native_failure = False
        try:
            first, last = parse_request(request)
            tzid = self.GLib.TimeZone.new_local().get_identifier()
            display_zone = ZoneInfo(tzid)
            zone = self.ICal.Timezone.get_builtin_timezone(tzid)
            if zone is None:
                raise ValueError("timezone unavailable")
            start = int(datetime.combine(first, time(), display_zone).timestamp())
            end = int(datetime.combine(last, time(), display_zone).timestamp())
            iso = lambda stamp: datetime.fromtimestamp(stamp, timezone.utc).strftime(
                "%Y%m%dT%H%M%SZ"
            )
            # The optional TZLOC argument also controls backend filtering of
            # floating/DATE events; the client default alone does not do that.
            query = f'(occur-in-time-range? (make-time "{iso(start)}") (make-time "{iso(end)}") {json.dumps(tzid)})'
            for source in sources:
                if cancel.is_cancelled():
                    break
                client = self.ECal.Client.connect_sync(
                    source, self.ECal.ClientSourceType.EVENTS, 2, cancel
                )
                client.set_default_timezone(zone)
                ok, objects = client.get_object_list_sync(query, cancel)
                if not ok or len(objects) > MAX_EVENTS:
                    raise ValueError("object limit or failed read")
                uids = {obj.get_uid() for obj in objects}
                if None in uids:
                    raise ValueError("missing uid")
                callback_error = []
                source_uid = source.get_uid()

                def occurrence(
                    component,
                    begins,
                    ends,
                    *_args,
                    source_uid=source_uid,
                    errors=callback_error,
                ):
                    try:
                        if cancel.is_cancelled():
                            return False
                        record = component_record(
                            component,
                            begins,
                            ends,
                            source_uid,
                            first,
                            last,
                            zone,
                            display_zone,
                            self.ICal.PropertyStatus.CANCELLED,
                        )
                        if record:
                            events[record["id"]] = record
                        if len(events) > MAX_EVENTS:
                            raise ValueError("event limit")
                        return True
                    except Exception:  # noqa: BLE001 - GI callbacks must report failure without leaking payloads.
                        errors.append(True)
                        return False

                for uid in uids:
                    if cancel.is_cancelled():
                        break
                    # ECal merges RRULE/RDATE/EXDATE and detached overrides for
                    # this UID. Never implement recurrence arithmetic ourselves.
                    client.generate_instances_for_uid_sync(
                        uid, start, end, cancel, occurrence, None
                    )
                    if callback_error or self.native_failure:
                        raise ValueError("instance expansion failed")
                online = online and client.is_online()
            result = sorted(
                events.values(),
                key=lambda e: (not e["allDay"], e["start"], e["title"], e["id"]),
            )
        except Exception:  # noqa: BLE001 - Preserve the last snapshot on any worker failure.
            failure = "calendar_read_failed"
            result = []
        self.GLib.idle_add(self.complete, epoch, result, failure, online, bool(sources))

    def source_collection(self, source):
        seen = set()
        while source and source.get_uid() not in seen:
            seen.add(source.get_uid())
            if source.has_extension(self.EDS.SOURCE_EXTENSION_COLLECTION):
                return source.get_uid()
            parent = source.get_parent()
            source = self.registry.ref_source(parent) if parent else None
        return None

    def account_state(self, sources):
        selected = {self.source_collection(source) for source in sources}
        accounts = {}
        connecting = set()
        status = self.EDS.SourceConnectionStatus
        for source in self.registry.list_sources(self.EDS.SOURCE_EXTENSION_COLLECTION):
            extension = source.get_extension(self.EDS.SOURCE_EXTENSION_COLLECTION)
            if not self.registry.check_enabled(source) or not extension.get_calendar_enabled():
                continue
            uid = source.get_uid()
            state = source.get_connection_status()
            owns_calendar = uid in selected
            if state == status.CONNECTING:
                connecting.add(uid)
            if state == status.AWAITING_CREDENTIALS:
                word = "signin"
            elif state == status.SSL_FAILED:
                word = "offline"
                self.diagnostic("ssl_failed")
            elif state == status.CONNECTED or (state == status.CONNECTING and uid not in self.connecting):
                word = "connected"
            else:
                word = "offline"
            if owns_calendar or word == "signin":
                accounts[uid] = {
                    "provider": "google" if extension.get_backend_name() == "google" else "other",
                    "state": word,
                    "selected": owns_calendar,
                }
        self.connecting = connecting
        return accounts

    def read_source_v2(self, source, first, last, cancel, zone, display_zone):
        # EDS documents -1 as skipping the remote-connected wait. GI exposes
        # guint32, so pass its unsigned representation, not 0 (which can wait).
        client = self.client_v2(source, cancel)
        client.set_default_timezone(zone)
        start = int(datetime.combine(first, time(), display_zone).timestamp())
        end = int(datetime.combine(last, time(), display_zone).timestamp())
        iso = lambda stamp: datetime.fromtimestamp(stamp, timezone.utc).strftime("%Y%m%dT%H%M%SZ")
        query = f'(occur-in-time-range? (make-time "{iso(start)}") (make-time "{iso(end)}") {json.dumps(display_zone.key)})'
        ok, objects = client.get_object_list_sync(query, cancel)
        if not ok or len(objects) > MAX_EVENTS:
            raise ValueError("object limit or failed read")
        uids = set()
        for obj in objects:
            uid = obj.get_uid()
            if uid:
                uids.add(uid)
            else:
                self.diagnostic("occurrence_skipped")
        records = {}
        overflow = False

        def occurrence(component, begins, ends, *_args):
            nonlocal overflow
            if cancel.is_cancelled():
                return False
            try:
                record = component_record(component, begins, ends, source.get_uid(), first, last,
                                          zone, display_zone, self.ICal.PropertyStatus.CANCELLED, 2)
            except Exception:  # noqa: BLE001 - Redact malformed native occurrences.
                self.diagnostic("occurrence_skipped")
                return True
            if record:
                records[record["id"]] = record
            overflow = len(records) > MAX_EVENTS
            return not overflow

        for uid in uids:
            if cancel.is_cancelled():
                break
            client.generate_instances_for_uid_sync(uid, start, end, cancel, occurrence, None)
            if overflow or self.native_failure:
                raise ValueError("instance expansion failed")
        if self.native_failure or self.clients[source.get_uid()].dead.is_set():
            raise ValueError("client read failed")
        return records, client.is_online()

    def collect_v2(self, epoch, request, sources, cancel, accounts, background=False):
        self.watch_lost = False
        self.coverage_lost = False
        self.watch_retry = True
        events = {}
        unreadable = 0
        readable = 0
        offline = any(account["selected"] and account["state"] == "offline" for account in accounts.values())
        failure = None
        client_offline = False
        try:
            first, last = parse_request(request)
            tzid = self.GLib.TimeZone.new_local().get_identifier()
            display_zone = ZoneInfo(tzid)
            zone = self.ICal.Timezone.get_builtin_timezone(tzid)
            if zone is None:
                raise ValueError("timezone unavailable")
            for source in sources:
                if cancel.is_cancelled():
                    break
                self.native_failure = False
                try:
                    records, online = self.read_source_v2(source, first, last, cancel, zone, display_zone)
                except Exception:  # noqa: BLE001 - Isolate sources without leaking private diagnostics.
                    held = self.clients.get(source.get_uid())
                    if held and held.dead.is_set():
                        self.watch_lost = self.watch_lost or not held.invalidated.is_set()
                    if not cancel.is_cancelled() or held and held.dead.is_set():
                        self.drop_client(source.get_uid())
                    if cancel.is_cancelled():
                        break
                    unreadable += 1
                    self.diagnostic("calendar_read_failed")
                    continue
                readable += 1
                events.update(records)
                if not online:
                    client_offline = True
                    offline = True
                    account = accounts.get(self.source_collection(source))
                    if account and account["state"] != "signin":
                        account["state"] = "offline"
                if len(events) > MAX_EVENTS:
                    failure = "output_limit"
                    break
            if sources and not readable:
                failure = "calendar_read_failed"
        except Exception:  # noqa: BLE001 - Keep the protocol failure constant.
            failure = "calendar_read_failed"
        result = sorted(events.values(), key=lambda e: (not e["allDay"], e["start"], e["title"], e["id"]))
        self.GLib.idle_add(self.complete_v2, epoch, result, failure, list(accounts.values()), offline, unreadable,
                           bool(sources), request, background, client_offline, cancel.is_cancelled(), self.watch_lost,
                           self.client_generation, self.watch_retry, self.coverage_lost)

    def complete_v2(self, epoch, events, failure, accounts, offline, unreadable, has_sources,
                    request=None, background=False, client_offline=False, cancelled=False, watch_lost=False,
                    generation=None, watch_retry=True, coverage_lost=False):
        self.clear_deadline()
        self.busy = False
        if request and background and (cancelled or epoch != self.epoch):
            key = (request["first"], request["last"])
            if key not in self.buffer.chunks:
                self.buffer.attempted.discard(key)
        if coverage_lost and generation == self.source_generation and not self.closed:
            self.clear_buffer()
            if not watch_lost and (epoch != self.epoch or cancelled):
                # An ordinary read error also retires its authorizing view.
                # A replacement view suppresses initial objects, so edits during
                # that gap require a fresh foreground read, not a held chunk.
                self.invalidate_events()
                self.schedule(navigation=True)
                return False
        if watch_lost and generation == self.source_generation and not self.closed:
            # A read can retire the dead watch before its queued signal runs.
            # Its lost coverage still invalidates every chunk, even if navigation
            # cancelled/superseded that read in the meantime.
            current = epoch == self.epoch and not cancelled
            self.invalidate_events("calendar_watch_failed", retry=watch_retry)
            if not watch_retry and background:
                # One foreground pass can still show independently readable
                # calendars. A failed subscription must not loop prefetch reads.
                self.schedule(navigation=True)
                return False
            if not watch_retry and current:
                epoch = self.epoch
                if failure:
                    failure = "calendar_watch_failed"
            else:
                return False
        if epoch == self.epoch and not self.closed and not cancelled:
            request = request or self.request
            if self.account_dirty:
                accounts = list(self.account_state(self.selected_sources()).values())
                offline = client_offline or any(account["selected"] and account["state"] == "offline" for account in accounts)
                self.account_dirty = False
            payload = dict(version=2, id=request["id"], first=request["first"], last=request["last"],
                           status="ready", events=events, accounts=accounts, offline=offline, unreadable=unreadable,
                           generation=epoch)
            if background:
                payload["preload"] = True
            if len(json.dumps(payload, ensure_ascii=True, separators=(",", ":")).encode()) > MAX_BYTES:
                failure = "output_limit"
            if background and failure == "output_limit":
                # This month's size says nothing about the healthy foreground.
                # In particular, never publish/log the terminal output_limit code
                # for a speculative chunk that is not sent across the protocol.
                self.buffer.chunks.pop((request["first"], request["last"]), None)
                self.diagnostic("prefetch_limit")
                if self.pending:
                    self.schedule()
                else:
                    self.queue_prefetch()
                return False
            if failure or unreadable:
                self.cancel_replay()
                self.buffer.chunks.clear()
                self.publish("loading", "events_changed")
            elif has_sources:
                self.buffer.put((request["first"], request["last"]), events, client_offline)
            if background:
                if not failure and not unreadable and (request["first"], request["last"]) in self.buffer.chunks:
                    self.publish_preload(self.request, epoch, (request["first"], request["last"]))
                if failure or unreadable:
                    self.failure(failure or "calendar_read_failed")
                if self.pending:
                    self.schedule()
                elif not failure and not unreadable:
                    self.queue_prefetch()
                return False
            if self.refresh_invalidation:
                self.refresh_invalidation = False
                self.publish("loading", "events_changed")
            self.accounts = accounts
            self.offline = offline
            self.unreadable = unreadable
            if failure:
                if failure == "output_limit":
                    self.events = []
                    self.has_snapshot = False
                self.failure(failure)
            elif not has_sources and not accounts:
                self.events = []
                self.has_snapshot = False
                self.publish("unavailable", "no_calendars")
            else:
                self.events = events
                self.has_snapshot = True
                self.last_failure = None
                self.publish("ready")
        if self.pending:
            self.schedule()
        elif not self.closed and (epoch != self.epoch or cancelled or not failure and not unreadable):
            self.queue_prefetch()
        return False

    def complete(self, epoch, events, failure, online, has_sources):
        self.clear_deadline()
        self.busy = False
        if epoch == self.epoch and not self.closed:
            if failure:
                self.failure(failure)
            elif not has_sources:
                self.events = []
                self.has_snapshot = False
                self.publish("unavailable")
            else:
                self.events = events
                self.has_snapshot = True
                if online:
                    self.last_failure = None
                    self.publish("ready")
                else:
                    self.failure("calendar_offline")
        if self.pending:
            self.schedule()
        return False


def main():
    # Keep native stderr private too: GI tracebacks/native diagnostics may expose
    # payloads. Our dedicated diagnostic stream contains only constant codes.
    diagnostic_fd = os.dup(2)
    with os.fdopen(diagnostic_fd, "w", buffering=1) as diagnostics:

        def diagnostic(operation):
            print(json.dumps({"operation": operation}), file=diagnostics, flush=True)

        with open(os.devnull, "w") as sink:
            os.dup2(sink.fileno(), 2)
        try:
            bridge = Bridge(load_gi(), lambda text: print(text, flush=True), diagnostic)
            bridge.start()
        except BrokenPipeError:
            return 0
        except Exception:  # noqa: BLE001 - Process boundary must redact native exception text.
            diagnostic("bridge_unavailable")
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
