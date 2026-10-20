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
from zoneinfo import ZoneInfo

MAX_EVENTS = 2048
MAX_BYTES = 1024 * 1024
DEADLINE_SECONDS = 25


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
            payload.update(accounts=self.accounts, offline=self.offline, unreadable=self.unreadable)
            if reason or status in {"stale", "unavailable"}:
                payload["reason"] = reason or self.last_failure or "no_calendars"
        text = json.dumps(payload, ensure_ascii=True, separators=(",", ":"))
        if len(text) > MAX_BYTES:
            self.events = []
            self.has_snapshot = False
            self.accounts = []
            self.offline = False
            self.failure("output_limit")
            return
        self.emit(text)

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
        self.cancel.cancel()
        self.clear_deadline()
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
                self.publish("loading" if value["version"] == 2 else "unavailable")
                if self.registry is None and not self.busy:
                    self.open_registry()
                else:
                    self.schedule()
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
            for name in (
                "source-added",
                "source-removed",
                "source-changed",
                "source-enabled",
                "source-disabled",
            ):
                self.registry.connect(name, self.sources_changed)
            self.schedule()
        except Exception:  # noqa: BLE001 - GI boundary; never log private exception text.
            self.failure("registry_unavailable")

    def sources_changed(self, *_args):
        # Drop old details before reconnecting, including on account disable.
        self.epoch += 1
        self.events = []
        self.has_snapshot = False
        self.accounts = []
        self.offline = False
        self.unreadable = 0
        self.cancel.cancel()
        self.publish("loading" if self.request and self.request["version"] == 2 else "unavailable", "sources_changed")
        self.schedule()

    def refresh(self):
        if self.request:
            if self.registry is None and not self.busy:
                self.open_registry()
            else:
                self.schedule()
        return True

    def schedule(self):
        self.pending = True
        if not self.debounce:
            self.debounce = self.GLib.timeout_add(150, self.dispatch)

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

    def dispatch(self):
        self.debounce = 0
        if self.busy or not self.registry or not self.request or self.closed:
            return False
        first, last = parse_request(self.request)
        if self.request["version"] == 2 and (first.year < 1971 or last.year > 2100):
            return False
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
                self.request.copy(),
                sources,
                self.cancel,
                collections_ready,
            ),
            daemon=True,
        ).start()
        return False

    def collect(self, epoch, request, sources, cancel, collections_ready):
        if request["version"] == 2:
            self.collect_v2(epoch, request, sources, cancel, collections_ready)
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
        client = self.ECal.Client.connect_sync(source, self.ECal.ClientSourceType.EVENTS, 0xFFFFFFFF, cancel)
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
        return records, client.is_online()

    def collect_v2(self, epoch, request, sources, cancel, accounts):
        events = {}
        unreadable = 0
        readable = 0
        offline = any(account["selected"] and account["state"] == "offline" for account in accounts.values())
        failure = None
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
                    unreadable += 1
                    self.diagnostic("calendar_read_failed")
                    continue
                readable += 1
                events.update(records)
                if not online:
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
                           bool(sources))

    def complete_v2(self, epoch, events, failure, accounts, offline, unreadable, has_sources):
        self.clear_deadline()
        self.busy = False
        if epoch == self.epoch and not self.closed:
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
