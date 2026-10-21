"""Offline fixtures only. No registry, client connection, account or event writes."""

import json
import os
import sys
import threading
import unittest
from unittest.mock import Mock, patch
from datetime import date, datetime, time
from pathlib import Path
from types import SimpleNamespace
from zoneinfo import ZoneInfo

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import calendar_monitor as calendar


class ManualLoop:
    """Run one GLib callback at a time; no clock or scheduler timing assertions."""
    def __init__(self, glib):
        self.TimeZone = glib.TimeZone
        self.PRIORITY_LOW = glib.PRIORITY_LOW
        self.idles = {}
        self.priorities = {}
        self.timers = {}
        self.serial = 0

    def add(self, queue, callback, args):
        self.serial += 1
        queue[self.serial] = (callback, args)
        return self.serial

    def idle_add(self, callback, *args, priority=200):
        ident = self.add(self.idles, callback, args)
        self.priorities[ident] = priority
        return ident

    def timeout_add(self, _ms, callback):
        return self.add(self.timers, callback, ())

    timeout_add_seconds = timeout_add

    def source_remove(self, ident):
        self.idles.pop(ident, None)
        self.priorities.pop(ident, None)
        self.timers.pop(ident, None)

    def idle(self):
        ident = min(self.idles, key=lambda ident: (self.priorities[ident], ident))
        self.priorities.pop(ident)
        callback, args = self.idles.pop(ident)
        callback(*args)

    def drain(self):
        for _ in range(100):
            if not self.idles:
                return
            self.idle()
        raise AssertionError("idle loop did not quiesce")


class CalendarBufferTest(unittest.TestCase):
    def test_month_grids_are_nearest_first_civil_weekdays_and_year_bounded(self):
        for weekday in range(7):
            month = date(2026, 10, 1)
            first = month - calendar.timedelta(days=(month.weekday() - weekday) % 7)
            grids = calendar.month_grids(first)
            self.assertEqual(len(grids), 25)
            self.assertEqual(grids[0][0], first.isoformat())
            self.assertEqual((date.fromisoformat(grids[1][0]) + calendar.timedelta(days=14)).month, 11)
            self.assertEqual((date.fromisoformat(grids[2][0]) + calendar.timedelta(days=14)).month, 9)
            for begin, end in grids:
                self.assertEqual(date.fromisoformat(begin).weekday(), weekday)
                self.assertEqual((date.fromisoformat(end) - date.fromisoformat(begin)).days, 42)
        for first in (date(1971, 1, 1), date(2100, 11, 1), date(2099, 12, 28), date(2028, 2, 28)):
            grids = calendar.month_grids(first)
            self.assertTrue(grids)
            self.assertTrue(all(date.fromisoformat(a).year >= 1971 and date.fromisoformat(b).year <= 2100
                                for a, b in grids))

    def test_rolling_recenter_retains_overlap_and_evicts_only_outside_window(self):
        buffer = calendar.RangeBuffer()
        buffer.recenter(date(2026, 9, 28))
        original = buffer.ranges.copy()
        for key in original:
            self.assertTrue(buffer.put(key, [], False))
        buffer.recenter(date(2026, 10, 26))
        overlap = set(original) & set(buffer.ranges)
        self.assertEqual(len(overlap), 24)
        self.assertEqual(set(buffer.chunks), overlap)
        self.assertEqual(len(buffer.ranges), 25)
        self.assertEqual(len(set(buffer.ranges) - overlap), 1)
        buffer.recenter(date(2030, 1, 28))
        self.assertEqual(buffer.chunks, {})

    def test_chunk_count_total_event_and_serialized_byte_budgets(self):
        buffer = calendar.RangeBuffer()
        buffer.recenter(date(2026, 9, 28))
        for key in buffer.ranges[:4]:
            self.assertTrue(buffer.put(key, [{}] * calendar.MAX_EVENTS, False))
        self.assertFalse(buffer.put(buffer.ranges[4], [{}], False))
        buffer.clear()
        self.assertFalse(buffer.put(buffer.ranges[0], [{}] * (calendar.MAX_EVENTS + 1), False))
        self.assertFalse(buffer.put(buffer.ranges[0], [{"title": "x" * calendar.MAX_BYTES}], False))
        large = [{"title": "x" * 900000}]
        for key in buffer.ranges[:9]:
            self.assertTrue(buffer.put(key, large, False))
        self.assertFalse(buffer.put(buffer.ranges[9], large, False))
        self.assertLessEqual(sum(value[2] for value in buffer.chunks.values()), calendar.MAX_BUFFER_BYTES)
        self.assertFalse(buffer.put(("2020-01-01", "2020-02-12"), [], False))


