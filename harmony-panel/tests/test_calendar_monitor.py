"""Offline fixtures only. No registry, client connection, account or event writes."""

import json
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
            def connect_sync(*_args):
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


if __name__ == "__main__":
    unittest.main()
