"""Offline fixtures only. No registry, client connection, account or event writes."""

import json
import os
import sys
import unittest
from datetime import date, datetime, time
from pathlib import Path
from types import SimpleNamespace
from zoneinfo import ZoneInfo

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import calendar_monitor as calendar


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
        bridge.schedule = lambda: None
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
        return SimpleNamespace(
            get_uid=lambda: uid, get_parent=lambda: parent,
            has_extension=lambda name: collection and name == "Collection",
            get_extension=lambda _name: extension,
            get_connection_status=lambda: state,
            online=online, failure=failure, objects=objects or [],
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

        class Client:
            @staticmethod
            def connect_sync(source, _kind, wait_seconds, _cancel):
                self_test.assertEqual(wait_seconds, 0xFFFFFFFF)
                if source.failure == "connect":
                    raise ValueError("private connection detail")
                client = Client()
                client.source = source
                return client

            def set_default_timezone(self, _zone):
                pass

            def get_object_list_sync(self, _query, _cancel):
                if self.source.failure == "read":
                    raise ValueError("private read detail")
                return True, self.source.objects

            def generate_instances_for_uid_sync(self, uid, _first, _last, _cancel, callback, _data):
                for component in self.source.objects:
                    if component.get_uid() == uid:
                        callback(component, component.get_dtstart(), component.get_dtend())

            def is_online(self):
                return self.source.online

        emitted, diagnostics = [], []
        api = (SimpleNamespace(Client=Client, ClientSourceType=ECal.ClientSourceType), EDS, Gio, GLib, ICal)
        bridge = calendar.Bridge(api, emitted.append, diagnostics.append)
        members = {source.get_uid(): source for source in [*sources, *collections]}
        bridge.registry = SimpleNamespace(
            list_sources=lambda extension: collections if extension == EDS.SOURCE_EXTENSION_COLLECTION else sources,
            ref_source=members.get, check_enabled=lambda _source: True,
        )
        bridge.request = {"version": 2, "op": "range", "id": 1,
                          "first": "2026-10-01", "last": "2026-11-12"}
        bridge.schedule = lambda: None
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