class CalendarTest(unittest.TestCase):
    def test_worker_reads_synthetic_client_and_publishes_expanded_events(self):
        ECal, EDS, Gio, GLib, ICal = calendar.load_gi()
        component = ICal.Component.new_from_string(
            "BEGIN:VEVENT\r\nUID:fixture-worker\r\nSUMMARY:Synthetic worker\r\n"
            "DTSTART;TZID=America/New_York:20261001T090000\r\n"
            "DTEND;TZID=America/New_York:20261001T100000\r\n"
            "RRULE:FREQ=DAILY;COUNT=2\r\nEND:VEVENT\r\n"
        )

        class Client:
            @staticmethod
            def connect_sync(_source, _kind, wait_seconds, _cancel):
                self_test.assertEqual(wait_seconds, 2)
                connections.append(wait_seconds)
                return Client()

            def set_default_timezone(self, zone):
                self.zone = zone

            def get_object_list_sync(self, query, _cancel):
                self_test.assertEqual(query.count("("), query.count(")"))
                return True, [component]

            def generate_instances_for_uid_sync(
                self, uid, start, end, cancel, callback, data
            ):
                self_test.assertEqual(uid, "fixture-worker")
                boundary = lambda stamp: ICal.Time.new_from_timet_with_zone(
                    stamp, False, ICal.Timezone.get_utc_timezone()
                )
                ECal.recur_generate_instances_sync(
                    component,
                    boundary(start),
                    boundary(end),
                    callback,
                    data,
                    lambda tzid, *_: ICal.Timezone.get_builtin_timezone(tzid),
                    None,
                    self.zone,
                    cancel,
                )

            def is_online(self):
                return True

        self_test = self
        connections = []
        emitted, diagnostics = [], []
        api = (
            SimpleNamespace(Client=Client, ClientSourceType=ECal.ClientSourceType),
            EDS,
            Gio,
            GLib,
            ICal,
        )
        bridge = calendar.Bridge(
            api, lambda text: emitted.append(json.loads(text)), diagnostics.append
        )
        bridge.request = {
            "version": 1,
            "op": "range",
            "id": 1,
            "first": "2026-10-01",
            "last": "2026-11-12",
        }
        bridge.collect(
            0,
            bridge.request,
            [SimpleNamespace(get_uid=lambda: "fixture-source")],
            Gio.Cancellable(),
            True,
        )
        context = GLib.MainContext.default()
        while context.pending():
            context.iteration(False)
        self.assertEqual(diagnostics, [])
        self.assertEqual(emitted[-1]["status"], "ready")
        self.assertEqual(len(emitted[-1]["events"]), 2)
        bridge.collect(0, bridge.request, [SimpleNamespace(get_uid=lambda: "fixture-source")],
                       Gio.Cancellable(), True)
        while context.pending():
            context.iteration(False)
        self.assertEqual(connections, [2, 2])
        self.assertEqual(bridge.clients, {})

    def test_protocol_rejects_actions_and_unbounded_ranges(self):
        request = {
            "version": 1,
            "op": "range",
            "id": 1,
            "first": "2026-10-01",
            "last": "2026-11-12",
        }
        self.assertEqual(
            calendar.parse_request(request), (date(2026, 10, 1), date(2026, 11, 12))
        )
        for change in (
            {"op": "create"},
            {"last": "2027-11-12"},
            {"id": True},
            {"first": "20261001"},
            {"title": "not allowed"},
        ):
            with (
                self.subTest(change=change),
                self.assertRaises((ValueError, TypeError)),
            ):
                calendar.parse_request(request | change)

    def test_all_day_exclusive_end_and_clipped_multiday(self):
        record = calendar.event_record(
            "source",
            "uid",
            "",
            "Fixture",
            date(2026, 9, 29),
            date(2026, 10, 3),
            True,
            date(2026, 10, 1),
            date(2026, 11, 12),
        )
        self.assertEqual(
            (record["first"], record["last"]), ("2026-10-01", "2026-10-03")
        )
        self.assertIsNone(
            calendar.event_record(
                "source",
                "uid",
                "",
                "Fixture",
                date(2026, 9, 29),
                date(2026, 10, 1),
                True,
                date(2026, 10, 1),
                date(2026, 11, 12),
            )
        )

    def test_midnight_and_fall_back_use_instants(self):
        zone = ZoneInfo("America/New_York")
        begin = datetime(2026, 11, 1, 1, 45, tzinfo=zone, fold=0)
        end = datetime(2026, 11, 1, 1, 15, tzinfo=zone, fold=1)
        record = calendar.event_record(
            "s",
            "u",
            "",
            "Fixture",
            begin,
            end,
            False,
            date(2026, 10, 1),
            date(2026, 11, 12),
        )
        self.assertEqual(record["end"] - record["start"], 30 * 60 * 1000)
        midnight = datetime(2026, 11, 2, tzinfo=zone)
        record = calendar.event_record(
            "s",
            "u",
            "",
            "Fixture",
            begin,
            midnight,
            False,
            date(2026, 10, 1),
            date(2026, 11, 12),
        )
        self.assertEqual(record["last"], "2026-11-02")

    def test_identity_and_plain_bounded_text(self):
        args = (
            "uid",
            "occurrence",
            "<b>Fixture</b>\n\x00\u202e" + "x" * 1000,
            date(2026, 10, 1),
            date(2026, 10, 2),
            True,
            date(2026, 10, 1),
            date(2026, 11, 12),
        )
        record = calendar.event_record("s1", *args)
        self.assertLessEqual(len(record["title"]), 160)
        self.assertNotIn("\u202e", record["title"])
        self.assertNotEqual(record["id"], calendar.event_record("s2", *args)["id"])
        self.assertEqual(record, json.loads(json.dumps(record)))

    def expand(self, body, first, last):
        ECal, _EDS, Gio, _GLib, ICal = calendar.load_gi()
        zone = ICal.Timezone.get_builtin_timezone("America/New_York")
        display = ZoneInfo("America/New_York")
        component = ICal.Component.new_from_string(
            "BEGIN:VEVENT\r\nUID:fixture\r\nSUMMARY:Fixture\r\n"
            + body
            + "\r\nEND:VEVENT\r\n"
        )
        boundary = lambda day: ICal.Time.new_from_timet_with_zone(
            int(datetime.combine(day, time(), display).timestamp()),
            False,
            ICal.Timezone.get_utc_timezone(),
        )
        records, errors = [], []

        def occurrence(comp, begins, ends, *_args):
            try:
                record = calendar.component_record(
                    comp,
                    begins,
                    ends,
                    "fixture-source",
                    first,
                    last,
                    zone,
                    display,
                    ICal.PropertyStatus.CANCELLED,
                )
                if record:
                    records.append(record)
                return True
            except Exception as error:  # noqa: BLE001 - Surface callback errors in the test thread.
                errors.append(error)
                return False

        self.assertTrue(
            ECal.recur_generate_instances_sync(
                component,
                boundary(first),
                boundary(last),
                occurrence,
                None,
                lambda tzid, *_: ICal.Timezone.get_builtin_timezone(tzid),
                None,
                zone,
                Gio.Cancellable(),
            )
        )
        self.assertEqual(errors, [])
        return records

    def test_ecal_recurrence_exclusion_and_dst(self):
        events = self.expand(
            "DTSTART;TZID=America/New_York:20260307T090000\r\n"
            "DTEND;TZID=America/New_York:20260307T100000\r\n"
            "RRULE:FREQ=DAILY;COUNT=4\r\n"
            "EXDATE;TZID=America/New_York:20260309T090000",
            date(2026, 3, 1),
            date(2026, 4, 12),
        )
        self.assertEqual(len(events), 3)
        self.assertEqual(
            [e["first"] for e in events], ["2026-03-07", "2026-03-08", "2026-03-10"]
        )
        self.assertEqual(events[1]["start"] - events[0]["start"], 23 * 3600 * 1000)
        self.assertEqual(len({e["id"] for e in events}), 3)

    def test_ecal_all_day_and_cancelled(self):
        body = "DTSTART;VALUE=DATE:20261001\r\nDTEND;VALUE=DATE:20261003"
        events = self.expand(body, date(2026, 10, 1), date(2026, 11, 12))
        self.assertEqual(len(events), 1)
        self.assertTrue(events[0]["allDay"])
        self.assertEqual(events[0]["last"], "2026-10-03")
        self.assertEqual(
            self.expand(
                body + "\r\nSTATUS:CANCELLED", date(2026, 10, 1), date(2026, 11, 12)
            ),
            [],
        )

    def test_failure_retains_snapshot_but_source_change_clears_and_rejects_old_completion(
        self,
    ):
        emitted, diagnostics = [], []
        bridge = calendar.Bridge(
            calendar.load_gi(),
            lambda text: emitted.append(json.loads(text)),
            diagnostics.append,
        )
        bridge.request = {
            "version": 1,
            "op": "range",
            "id": 7,
            "first": "2026-10-01",
            "last": "2026-11-12",
        }
        bridge.events = [{"title": "Synthetic private fixture"}]
        bridge.has_snapshot = True
        bridge.failure("calendar_read_failed")
        self.assertEqual(emitted[-1]["status"], "stale")
        self.assertEqual(len(emitted[-1]["events"]), 1)
        bridge.failure("calendar_read_failed")
        self.assertEqual(diagnostics, ["calendar_read_failed"])
        bridge.schedule = lambda **_kwargs: None
        bridge.sources_changed()
        self.assertTrue(bridge.cancel.is_cancelled())
        self.assertEqual(emitted[-1]["events"], [])
        count = len(emitted)
        bridge.complete(0, [{"title": "Old completion"}], None, True, True)
        self.assertEqual(len(emitted), count)
        self.assertEqual(bridge.events, [])


class CalendarV2Test(unittest.TestCase):
    def source(self, uid="private-calendar", *, parent=None, collection=False,
               selected=True, state=None, backend="google", online=True,
               failure=None, objects=None):
        extension = SimpleNamespace(
            get_selected=lambda: selected,
            get_calendar_enabled=lambda: True,
            get_backend_name=lambda: backend,
        )
        handlers = {}

        def connect_after(name, callback):
            ident = max(handlers, default=0) + 1
            handlers[ident] = (name, callback)
            return ident

        return SimpleNamespace(
            get_uid=lambda: uid, get_parent=lambda: parent,
            has_extension=lambda name: collection and name == "Collection",
            get_extension=lambda _name: extension,
            get_connection_status=lambda: state,
            online=online, failure=failure, objects=objects or [],
            connect_after=connect_after, disconnect=lambda ident: handlers.pop(ident), handlers=handlers,
        )

    def component(self, uid="fixture", title="Synthetic event", start="20261001", end="20261002"):
        _, _, _, _, ICal = calendar.load_gi()
        return ICal.Component.new_from_string(
            f"BEGIN:VEVENT\r\nUID:{uid}\r\nSUMMARY:{title}\r\n"
            f"DTSTART;VALUE=DATE:{start}\r\nDTEND;VALUE=DATE:{end}\r\nEND:VEVENT\r\n"
        )

    def bridge(self, sources=(), collections=()):
        ECal, EDS, Gio, GLib, ICal = calendar.load_gi()
        self_test = self

        class View:
            def __init__(self, source):
                self.source = source
                self.handlers = {}
                self.flags = ECal.ClientViewFlags.NOTIFY_INITIAL
                self.started = False

            def connect_after(self, name, callback):
                handler = len(self.handlers) + 1
                self.handlers[handler] = (name, callback)
                return handler

            def disconnect(self, handler):
                del self.handlers[handler]

            def emit(self, name, payload=None):
                for watched, callback in list(self.handlers.values()):
                    if name == watched:
                        callback(self, payload)

            def set_flags(self, flags):
                if self.source.failure == "view-flags":
                    raise ValueError("private view flags detail")
                self.flags = flags

            def start(self):
                if self.source.failure == "view-start":
                    raise ValueError("private view start detail")
                self.started = True
                if self.source.failure == "view-pending":
                    self.source.view_started.set()
                    return
                if self.flags & ECal.ClientViewFlags.NOTIFY_INITIAL:
                    self.emit("objects-added", self.source.objects)
                self.emit("complete")

            def stop(self):
                self.started = False
                if self.source.failure == "view-stop":
                    raise ValueError("private view stop detail")

        class Client:
            @staticmethod
            def connect_sync(source, _kind, wait_seconds, _cancel):
                self_test.assertEqual(wait_seconds, 0xFFFFFFFF)
                if source.failure == "connect":
                    raise ValueError("private connection detail")
                client = Client()
                client.source = source
                source.connections = getattr(source, "connections", []) + [client]
                client.handlers = {}
                return client

            def connect_after(self, name, callback):
                self_test.assertIn(name, ("backend-died", "notify::online"))
                handler = len(self.handlers) + 1
                self.handlers[handler] = callback
                return handler

            def disconnect(self, handler):
                del self.handlers[handler]

            def get_view_sync(self, query, _cancel):
                self_test.assertEqual(query, "#t")
                if self.source.failure == "view":
                    raise ValueError("private view detail")
                self.view = View(self.source)
                return True, self.view

            def set_default_timezone(self, _zone):
                pass

            def get_object_list_sync(self, _query, _cancel):
                self.source.queries = getattr(self.source, "queries", 0) + 1
                if self.source.failure == "read":
                    raise ValueError("private read detail")
                self.objects_by_uid = {}
                for component in self.source.objects:
                    self.objects_by_uid.setdefault(component.get_uid(), []).append(component)
                return True, self.source.objects

            def generate_instances_for_uid_sync(self, uid, _first, _last, _cancel, callback, _data):
                for component in self.objects_by_uid.get(uid, []):
                    callback(component, component.get_dtstart(), component.get_dtend())

            def is_online(self):
                return self.source.online

        emitted, diagnostics = [], []
        api = (SimpleNamespace(Client=Client, ClientSourceType=ECal.ClientSourceType,
                               ClientViewFlags=ECal.ClientViewFlags), EDS, Gio, GLib, ICal)
        bridge = calendar.Bridge(api, emitted.append, diagnostics.append)
        members = {source.get_uid(): source for source in [*sources, *collections]}
        bridge.registry = SimpleNamespace(
            list_sources=lambda extension: [*sources, *collections] if extension is None else
                collections if extension == EDS.SOURCE_EXTENSION_COLLECTION else sources,
            ref_source=members.get, check_enabled=lambda _source: True,
        )
        bridge.request = {"version": 2, "op": "range", "id": 1,
                          "first": "2026-10-01", "last": "2026-11-12"}
        bridge.schedule = lambda **_kwargs: None
        bridge.queue_prefetch = lambda: None
        return bridge, emitted, diagnostics

    def collect(self, bridge, sources):
        bridge.collect(bridge.epoch, bridge.request, sources, bridge.cancel, bridge.account_state(sources))
        context = bridge.GLib.MainContext.default()
        while context.pending():
            context.iteration(False)

    def feed(self, bridge, request):
        reader, writer = os.pipe()
        try:
            os.write(writer, json.dumps(request).encode() + b"\n")
            return bridge.read_input(reader, 0)
        finally:
            os.close(reader)
            os.close(writer)

    def buffered_bridge(self, sources, collections=()):
        bridge, emitted, diagnostics = self.bridge(sources, collections)
        loop = ManualLoop(bridge.GLib)
        bridge.GLib = loop
        bridge.watch_source_status()
        bridge.buffer.recenter(date.fromisoformat(bridge.request["first"]))
        bridge.schedule = calendar.Bridge.schedule.__get__(bridge)
        bridge.queue_prefetch = calendar.Bridge.queue_prefetch.__get__(bridge)
        jobs = []

        class Worker:
            def __init__(self, *, target, args, daemon):
                self_test.assertTrue(daemon)
                self.job = (target, args)

            def start(self):
                jobs.append(self.job)

        self_test = self
        workers = patch.object(calendar.threading, "Thread", Worker)
        workers.start()
        self.addCleanup(workers.stop)
        self.addCleanup(bridge.stop)
        return bridge, emitted, diagnostics, loop, jobs

    def finish_job(self, loop, jobs):
        target, args = jobs.pop(0)
        target(*args)
        loop.drain()

    def test_installed_gi_signal_bindings_and_view_api_without_opening_accounts(self):
        ECal, _, _, _, _ = calendar.load_gi()
        from gi.repository import GObject

        self.assertIs(ECal.Client.connect_after, GObject.Object.connect_after)
        self.assertIs(ECal.ClientView.connect_after, GObject.Object.connect_after)
        self.assertIsNot(ECal.Client.connect, GObject.Object.connect)
        self.assertIn("out_view", ECal.Client.get_view_sync.__doc__)
        for name in ("set_flags", "start", "stop"):
            self.assertTrue(callable(getattr(ECal.ClientView, name)))
        self.assertEqual(int(ECal.ClientViewFlags.NONE), 0)
        self.assertTrue({"objects-added", "objects-modified", "objects-removed", "complete"}
                        <= {signal.get_name() for signal in ECal.ClientView.__info__.get_signals()})

    def test_initial_view_completion_precedes_read_and_cancel_or_error_releases_setup(self):
        for completion in ("ready", "cancel", "error"):
            with self.subTest(completion=completion):
                source = self.source(failure="view-pending", objects=[self.component()])
                source.view_started = threading.Event()
                bridge, emitted, diagnostics = self.bridge([source])
                thread = threading.Thread(target=bridge.collect, args=(
                    bridge.epoch, bridge.request.copy(), [source], bridge.cancel, {}))
                thread.start()
                try:
                    self.assertTrue(source.view_started.wait(2))
                    self.assertEqual(getattr(source, "queries", 0), 0)
                    self.assertEqual(emitted, [])
                    client = source.connections[0]
                    client.handlers[2]()  # Initial online notify must not cancel setup.
                    self.assertEqual(bridge.epoch, 0)
                    if completion == "cancel":
                        bridge.cancel.cancel()
                    else:
                        client.view.emit("complete", ValueError("private init failure") if completion == "error" else None)
                finally:
                    if not source.view_started.is_set():
                        bridge.cancel.cancel()
                    thread.join(2)
                self.assertFalse(thread.is_alive())
                context = bridge.GLib.MainContext.default()
                while context.pending():
                    context.iteration(False)
                if completion == "ready":
                    self.assertEqual(source.queries, 1)
                    self.assertEqual(json.loads(emitted[-1])["status"], "ready")
                else:
                    self.assertEqual(getattr(source, "queries", 0), 0)
                    self.assertEqual(bridge.clients, {})
                    self.assertEqual(client.handlers, {})
                    self.assertEqual(client.view.handlers, {})
                    if completion == "error":
                        self.assertEqual(json.loads(emitted[-1])["reason"], "calendar_watch_failed")
                        self.assertIn("calendar_watch_failed", diagnostics)
                    else:
                        self.assertEqual(emitted, [])
                        self.assertEqual(diagnostics, [])
                bridge.stop()

    def test_buffer_prefetches_publish_bounded_correlated_chunks_without_replacing_foreground(self):
        source = self.source(objects=[self.component()])
        bridge, emitted, _, loop, jobs = self.buffered_bridge([source])
        bridge.schedule(navigation=True)
        self.assertEqual(jobs[0][1][1], bridge.request)
        self.assertEqual(emitted, [])
        self.finish_job(loop, jobs)
        self.assertEqual(json.loads(emitted[-1])["status"], "ready")
        self.assertEqual(jobs[0][1][1]["first"], bridge.buffer.ranges[1][0])
        self.finish_job(loop, jobs)
        self.assertEqual(jobs[0][1][1]["first"], bridge.buffer.ranges[2][0])
        while jobs:
            self.finish_job(loop, jobs)
        self.assertEqual(len(bridge.buffer.chunks), 25)
        self.assertEqual(source.queries, 25)
        self.assertEqual(len(emitted), 25)
        foreground, *preloads = map(json.loads, emitted)
        self.assertNotIn("preload", foreground)
        self.assertEqual(foreground["generation"], bridge.epoch)
        self.assertEqual({(value["first"], value["last"]) for value in preloads},
                         set(bridge.buffer.ranges[1:]))
        for value in preloads:
            self.assertTrue(value["preload"])
            self.assertEqual((value["id"], value["generation"], value["status"], value["unreadable"]),
                             (bridge.request["id"], bridge.epoch, "ready", 0))
        self.assertEqual(bridge.events, foreground["events"])
        self.assertEqual((bridge.request["first"], bridge.request["last"]),
                         (foreground["first"], foreground["last"]))
        self.assertEqual(len(source.connections), 1)

    def test_buffer_hit_publishes_immediately_without_query_and_uses_current_account_facts(self):
        _, EDS, _, _, _ = calendar.load_gi()
        account = self.source("account", collection=True, state=EDS.SourceConnectionStatus.CONNECTED)
        source = self.source(parent="account", objects=[self.component()])
        bridge, emitted, _, loop, jobs = self.buffered_bridge([source], [account])
        bridge.schedule(navigation=True)
        self.finish_job(loop, jobs)
        self.finish_job(loop, jobs)
        first, last = bridge.buffer.ranges[1]
        count = source.queries
        account.get_connection_status = lambda: EDS.SourceConnectionStatus.AWAITING_CREDENTIALS
        self.assertTrue(self.feed(bridge, bridge.request | {"id": 2, "first": first, "last": last}))
        self.assertEqual(source.queries, count)
        value = json.loads(emitted[-1])
        self.assertEqual((value["id"], value["status"]), (2, "ready"))
        self.assertEqual(value["accounts"], [{"provider": "google", "state": "signin", "selected": True}])
        self.assertTrue(bridge.cancel.is_cancelled())  # The old prefetch yields.
        publications = len(emitted)
        self.finish_job(loop, jobs)
        replays = [json.loads(text) for text in emitted[publications:]]
        self.assertEqual(len(replays), 1)
        self.assertTrue(all(value["preload"] and value["id"] == 2
                            and value["generation"] == bridge.epoch for value in replays))
        self.assertEqual(len(source.connections), 1)

    def test_uncached_foreground_preempts_prefetch_and_drops_superseded_result(self):
        source = self.source(objects=[self.component()])
        bridge, emitted, _, loop, jobs = self.buffered_bridge([source])
        bridge.schedule(navigation=True)
        self.finish_job(loop, jobs)
        abandoned = jobs[0][1][1]
        request = bridge.request | {"id": 2, "first": "2027-01-07", "last": "2027-02-18"}
        self.assertTrue(self.feed(bridge, request))
        self.assertEqual(json.loads(emitted[-1])["status"], "loading")
        count = len(emitted)
        self.finish_job(loop, jobs)
        self.assertEqual(len(emitted), count)
        self.assertEqual(jobs[0][1][1], request)
        self.assertFalse(jobs[0][1][-1])
        self.assertNotIn((abandoned["first"], abandoned["last"]), bridge.buffer.chunks)
        self.finish_job(loop, jobs)
        self.assertEqual(json.loads(emitted[-1])["id"], 2)

    def test_navigation_replays_already_emitted_chunks_under_new_request_without_queries(self):
        source = self.source(objects=[self.component()])
        bridge, emitted, _, loop, jobs = self.buffered_bridge([source])
        bridge.schedule(navigation=True)
        for _ in range(3):
            self.finish_job(loop, jobs)
        held_keys = set(bridge.buffer.chunks)
        first, last = bridge.buffer.ranges[1]
        next_request = bridge.request | {"id": 2, "first": first, "last": last}
        queries = source.queries
        self.assertTrue(self.feed(bridge, next_request))
        foreground = json.loads(emitted[-1])
        self.assertEqual((foreground["id"], foreground["status"]), (2, "ready"))
        before = len(emitted)
        replayed = []
        while loop.idles:
            # Each idle emits at most one bounded chunk, never a synchronous
            # 25-chunk burst in the navigation/input callback.
            count = len(emitted)
            loop.idle()
            self.assertLessEqual(len(emitted) - count, 1)
            replayed.extend(json.loads(text) for text in emitted[count:])
        self.assertEqual(len(emitted) - before, len(held_keys) - 1)
        self.assertEqual({(value["first"], value["last"]) for value in replayed},
                         held_keys - {(first, last)})
        for value in replayed:
            self.assertEqual(set(value), {"version", "id", "first", "last", "status", "events",
                                         "accounts", "offline", "unreadable", "generation", "preload"})
            self.assertEqual((value["id"], value["generation"], value["status"], value["preload"]),
                             (2, bridge.epoch, "ready", True))
            self.assertLessEqual(len(json.dumps(value, ensure_ascii=True).encode()), calendar.MAX_BYTES)
        self.assertEqual(source.queries, queries)
        self.assertEqual(bridge.events, foreground["events"])
        self.assertEqual(bridge.request, next_request)
        future = replayed[0]
        self.assertTrue(self.feed(bridge, next_request | {
            "id": 3, "first": future["first"], "last": future["last"]}))
        self.assertEqual(json.loads(emitted[-1])["status"], "ready")
        self.assertEqual(source.queries, queries, "Future visit must not reread a held chunk")

    def test_installed_glib_low_priority_replay_callback_binding_without_opening_accounts(self):
        bridge, emitted, _ = self.bridge([])
        self.addCleanup(bridge.stop)
        bridge.buffer.recenter(date.fromisoformat(bridge.request["first"]))
        for key in bridge.buffer.ranges[:2]:
            self.assertTrue(bridge.buffer.put(key, [], False))
        bridge.has_snapshot = True
        bridge.publish("ready")
        self.assertEqual(len(emitted), 1)
        context = bridge.GLib.MainContext.default()
        while context.pending():
            context.iteration(False)
        self.assertEqual(len(emitted), 2)
        replay = json.loads(emitted[-1])
        self.assertTrue(replay["preload"])
        self.assertEqual((replay["id"], replay["generation"]), (bridge.request["id"], bridge.epoch))
        self.assertEqual((replay["first"], replay["last"]), bridge.buffer.ranges[1])

    def test_replay_is_low_priority_and_cancelled_by_navigation_invalidation_refresh_and_stop(self):
        for action in ("navigation", "sources", "events", "refresh", "stop"):
            with self.subTest(action=action):
                source = self.source(objects=[self.component()])
                bridge, emitted, _, loop, jobs = self.buffered_bridge([source])
                bridge.schedule(navigation=True)
                for _ in range(2):
                    self.finish_job(loop, jobs)
                original = bridge.request.copy()
                first, last = bridge.buffer.ranges[1]
                self.assertTrue(self.feed(bridge, original | {"id": 2, "first": first, "last": last}))
                owner, idle = bridge.replay_owner, bridge.replay_idle
                self.assertIsNotNone(owner)
                self.assertEqual(loop.priorities[idle], loop.PRIORITY_LOW)
                if action == "navigation":
                    self.assertTrue(self.feed(bridge, original | {"id": 3}))
                elif action == "sources":
                    bridge.sources_changed()
                elif action == "events":
                    bridge.invalidate_events()
                elif action == "refresh":
                    bridge.refresh()
                else:
                    bridge.stop()
                self.assertNotIn(idle, loop.idles)
                replacement = bridge.replay_owner
                before = len(emitted)
                bridge.replay_held(owner)  # A retired callback cannot touch its replacement.
                self.assertEqual(len(emitted), before)
                self.assertIs(bridge.replay_owner, replacement)
                if action != "navigation":
                    self.assertIsNone(replacement)
                    self.assertEqual(bridge.replay_keys, [])

    def test_replay_rechecks_chunk_membership_current_accounts_and_payload_byte_limit(self):
        _, EDS, _, _, _ = calendar.load_gi()
        account = self.source("account", collection=True, state=EDS.SourceConnectionStatus.CONNECTED)
        source = self.source(parent="account", objects=[self.component()])
        bridge, emitted, diagnostics, loop, jobs = self.buffered_bridge([source], [account])
        bridge.schedule(navigation=True)
        for _ in range(3):
            self.finish_job(loop, jobs)
        first, last = bridge.buffer.ranges[1]
        self.assertTrue(self.feed(bridge, bridge.request | {"id": 2, "first": first, "last": last}))
        foreground_events = bridge.events.copy()
        evicted = bridge.replay_keys[0]
        del bridge.buffer.chunks[evicted]
        account.get_connection_status = lambda: EDS.SourceConnectionStatus.AWAITING_CREDENTIALS
        before = len(emitted)
        loop.drain()
        replays = [json.loads(text) for text in emitted[before:]]
        self.assertEqual(len(replays), 1)
        self.assertNotEqual((replays[0]["first"], replays[0]["last"]), evicted)
        self.assertEqual(replays[0]["accounts"], [{"provider": "google", "state": "signin", "selected": True}])
        before = len(emitted)
        with patch.object(calendar, "MAX_BYTES", 1):
            self.assertFalse(bridge.publish_preload(bridge.request, bridge.epoch, (first, last)))
        self.assertEqual(len(emitted), before)
        self.assertEqual(diagnostics[-1], "prefetch_limit")
        self.assertEqual(bridge.events, foreground_events)
        self.assertTrue(bridge.has_snapshot)
        self.assertIn((first, last), bridge.buffer.chunks)

    def test_prefetched_aggregate_overflow_from_valid_sources_preserves_healthy_foreground(self):
        sources = [self.source(name, objects=[self.component(name + "-current", "Current")]
                              + [self.component(f"{name}-{n}", name, start="20261120", end="20261121")
                                 for n in range(calendar.MAX_EVENTS // 2 + 1)])
                   for name in ("source-a", "source-b")]
        bridge, emitted, diagnostics, loop, jobs = self.buffered_bridge(sources)
        bridge.schedule(navigation=True)
        self.finish_job(loop, jobs)
        current_key = (bridge.request["first"], bridge.request["last"])
        current_events = bridge.events.copy()
        self.assertEqual(len(current_events), 2)
        before = len(emitted)
        target, args = jobs.pop(0)
        prefetched_key = (args[1]["first"], args[1]["last"])
        target(*args)
        completion = next(args for callback, args in loop.idles.values()
                          if callback.__name__ == "complete_v2")
        self.assertEqual(completion[2], "output_limit")
        self.assertEqual(completion[5], 0)  # Neither source exceeded its own limit.
        for source in sources:
            self.assertEqual(sum(event["title"] == source.get_uid() for event in completion[1]),
                             calendar.MAX_EVENTS // 2 + 1)
        loop.drain()
        self.assertEqual(len(emitted), before)
        self.assertEqual(bridge.events, current_events)
        self.assertTrue(bridge.has_snapshot)
        self.assertIn(current_key, bridge.buffer.chunks)
        self.assertNotIn(prefetched_key, bridge.buffer.chunks)
        self.assertIn("prefetch_limit", diagnostics)
        self.assertNotIn("output_limit", diagnostics)

    def test_superseded_ordinary_read_failure_invalidates_buffer_before_replacement_view_covers_gap_edit(self):
        source = self.source(objects=[self.component(title="Before gap")])
        bridge, emitted, diagnostics, loop, jobs = self.buffered_bridge([source])
        bridge.schedule(navigation=True)
        self.finish_job(loop, jobs)
        old = bridge.clients[source.get_uid()]
        source.failure = "read"
        target, args = jobs.pop(0)
        target(*args)  # Retire the watch, but do not run its queued completion yet.
        self.assertFalse(old.active.is_set())
        self.assertEqual(old.handlers, [])
        self.assertTrue(self.feed(bridge, bridge.request | {"id": 2}))
        self.assertEqual(json.loads(emitted[-1])["status"], "ready")
        source.failure = None
        source.objects = [self.component(title="Gap edit", start="20261005", end="20261006")]
        loop.drain()
        self.assertEqual(bridge.buffer.chunks, {})
        self.assertEqual(bridge.events, [])
        self.assertEqual(json.loads(emitted[-1])["reason"], "events_changed")
        self.assertEqual(len(jobs), 1)
        self.assertFalse(jobs[0][1][-1])  # Replace coverage and re-read the current foreground.
        self.finish_job(loop, jobs)
        self.assertEqual(len(source.connections), 2)
        self.assertEqual(int(source.connections[-1].view.flags), 0)
        value = json.loads(emitted[-1])
        self.assertEqual((value["id"], value["status"]), (2, "ready"))
        self.assertEqual([event["title"] for event in value["events"]], ["Gap edit"])
        self.assertIn("calendar_read_failed", diagnostics)

    def test_view_initial_population_is_suppressed_and_event_changes_clear_buffer_without_reconnect(self):
        for signal in ("objects-added", "objects-modified", "objects-removed"):
            with self.subTest(signal=signal):
                source = self.source(objects=[self.component()])
                bridge, emitted, _, loop, jobs = self.buffered_bridge([source])
                bridge.schedule(navigation=True)
                self.finish_job(loop, jobs)
                client = source.connections[0]
                self.assertEqual(int(client.view.flags), 0)
                self.assertEqual(bridge.epoch, 0)
                self.assertTrue(bridge.buffer.chunks)
                client.view.emit(signal, ["private payload ignored"])
                loop.drain()
                self.assertEqual(bridge.buffer.chunks, {})
                self.assertEqual(bridge.events, [])
                self.assertEqual(json.loads(emitted[-1])["reason"], "events_changed")
                self.assertTrue(bridge.cancel.is_cancelled())
                self.finish_job(loop, jobs)
                # Finish the source/event burst debounce, not a deadline timer.
                callback, args = loop.timers.pop(bridge.debounce)
                callback(*args)
                self.finish_job(loop, jobs)
                self.assertEqual(len(source.connections), 1)
                bridge.stop()

    def test_source_change_and_old_watch_callbacks_cannot_repopulate_or_invalidate_replacements(self):
        source = self.source(objects=[self.component()])
        bridge, emitted, _, loop, jobs = self.buffered_bridge([source])
        bridge.schedule(navigation=True)
        self.finish_job(loop, jobs)
        old = bridge.clients[source.get_uid()]
        bridge.sources_changed()
        self.assertEqual(bridge.buffer.chunks, {})
        self.finish_job(loop, jobs)
        self.assertFalse(old.active.is_set())
        self.assertEqual(old.handlers, [])
        self.assertIsNone(old.view)
        callback, args = loop.timers.pop(bridge.debounce)
        callback(*args)
        self.finish_job(loop, jobs)
        self.assertEqual(len(source.connections), 2)
        epoch = bridge.epoch
        count = len(emitted)
        bridge.watch_notice(old, "changed")
        loop.drain()
        self.assertEqual(bridge.epoch, epoch)
        self.assertEqual(len(emitted), count)

    def test_account_connection_status_notification_invalidates_buffer_but_retains_clients(self):
        _, EDS, _, _, _ = calendar.load_gi()
        account = self.source("account", collection=True, state=EDS.SourceConnectionStatus.CONNECTED)
        source = self.source(parent="account")
        bridge, emitted, _, loop, jobs = self.buffered_bridge([source], [account])
        bridge.schedule(navigation=True)
        self.finish_job(loop, jobs)
        account.get_connection_status = lambda: EDS.SourceConnectionStatus.AWAITING_CREDENTIALS
        for name, callback in list(account.handlers.values()):
            self.assertEqual(name, "notify::connection-status")
            callback(account, None)
        self.assertEqual(bridge.buffer.chunks, {})
        self.assertEqual(json.loads(emitted[-1])["reason"], "events_changed")
        self.finish_job(loop, jobs)
        callback, args = loop.timers.pop(bridge.debounce)
        callback(*args)
        self.finish_job(loop, jobs)
        self.assertEqual(len(source.connections), 1)
        self.assertEqual(json.loads(emitted[-1])["accounts"][0]["state"], "signin")

    def test_initial_account_status_change_does_not_cancel_setup_or_replay_dispatch_account_facts(self):
        _, EDS, _, _, _ = calendar.load_gi()
        account = self.source("account", collection=True, state=EDS.SourceConnectionStatus.AWAITING_CREDENTIALS)
        source = self.source(parent="account")
        bridge, emitted, _ = self.bridge([source], [account])
        bridge.account_status_changed()
        self.assertFalse(bridge.cancel.is_cancelled())
        self.assertEqual(bridge.epoch, 0)
        bridge.collect(bridge.epoch, bridge.request, [source], bridge.cancel,
                       {"account": {"provider": "google", "state": "connected", "selected": True}})
        context = bridge.GLib.MainContext.default()
        while context.pending():
            context.iteration(False)
        self.assertEqual(json.loads(emitted[-1])["accounts"],
                         [{"provider": "google", "state": "signin", "selected": True}])
        bridge.stop()

    def test_live_client_online_change_invalidates_cached_offline_fact_without_reconnect(self):
        source = self.source()
        bridge, emitted, _, loop, jobs = self.buffered_bridge([source])
        bridge.schedule(navigation=True)
        self.finish_job(loop, jobs)
        source.online = False
        source.connections[0].handlers[2]()
        loop.drain()
        self.assertEqual(bridge.buffer.chunks, {})
        self.assertEqual(json.loads(emitted[-1])["reason"], "events_changed")
        self.finish_job(loop, jobs)
        callback, args = loop.timers.pop(bridge.debounce)
        callback(*args)
        self.finish_job(loop, jobs)
        self.assertTrue(json.loads(emitted[-1])["offline"])
        self.assertEqual(len(source.connections), 1)

    def test_dead_watch_retired_by_superseded_read_still_invalidates_new_foreground_cache_hit(self):
        source = self.source(objects=[self.component()])
        bridge, emitted, _, loop, jobs = self.buffered_bridge([source])
        bridge.schedule(navigation=True)
        self.finish_job(loop, jobs)
        client = source.connections[0]
        read = client.get_object_list_sync

        def dying_read(*args):
            client.handlers[1]()
            # Navigation wins while the old prefetch is finishing. It can serve
            # the held grid, but lost watch coverage must subsequently clear it.
            self.assertTrue(self.feed(bridge, bridge.request | {"id": 2}))
            self.assertEqual(json.loads(emitted[-1])["status"], "ready")
            return read(*args)

        client.get_object_list_sync = dying_read
        self.finish_job(loop, jobs)
        self.assertEqual(json.loads(emitted[-1])["id"], 2)
        self.assertEqual(json.loads(emitted[-1])["reason"], "calendar_watch_failed")
        self.assertEqual(json.loads(emitted[-1])["events"], [])
        self.assertEqual(bridge.buffer.chunks, {})
        self.assertEqual(client.handlers, {})

    def test_buffered_timed_event_across_dst_retains_local_civil_range_and_elapsed_duration(self):
        _, _, _, _, ICal = calendar.load_gi()
        component = ICal.Component.new_from_string(
            "BEGIN:VEVENT\r\nUID:dst\r\nSUMMARY:Synthetic DST\r\n"
            "DTSTART;TZID=America/New_York:20260307T090000\r\n"
            "DTEND;TZID=America/New_York:20260310T090000\r\nEND:VEVENT\r\n")
        source = self.source(objects=[component])
        bridge, _, _, loop, jobs = self.buffered_bridge([source])
        loop.TimeZone = SimpleNamespace(new_local=lambda: SimpleNamespace(get_identifier=lambda: "America/New_York"))
        bridge.request.update(first="2026-02-23", last="2026-04-06")
        bridge.buffer.recenter(date(2026, 2, 23))
        bridge.schedule(navigation=True)
        self.finish_job(loop, jobs)
        event = bridge.buffer.chunks[("2026-02-23", "2026-04-06")][0][0]
        self.assertEqual(event["end"] - event["start"], 71 * 3600 * 1000)
        self.assertEqual((event["first"], event["last"]), ("2026-03-07", "2026-03-11"))

    def test_view_failure_and_backend_death_clear_details_and_surface_fixed_failure(self):
        for signal in ("complete", "backend-died"):
            with self.subTest(signal=signal):
                source = self.source(objects=[self.component()])
                bridge, emitted, diagnostics, loop, jobs = self.buffered_bridge([source])
                bridge.schedule(navigation=True)
                self.finish_job(loop, jobs)
                client = source.connections[0]
                if signal == "complete":
                    client.view.emit(signal, ValueError("private view failure"))
                else:
                    client.handlers[1]()
                loop.drain()
                self.assertEqual(bridge.buffer.chunks, {})
                self.assertEqual(bridge.events, [])
                self.assertEqual(json.loads(emitted[-1])["reason"], "calendar_watch_failed")
                self.assertIn("calendar_watch_failed", diagnostics)
                self.assertNotIn("private", " ".join(diagnostics))
                self.finish_job(loop, jobs)
                callback, args = loop.timers.pop(bridge.debounce)
                callback(*args)
                self.finish_job(loop, jobs)
                self.assertEqual(len(source.connections), 2)
                source.connections[-1].view.emit("complete", ValueError("private repeated failure"))
                loop.drain()
                self.assertEqual(bridge.debounce, 0)
                self.finish_job(loop, jobs)
                self.assertEqual(jobs, [])
                bridge.refresh()  # The minute refresh remains the retry fallback.
                self.assertEqual(len(jobs), 1)
                self.finish_job(loop, jobs)
                self.assertEqual(json.loads(emitted[-1])["status"], "ready")
                bridge.stop()

    def test_view_setup_failure_never_populates_cache_and_releases_handlers(self):
        for failure in ("view", "view-flags", "view-start"):
            with self.subTest(failure=failure):
                source = self.source(failure=failure)
                bridge, emitted, diagnostics, loop, jobs = self.buffered_bridge([source])
                bridge.schedule(navigation=True)
                self.finish_job(loop, jobs)
                self.assertEqual(bridge.clients, {})
                self.assertEqual(bridge.buffer.chunks, {})
                self.assertEqual(source.connections[0].handlers, {})
                self.assertEqual(json.loads(emitted[-1])["status"], "unavailable")
                self.assertIn("calendar_watch_failed", diagnostics)
                self.assertEqual(jobs, [])
                self.assertEqual(bridge.debounce, 0)
                bridge.stop()

    def test_failed_view_still_isolates_independently_readable_calendars_without_prefetch_loop(self):
        bad = self.source("bad", failure="view")
        good = self.source("good", objects=[self.component()])
        bridge, emitted, diagnostics, loop, jobs = self.buffered_bridge([bad, good])
        bridge.schedule(navigation=True)
        self.finish_job(loop, jobs)
        value = json.loads(emitted[-1])
        self.assertEqual(value["status"], "ready")
        self.assertEqual(len(value["events"]), 1)
        self.assertEqual(value["unreadable"], 1)
        self.assertIn("calendar_watch_failed", diagnostics)
        self.assertEqual(bridge.buffer.chunks, {})
        self.assertEqual(jobs, [])

    def test_failed_partial_oversized_and_cancelled_results_are_not_cached(self):
        source = self.source()
        bridge, emitted, _, _, _ = self.buffered_bridge([source])
        for failure, unreadable, cancelled, events in (
                ("calendar_read_failed", 0, False, []),
                (None, 1, False, []), (None, 0, True, []),
                (None, 0, False, [{"title": "x" * calendar.MAX_BYTES}])):
            with self.subTest(failure=failure, unreadable=unreadable, cancelled=cancelled):
                bridge.complete_v2(bridge.epoch, events, failure, [], False, unreadable, True,
                                   bridge.request, False, False, cancelled)
                self.assertEqual(bridge.buffer.chunks, {})
        self.assertTrue(all(len(text.encode()) <= calendar.MAX_BYTES for text in emitted))

    def test_buffer_keeps_all_day_spans_and_refresh_restart_and_stop_release_chunks(self):
        source = self.source(objects=[self.component(start="20260901", end="20261201")])
        bridge, emitted, _, loop, jobs = self.buffered_bridge([source])
        bridge.schedule(navigation=True)
        self.finish_job(loop, jobs)
        key = (bridge.request["first"], bridge.request["last"])
        event = bridge.buffer.chunks[key][0][0]
        self.assertEqual((event["spanFirst"], event["spanLast"]), ("2026-09-01", "2026-12-01"))
        bridge.refresh()
        self.assertEqual(bridge.buffer.chunks, {})
        self.finish_job(loop, jobs)
        self.assertFalse(jobs[0][1][-1])  # Refresh supersedes background work.
        self.finish_job(loop, jobs)
        self.assertTrue(any(json.loads(text).get("reason") == "events_changed" for text in emitted))
        bridge.stop()
        self.assertEqual(bridge.buffer.chunks, {})
        self.assertEqual(bridge.clients, {})
        replacement, _, _ = self.bridge([source])
        self.assertEqual(replacement.buffer.chunks, {})

    def test_loading_before_first_read_after_range_and_source_changes(self):
        bridge, emitted, _ = self.bridge()
        request = bridge.request
        bridge.request = None
        self.assertTrue(self.feed(bridge, request))
        self.assertEqual(json.loads(emitted[-1])["status"], "loading")
        self.assertTrue(self.feed(bridge, request | {"id": 2, "first": "2026-11-01", "last": "2026-12-13"}))
        self.assertEqual(json.loads(emitted[-1])["status"], "loading")
        bridge.sources_changed()
        self.assertEqual(json.loads(emitted[-1])["reason"], "sources_changed")

    def test_clients_reused_for_month_changes_and_refresh_then_recreated_after_invalidation(self):
        source = self.source(objects=[self.component()])
        bridge, emitted, _ = self.bridge([source])
        self.collect(bridge, [source])
        original = source.connections[0]
        self.assertTrue(self.feed(bridge, bridge.request | {
            "id": 2, "first": "2026-11-01", "last": "2026-12-13"}))
        bridge.cancel = bridge.Gio.Cancellable()
        self.collect(bridge, [source])
        bridge.refresh()
        self.collect(bridge, [source])
        self.assertEqual(len(source.connections), 1)
        self.assertEqual(json.loads(emitted[-1])["status"], "ready")
        bridge.sources_changed()
        self.assertIs(bridge.clients[source.get_uid()].client, original)
        bridge.cancel = bridge.Gio.Cancellable()
        self.collect(bridge, [source])
        self.assertEqual(len(source.connections), 2)
        self.assertEqual(original.handlers, {})
        bridge.stop()
        self.assertEqual(bridge.clients, {})
        self.assertEqual(source.connections[-1].handlers, {})

    def test_read_failure_and_backend_death_release_client_and_reconnect(self):
        for failure in ("read", "backend-died", "backend-died-during-read", "native-expansion"):
            with self.subTest(failure=failure):
                source = self.source(objects=[self.component()])
                bridge, emitted, _ = self.bridge([source])
                self.collect(bridge, [source])
                original = source.connections[0]
                if failure == "backend-died":
                    original.handlers[1]()
                elif failure == "backend-died-during-read":
                    read = original.get_object_list_sync

                    def dying_read(*args):
                        original.handlers[1]()
                        return read(*args)

                    original.get_object_list_sync = dying_read
                elif failure == "native-expansion":
                    original.generate_instances_for_uid_sync = lambda *_args: bridge.native_log()
                else:
                    source.failure = "read"
                self.collect(bridge, [source])
                if failure.startswith("backend-died"):
                    # Losing the watch now clears details, rather than presenting
                    # stale events whose subsequent edits cannot be observed.
                    self.assertEqual(json.loads(emitted[-1])["status"], "unavailable")
                    self.assertEqual(json.loads(emitted[-1])["reason"], "calendar_watch_failed")
                    self.assertEqual(json.loads(emitted[-1])["events"], [])
                    bridge.cancel = bridge.Gio.Cancellable()
                else:
                    self.assertEqual(json.loads(emitted[-1])["status"], "stale")
                    self.assertEqual(bridge.clients, {})
                self.assertEqual(original.handlers, {})
                source.failure = None
                self.collect(bridge, [source])
                self.assertEqual(len(source.connections), 2)
                self.assertEqual(json.loads(emitted[-1])["status"], "ready")
                bridge.stop()

    def test_inflight_source_invalidation_and_stop_cleanup_on_worker_not_mainloop(self):
        for stop in (False, True):
            with self.subTest(stop=stop):
                source = self.source(objects=[self.component()])
                bridge, emitted, _ = self.bridge([source])
                self.collect(bridge, [source])
                client = source.connections[0]
                entered, release = threading.Event(), threading.Event()
                original = client.get_object_list_sync

                def blocked_read(*args):
                    entered.set()
                    self.assertTrue(release.wait(2))
                    return original(*args)

                client.get_object_list_sync = blocked_read
                bridge.busy = True
                thread = threading.Thread(target=bridge.collect, args=(
                    bridge.epoch, bridge.request.copy(), [source], bridge.cancel, {}))
                thread.start()
                try:
                    self.assertTrue(entered.wait(2))
                    bridge.stop() if stop else bridge.sources_changed()
                    self.assertIs(bridge.clients[source.get_uid()].client, client)
                    count = len(emitted)
                finally:
                    release.set()
                    thread.join(2)
                self.assertFalse(thread.is_alive())
                context = bridge.GLib.MainContext.default()
                while context.pending():
                    context.iteration(False)
                self.assertEqual(len(emitted), count)
                self.assertEqual(bridge.clients, {})
                self.assertEqual(client.handlers, {})
                if not stop:
                    bridge.cancel = bridge.Gio.Cancellable()
                    self.collect(bridge, [source])
                    self.assertEqual(len(source.connections), 2)
                    bridge.stop()

    def test_v2_navigation_dispatches_immediately_and_only_source_bursts_debounce(self):
        bridge, _, _ = self.bridge()
        bridge.schedule = calendar.Bridge.schedule.__get__(bridge)
        bridge.dispatch = Mock(return_value=False)
        bridge.GLib = SimpleNamespace(timeout_add=Mock(return_value=19), source_remove=Mock())
        bridge.schedule(navigation=True)
        self.assertEqual(bridge.dispatch.call_count, 1)
        self.assertEqual(bridge.debounce, 0)
        bridge.GLib.timeout_add.assert_not_called()
        bridge.sources_changed()
        bridge.sources_changed()
        self.assertEqual(bridge.GLib.timeout_add.call_count, 2)
        bridge.GLib.source_remove.assert_called_once_with(19)
        bridge.schedule()
        bridge.dispatch.assert_called_once_with()
        bridge.schedule(navigation=True)
        self.assertEqual(bridge.dispatch.call_count, 2)
        self.assertEqual(bridge.GLib.source_remove.call_count, 2)
        bridge.debounce = 0
        bridge.request["version"] = 1
        bridge.schedule()
        self.assertEqual(bridge.GLib.timeout_add.call_count, 3)

    def test_signin_accounts_keep_selected_fact_without_private_identity(self):
        _, EDS, _, _, _ = calendar.load_gi()
        for selected in (False, True):
            with self.subTest(selected=selected):
                account = self.source("private-account@example.invalid", collection=True,
                                      state=EDS.SourceConnectionStatus.AWAITING_CREDENTIALS)
                sources = [self.source(parent=account.get_uid())] if selected else []
                bridge, emitted, _ = self.bridge(sources, [account])
                self.collect(bridge, sources)
                value = json.loads(emitted[-1])
                self.assertEqual(value["status"], "ready")
                self.assertEqual(value["accounts"], [{"provider": "google", "state": "signin", "selected": selected}])
                self.assertFalse(value["offline"])
                self.assertNotIn("private-", emitted[-1])
                self.assertNotIn("@", emitted[-1])

    def test_collection_states_only_count_relevant_calendars(self):
        _, EDS, _, _, _ = calendar.load_gi()
        for state, expected in ((EDS.SourceConnectionStatus.DISCONNECTED, "offline"),
                                (EDS.SourceConnectionStatus.SSL_FAILED, "offline"),
                                (EDS.SourceConnectionStatus.CONNECTED, "connected")):
            for selected in (False, True):
                with self.subTest(state=state, selected=selected):
                    account = self.source(collection=True, state=state, backend="caldav")
                    sources = [self.source("calendar", parent=account.get_uid())] if selected else []
                    bridge, emitted, diagnostics = self.bridge(sources, [account])
                    self.collect(bridge, sources)
                    value = json.loads(emitted[-1])
                    self.assertEqual(value["accounts"], [{"provider": "other", "state": expected, "selected": True}] if selected else [])
                    self.assertEqual(value["offline"], selected and expected == "offline")
                    if state == EDS.SourceConnectionStatus.SSL_FAILED:
                        self.assertIn("ssl_failed", diagnostics)

    def test_connecting_is_online_for_one_refresh_then_offline_until_connected(self):
        _, EDS, _, _, _ = calendar.load_gi()
        account = self.source(collection=True, state=EDS.SourceConnectionStatus.CONNECTING)
        sources = [self.source("calendar", parent=account.get_uid())]
        bridge, emitted, _ = self.bridge(sources, [account])
        self.collect(bridge, sources)
        self.assertFalse(json.loads(emitted[-1])["offline"])
        self.collect(bridge, sources)
        self.assertTrue(json.loads(emitted[-1])["offline"])
        account.get_connection_status = lambda: EDS.SourceConnectionStatus.CONNECTED
        self.collect(bridge, sources)
        self.assertFalse(json.loads(emitted[-1])["offline"])

    def test_offline_client_without_collection_keeps_events_and_no_synthetic_account(self):
        source = self.source(online=False, objects=[self.component()])
        bridge, emitted, _ = self.bridge([source])
        self.collect(bridge, [source])
        value = json.loads(emitted[-1])
        self.assertEqual(value["status"], "ready")
        self.assertEqual(len(value["events"]), 1)
        self.assertTrue(value["offline"])
        self.assertEqual(value["accounts"], [])

    def test_offline_empty_cache_is_ready_without_waiting_for_remote_connection(self):
        source = self.source(online=False)
        bridge, emitted, diagnostics = self.bridge([source])
        self.collect(bridge, [source])
        value = json.loads(emitted[-1])
        self.assertEqual(value["status"], "ready")
        self.assertEqual(value["events"], [])
        self.assertTrue(value["offline"])
        self.assertEqual(value["unreadable"], 0)
        self.assertEqual(diagnostics, [])

    def test_source_failures_are_isolated_and_over_limit_source_is_unreadable(self):
        for failure in ("connect", "read", "limit"):
            with self.subTest(failure=failure):
                bad = self.source("bad", failure=failure,
                                  objects=[self.component()] * (calendar.MAX_EVENTS + 1) if failure == "limit" else [])
                good = self.source("good", objects=[self.component("readable")])
                bridge, emitted, diagnostics = self.bridge([bad, good])
                self.collect(bridge, [bad, good])
                value = json.loads(emitted[-1])
                self.assertEqual(value["status"], "ready")
                self.assertEqual(len(value["events"]), 1)
                self.assertEqual(value["unreadable"], 1)
                self.assertIn("calendar_read_failed", diagnostics)
                self.assertNotIn("private", " ".join(diagnostics))

    def test_all_sources_failed_retains_previous_success_as_stale(self):
        source = self.source(objects=[self.component()])
        bridge, emitted, _ = self.bridge([source])
        self.collect(bridge, [source])
        events = json.loads(emitted[-1])["events"]
        source.failure = "read"
        self.collect(bridge, [source])
        value = json.loads(emitted[-1])
        self.assertEqual(value["status"], "stale")
        self.assertEqual(value["reason"], "calendar_read_failed")
        self.assertEqual(value["events"], events)
        self.assertEqual(value["unreadable"], 1)

    def test_first_failed_read_is_unavailable_and_cancelled_epoch_releases_worker(self):
        source = self.source(failure="read")
        bridge, emitted, _ = self.bridge([source])
        self.collect(bridge, [source])
        value = json.loads(emitted[-1])
        self.assertEqual(value["status"], "unavailable")
        self.assertEqual(value["reason"], "calendar_read_failed")
        self.assertEqual(value["unreadable"], 1)
        old_epoch = bridge.epoch
        bridge.busy = True
        bridge.sources_changed()
        count = len(emitted)
        bridge.collect(old_epoch, bridge.request, [source], bridge.cancel, {})
        context = bridge.GLib.MainContext.default()
        while context.pending():
            context.iteration(False)
        self.assertFalse(bridge.busy)
        self.assertEqual(len(emitted), count)

    def test_disabled_collection_is_not_reported(self):
        _, EDS, _, _, _ = calendar.load_gi()
        account = self.source(collection=True, state=EDS.SourceConnectionStatus.AWAITING_CREDENTIALS)
        bridge, emitted, _ = self.bridge([], [account])
        bridge.registry.check_enabled = lambda _source: False
        self.collect(bridge, [])
        value = json.loads(emitted[-1])
        self.assertEqual(value["accounts"], [])
        self.assertEqual(value["reason"], "no_calendars")

    def test_malformed_occurrences_are_skipped_without_failing_source(self):
        missing = self.component("")
        negative = self.component("negative", start="20261003", end="20261001")
        source = self.source(objects=[missing, negative, self.component("good")])
        bridge, emitted, diagnostics = self.bridge([source])
        self.collect(bridge, [source])
        value = json.loads(emitted[-1])
        self.assertEqual(value["status"], "ready")
        self.assertEqual(value["unreadable"], 0)
        self.assertEqual(len(value["events"]), 1)
        self.assertEqual(diagnostics.count("occurrence_skipped"), 2)

    def test_v2_preserves_unclipped_all_day_span_and_zwj_but_v1_is_unchanged(self):
        args = ("source", "uid", "", "👩‍💻\u202e\u200c\u0378\x00\ue000",
                date(2026, 9, 28), date(2026, 11, 20), True,
                date(2026, 10, 1), date(2026, 11, 12))
        current = calendar.event_record(*args, version=2)
        legacy = calendar.event_record(*args)
        self.assertEqual(current["spanFirst"], "2026-09-28")
        self.assertEqual(current["spanLast"], "2026-11-20")
        self.assertEqual((current["first"], current["last"]), ("2026-10-01", "2026-11-12"))
        self.assertIn("👩‍💻", current["title"])
        self.assertIn("\u200c\u0378", current["title"])
        self.assertNotIn("\u202e", current["title"])
        self.assertNotIn("\x00", current["title"])
        self.assertNotIn("\ue000", current["title"])
        self.assertEqual(legacy["title"], "👩 💻")
        self.assertNotIn("spanFirst", legacy)
        bridge, emitted, _ = self.bridge()
        bridge.request["version"] = 1
        bridge.events = [legacy]
        bridge.publish("ready")
        expected = {"version": 1, "id": 1, "first": "2026-10-01", "last": "2026-11-12", "status": "ready", "events": [legacy]}
        self.assertEqual(emitted[-1], json.dumps(expected, ensure_ascii=True, separators=(",", ":")))

    def test_out_of_range_v2_request_keeps_helper_running_and_next_request_works(self):
        bridge, emitted, _ = self.bridge()
        self.assertTrue(self.feed(bridge, bridge.request | {"id": 2, "first": "1970-10-01", "last": "1970-11-12"}))
        value = json.loads(emitted[-1])
        self.assertEqual((value["status"], value["reason"]), ("unavailable", "range"))
        self.assertFalse(bridge.closed)
        self.assertTrue(self.feed(bridge, bridge.request | {"id": 3, "first": "2026-10-01", "last": "2026-11-12"}))
        self.assertEqual(json.loads(emitted[-1])["status"], "loading")
        self.assertFalse(self.feed(bridge, bridge.request | {"op": "write"}))
        self.assertTrue(bridge.closed)


if __name__ == "__main__":
    unittest.main()
