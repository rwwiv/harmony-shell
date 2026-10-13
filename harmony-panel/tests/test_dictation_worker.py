"""Offline dictation contracts. Every effect uses an injected fake backend/CLI."""

import copy
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

PANEL = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("dictation_worker", PANEL / "dictation_worker.py")
worker = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(worker)
KEYS = worker.KEYS


def schema():
    specs = []
    values = ("base.en", "auto", "default", "type")
    for key, value in zip(KEYS, values):
        specs.append({"key": key, "value": value, "compiled": True, "restart_required": True,
                      "type": "dynamic_enum" if key in (KEYS[0], KEYS[2]) else "enum"})
    specs[0]["source"] = "models"
    specs[1]["choices"] = ["auto", "en", "fr"]
    specs[2]["source"] = "devices"
    specs[3]["choices"] = ["type", "clipboard", "paste", "file"]
    specs += [{"key": "whisper.mode", "value": "local"},
              {"key": "whisper.remote_api_key", "value": "DO_NOT_FORWARD_FIXTURE"}]
    return {"schema_version": 1, "voxtype_version": "1.1.0", "engine": "whisper",
            "config_path": "/fixture/config.toml", "keys": specs}


def models():
    return {"engines": {"whisper": {"models": [
        {"name": "base.en", "installed": True}, {"name": "small", "installed": True},
        {"name": "large", "installed": False}, {"name": "corrupt", "installed": True, "corrupt": True}
    ], "default": "base.en"}}, "verified": False}


def parakeet_schema(streaming=True, model="parakeet-unified-en-0.6b"):
    document = schema()
    document["engine"] = "parakeet"
    document["keys"] = [entry for entry in document["keys"] if not entry["key"].startswith("whisper.")]
    document["keys"] += [
        {"key": "parakeet.model", "value": model, "compiled": True, "restart_required": True,
         "type": "dynamic_enum", "source": "models"},
        {"key": "parakeet.streaming", "value": streaming},
    ]
    return document


def parakeet_models():
    return {"engines": {"parakeet": {"models": [
        {"name": "parakeet-unified-en-0.6b", "installed": True},
        {"name": "parakeet-tdt-0.6b-v3", "installed": True},
        {"name": "parakeet-tdt-0.6b-v2", "installed": False},
        {"name": "custom-streaming", "installed": True},
        {"name": "broken", "installed": True, "corrupt": True},
    ]}}, "verified": False}


class Fake:
    def __init__(self):
        self.engine = "whisper"
        _, self.config, self.choices = worker.capabilities(schema(), models(), [{"name": "default"}, {"name": "USB"}])
        self.state = "idle"
        self.meeting = True
        self.hash = 0
        self.pid = 20
        self.calls = []
        self.fail_set = None
        self.fail_restart = False
        self.fail_observe = False
        self.discovery_failure = False
        self.on_set = None

    def discover(self):
        if self.discovery_failure:
            raise worker.Failure("schema_unsupported")
        return dict(self.config), copy.deepcopy(self.choices)

    def observe(self):
        if self.fail_observe:
            raise worker.Failure("command_timeout")
        return self.state

    def fingerprint(self):
        return self.hash

    def read_config(self):
        return dict(self.config)

    def meeting_idle(self):
        return self.meeting

    def service_pid(self):
        return self.pid

    def set_config(self, key, value):
        self.calls.append(("set", key, value))
        if key == self.fail_set:
            raise worker.Failure("command_failed")
        self.config[key] = value
        self.hash += 1
        if self.on_set:
            self.on_set()

    def restart(self):
        self.calls.append(("restart",))
        if self.fail_restart:
            raise worker.Failure("command_timeout")
        self.pid += 1

    def record(self, op):
        self.calls.append(("record", op))


class WorkerTests(unittest.TestCase):
    def setUp(self):
        self.now = 100
        self.backend = Fake()
        self.output, self.logs = [], []
        self.worker = worker.Worker(self.backend, lambda value: self.output.append(copy.deepcopy(value)),
                                    lambda *args: self.logs.append(args), lambda: self.now, lambda: self.now)
        self.worker.tick()
        self.id = 0

    def send(self, op="set", key=KEYS[1], value="en"):
        self.id += 1
        data = {"version": 1, "id": self.id, "op": op}
        data.update({"engine": self.worker.engine, "key": key, "value": value} if op == "set" else {"expires": int((self.now + 5) * 1000)})
        self.worker.accept(data)

    def advance(self, seconds=1):
        self.now += seconds
        self.worker.tick()

    def test_initial_config_is_not_claimed_applied(self):
        self.assertTrue(self.worker.settings)
        self.assertEqual(self.worker.applied, {})
        self.assertEqual(self.backend.calls, [])
        self.assertEqual(self.output[-1]["settingsError"], "")
        self.assertEqual(self.output[-1]["waitingFor"], "")
        self.assertEqual(self.output[-1]["inFlight"], [])

    def switch_to_parakeet(self):
        self.backend.engine = "parakeet"
        _, self.backend.config, self.backend.choices = worker.capabilities(
            parakeet_schema(), parakeet_models(), [{"name": "default"}, {"name": "USB"}])
        self.backend.hash += 1

    def test_external_engine_switch_discards_queued_intentions_and_recovers(self):
        self.send(key="audio.device", value="USB")
        self.backend.state = "streaming"
        self.switch_to_parakeet()
        self.advance()
        self.assertEqual(self.worker.pending, {})
        self.assertEqual(self.worker.engine, "parakeet")
        self.assertTrue(self.worker.settings)
        self.assertEqual(self.worker.error, "config_conflict")
        self.assertNotIn("whisper.language", self.output[-1]["configured"])
        self.backend.state = "idle"
        self.advance(60)
        self.assertEqual(self.backend.calls, [])
        with self.assertRaisesRegex(worker.Failure, "choice_unavailable"):
            self.worker.accept({"version": 1, "id": 2, "op": "set", "engine": "whisper",
                                "key": "audio.device", "value": "USB"})

    def test_initial_parakeet_streaming_settings_and_idle_meeting_gate(self):
        self.switch_to_parakeet()
        self.worker = worker.Worker(self.backend, self.output.append, lambda *_: None,
                                    lambda: self.now, lambda: self.now)
        self.worker.tick()
        self.assertTrue(self.worker.settings)
        self.assertEqual(self.output[-1]["engine"], "parakeet")
        self.assertEqual(self.worker.choices["parakeet.model"], ["parakeet-unified-en-0.6b"])
        with self.assertRaisesRegex(worker.Failure, "choice_unavailable"):
            self.send(key="parakeet.model", value="parakeet-tdt-0.6b-v3")
        self.send(key="audio.device", value="USB")
        self.backend.meeting = False
        self.advance()
        self.assertEqual(self.backend.calls, [])
        self.backend.meeting = True
        self.backend.state = "streaming"
        self.advance()
        self.assertEqual(self.backend.calls, [])
        self.backend.state = "idle"
        self.advance()
        self.advance()
        self.assertEqual(self.worker.applied["audio.device"], "USB")

    def test_external_engine_switch_during_confirmation_recovers_without_replay(self):
        self.send()
        self.advance()
        self.assertTrue(self.worker.restart_guard)
        self.switch_to_parakeet()
        calls = list(self.backend.calls)
        self.advance()
        self.assertFalse(self.worker.restart_guard)
        self.assertEqual(self.worker.pending, {})
        self.advance()
        self.assertTrue(self.worker.settings)
        self.assertEqual(self.worker.engine, "parakeet")
        self.assertEqual(self.worker.applied, {})
        self.assertEqual(self.output[-1]["inFlight"], [])
        self.advance(60)
        self.assertEqual(self.backend.calls, calls)

    def test_coalesces_then_confirms_readback_and_restart(self):
        self.send(value="en")
        self.send(value="fr")
        self.send(key=KEYS[0], value="small")
        self.advance(.1)
        self.assertEqual(self.backend.calls, [])
        self.advance()
        self.assertEqual(self.backend.calls, [("set", KEYS[1], "fr"), ("set", KEYS[0], "small"), ("restart",)])
        self.assertEqual(self.worker.applied, {})
        self.assertEqual(self.worker.phase, "confirming")
        self.assertEqual(self.output[-1]["inFlight"], [KEYS[1], KEYS[0]])
        applying = [value for value in self.output if value["phase"] == "applying"]
        self.assertEqual([value["inFlight"] for value in applying], [[KEYS[1], KEYS[0]]] * 3)
        self.advance()
        self.assertEqual(self.worker.applied[KEYS[1]], "fr")
        self.assertEqual(self.worker.pending, {})
        self.assertEqual(self.output[-1]["inFlight"], [])

    def test_all_nonidle_states_block_config(self):
        self.send()
        for state in ("recording", "streaming", "transcribing", "stopped", "unknown"):
            self.backend.state = state
            self.advance()
            self.assertEqual(self.backend.calls, [], state)
        self.backend.state = "idle"
        self.advance()
        self.assertEqual(self.backend.calls[-1], ("restart",))

    def test_reverted_pending_change_does_not_restart(self):
        self.send(value="en")
        self.send(value="auto")
        self.advance()
        self.assertEqual(self.backend.calls, [])
        self.assertEqual(self.worker.pending, {})
        self.assertEqual(self.worker.applied, {})

    def test_meeting_paused_or_active_defers_restart(self):
        self.send()
        self.backend.meeting = False
        self.advance()
        self.assertEqual(self.worker.phase, "queued")
        self.assertEqual(self.backend.calls, [])
        self.backend.meeting = True
        self.advance()
        self.assertIn(("restart",), self.backend.calls)

    def test_fresh_unknown_read_blocks_mutation(self):
        self.send()
        self.backend.fail_observe = True
        self.advance()
        self.assertEqual(self.worker.state, "unknown")
        self.assertEqual(self.backend.calls, [])

    def test_record_precedes_pending_config_and_waits_for_observation(self):
        self.send()
        self.send("start")
        self.send("stop")
        self.advance()
        self.assertEqual(self.backend.calls, [("record", "start")])
        self.advance(.2)
        self.assertEqual(len(self.backend.calls), 1)
        self.backend.state = "recording"
        self.advance(.2)
        self.assertEqual(self.backend.calls[-1], ("record", "stop"))
        self.backend.state = "transcribing"
        self.advance(.2)
        self.assertFalse(any(call[0] == "restart" for call in self.backend.calls))
        self.backend.state = "idle"
        self.advance()
        self.assertEqual(self.backend.calls[-1], ("restart",))

    def test_unconfirmed_start_inhibits_config_even_if_idle(self):
        self.send()
        self.send("start")
        self.advance()
        self.advance(4)
        self.advance(5)
        self.assertEqual(self.backend.calls, [("record", "start")])
        self.assertEqual(self.worker.error, "record_unconfirmed")

    def test_quick_release_waits_for_streaming_then_stops_once(self):
        self.switch_to_parakeet()
        self.send("start")
        self.advance(.01)
        self.send("stop")
        self.advance(.01)
        self.assertEqual(self.backend.calls, [("record", "start")])
        self.backend.state = "streaming"
        self.advance(.01)
        self.assertEqual(self.backend.calls, [("record", "start"), ("record", "stop")])
        self.backend.state = "idle"
        self.advance(.01)
        self.assertIsNone(self.worker.awaiting)
        self.send("stop")
        self.advance(.01)
        self.assertEqual(self.backend.calls, [("record", "start"), ("record", "stop")])

    def test_release_after_unconfirmed_start_is_not_discarded_as_idle(self):
        self.send("start")
        self.advance(.01)
        self.send("stop")
        self.advance(3.01)
        self.assertEqual(self.backend.calls, [("record", "start"), ("record", "stop")])
        self.backend.state = "streaming"
        self.advance(.01)
        self.backend.state = "idle"
        self.advance(.01)
        self.assertIsNone(self.worker.awaiting)
        self.advance(30)
        self.assertEqual(self.backend.calls, [("record", "start"), ("record", "stop")])

    def test_expired_record_never_starts_after_restart(self):
        self.send()
        self.advance()
        self.send("start")
        self.advance(6)
        self.advance()
        self.assertNotIn(("record", "start"), self.backend.calls)
        self.assertEqual(self.worker.error, "record_expired")

    def test_change_during_confirmation_is_refused_without_next_batch(self):
        self.send(value="en")
        self.advance()
        with self.assertRaisesRegex(worker.Failure, "^write_in_flight$"):
            self.send(value="fr")
        self.assertEqual(self.worker.phase, "confirming")
        self.advance()
        self.assertEqual(self.worker.applied[KEYS[1]], "en")
        self.assertEqual(self.worker.pending, {})
        self.advance()
        self.advance()
        self.assertEqual(self.backend.calls, [("set", KEYS[1], "en"), ("restart",)])

    def test_external_file_change_rejects_before_any_write(self):
        self.send()
        self.backend.hash += 1
        self.advance()
        self.assertEqual(self.backend.calls, [])
        self.assertEqual(self.worker.error, "config_conflict")
        self.advance(60)
        self.assertEqual(self.backend.calls, [])

    def test_external_unexposed_config_change_invalidates_applied_without_mutation(self):
        self.send()
        self.advance()
        self.advance()
        self.assertEqual(self.worker.applied[KEYS[1]], "en")
        calls = list(self.backend.calls)
        self.backend.hash += 1
        self.advance(31)
        self.assertEqual(self.worker.applied, {})
        self.assertEqual(self.worker.configured[KEYS[1]], "en")
        self.assertEqual(self.backend.calls, calls)

    def test_partial_write_preserves_pending_and_does_not_restart(self):
        self.send(key=KEYS[0], value="small")
        self.send(value="fr")
        self.backend.fail_set = KEYS[1]
        self.advance()
        self.assertEqual(self.worker.configured[KEYS[0]], "small")
        self.assertEqual(self.worker.configured[KEYS[1]], "auto")
        self.assertEqual(self.worker.applied, {})
        self.assertEqual(len(self.worker.pending), 2)
        self.assertNotIn(("restart",), self.backend.calls)
        self.backend.fail_set = None
        self.send(value="fr")
        self.advance()
        self.advance()
        self.assertEqual(self.worker.applied[KEYS[1]], "fr")

    def test_restart_failure_never_claims_applied_or_retries(self):
        self.send()
        self.backend.fail_restart = True
        self.advance()
        self.advance(40)
        self.assertEqual(self.worker.applied, {})
        self.assertEqual(self.worker.configured[KEYS[1]], "en")
        self.assertEqual(self.worker.phase, "failed")
        self.assertEqual(self.backend.calls.count(("restart",)), 1)

    def test_timed_out_restart_fences_records_until_new_service_confirmed(self):
        self.send()
        self.backend.fail_restart = True
        self.advance()
        self.send("start")
        self.advance()
        self.assertNotIn(("record", "start"), self.backend.calls)
        self.assertTrue(self.worker.restart_guard)
        self.backend.pid += 1
        self.advance()
        self.assertFalse(self.worker.restart_guard)
        self.advance()
        self.assertEqual(self.backend.calls[-1], ("record", "start"))

    def test_activity_between_writes_stops_batch_without_restart(self):
        self.send(key=KEYS[0], value="small")
        self.send(value="fr")
        self.backend.on_set = lambda: setattr(self.backend, "state", "recording")
        self.advance()
        self.assertEqual(self.backend.calls, [("set", KEYS[0], "small")])
        self.assertEqual(self.worker.phase, "queued")
        self.assertEqual(self.worker.error, "")
        self.assertEqual(self.worker.settings_error, "")
        self.assertTrue(self.worker.needs_restart)
        self.assertEqual(self.worker.configured[KEYS[0]], "small")
        self.assertEqual(self.worker.pending, {KEYS[0]: "small", KEYS[1]: "fr"})
        self.backend.on_set = None
        self.backend.state = "idle"
        self.advance()
        self.advance()
        self.assertEqual(self.backend.calls, [("set", KEYS[0], "small"),
                                             ("set", KEYS[1], "fr"), ("restart",)])
        self.assertEqual(self.worker.applied, self.backend.config)
        self.assertEqual(self.worker.pending, {})

    def assert_wait_joins(self, reason):
        self.send()
        self.advance()
        self.assertEqual(self.output[-1]["waitingFor"], reason)
        self.assertEqual(self.output[-1]["inFlight"], [])
        self.send(key=KEYS[0], value="small")
        self.assertEqual(self.output[-1]["pending"], {KEYS[1]: "en", KEYS[0]: "small"})
        self.assertEqual(self.output[-1]["waitingFor"], reason)
        self.assertEqual(self.worker.due, self.now + worker.DEBOUNCE)
        self.assertEqual(self.backend.calls, [])

    def test_recording_wait_joins_pending(self):
        self.backend.state = "recording"
        self.assert_wait_joins("dictation")

    def test_streaming_wait_joins_pending(self):
        self.backend.state = "streaming"
        self.assert_wait_joins("dictation")

    def test_transcribing_wait_joins_pending(self):
        self.backend.state = "transcribing"
        self.assert_wait_joins("dictation")

    def test_unknown_service_wait_joins_pending(self):
        self.backend.state = "unknown"
        self.assert_wait_joins("service")

    def test_stopped_service_wait_joins_pending(self):
        self.backend.state = "stopped"
        self.assert_wait_joins("service")

    def test_meeting_wait_joins_without_applying_flicker(self):
        self.backend.meeting = False
        self.assert_wait_joins("meeting")
        self.output.clear()
        for _ in range(4):
            self.advance()
        self.assertEqual([value["phase"] for value in self.output], ["queued"] * 4)
        self.assertEqual([value["waitingFor"] for value in self.output], ["meeting"] * 4)
        self.assertEqual(self.backend.calls, [])
        self.backend.meeting = True
        self.advance()
        self.advance()
        self.assertEqual(self.output[-1]["waitingFor"], "")
        self.assertEqual(self.worker.applied[KEYS[0]], "small")

    def test_record_confirmation_wait_then_uncertain_service_wait(self):
        self.send("start")
        self.advance(.01)
        self.send()
        self.assertEqual(self.output[-1]["waitingFor"], "dictation")
        self.send(key=KEYS[0], value="small")
        self.assertEqual(self.worker.pending, {KEYS[1]: "en", KEYS[0]: "small"})
        self.advance(4)
        self.assertEqual(self.output[-1]["waitingFor"], "service")
        self.send(key=KEYS[2], value="USB")
        self.assertEqual(self.worker.pending, {KEYS[1]: "en", KEYS[0]: "small", KEYS[2]: "USB"})
        self.assertEqual(self.output[-1]["waitingFor"], "service")
        self.assertEqual(self.backend.calls, [("record", "start")])

    def test_debounce_choices_join_without_inflight_or_wait(self):
        self.send()
        self.advance(.1)
        self.send(key=KEYS[0], value="small")
        self.assertEqual(self.output[-1]["pending"], {KEYS[1]: "en", KEYS[0]: "small"})
        self.assertEqual(self.output[-1]["waitingFor"], "")
        self.assertEqual(self.output[-1]["inFlight"], [])
        self.advance(.4)
        self.assertEqual(self.backend.calls, [])
        self.advance(.11)
        self.assertEqual(self.backend.calls, [("set", KEYS[1], "en"),
                                             ("set", KEYS[0], "small"), ("restart",)])

    def assert_set_lockout(self):
        before = copy.deepcopy((self.worker.pending, self.worker.due, self.worker.error,
                                self.worker.settings_error, self.worker.phase,
                                self.worker.in_flight, self.worker.records))
        published = len(self.output)
        for key, value in zip(KEYS, ("small", "fr", "USB", "clipboard")):
            with self.assertRaisesRegex(worker.Failure, "^write_in_flight$"):
                self.send(key=key, value=value)
            self.assertEqual((self.worker.pending, self.worker.due, self.worker.error,
                              self.worker.settings_error, self.worker.phase,
                              self.worker.in_flight, self.worker.records), before)
            self.assertEqual(len(self.output), published)

    def test_applying_and_confirming_batch_lockout_then_clear(self):
        self.send()
        def during_write():
            self.assertEqual(self.output[-1]["phase"], "applying")
            self.assertEqual(self.output[-1]["inFlight"], [KEYS[1]])
            self.assert_set_lockout()
        self.backend.on_set = during_write
        self.advance()
        self.assertEqual(self.output[-1]["phase"], "confirming")
        self.assertEqual(self.output[-1]["inFlight"], [KEYS[1]])
        self.assert_set_lockout()
        self.advance()
        self.assertEqual(self.output[-1]["inFlight"], [])
        self.assertEqual(self.output[-1]["settingsError"], "")
        self.send(value="fr")
        self.assertEqual(self.worker.pending, {KEYS[1]: "fr"})

    def test_restart_unconfirmed_fence_retains_batch_error_and_lockout_until_confirmed(self):
        self.send()
        self.backend.fail_restart = True
        self.advance()
        for seconds in (1, 21):
            self.advance(seconds)
            self.assertEqual(self.output[-1]["inFlight"], [KEYS[1]])
            self.assertEqual(self.output[-1]["settingsError"], "restart_unconfirmed")
            self.assert_set_lockout()
        self.backend.pid += 1
        self.advance()
        self.assertEqual(self.output[-1]["inFlight"], [])
        self.assertEqual(self.output[-1]["settingsError"], "")
        self.assertEqual(self.worker.pending, {})
        self.assertEqual(self.worker.applied[KEYS[1]], "en")
        self.assertEqual(self.backend.calls.count(("restart",)), 1)

    def test_record_success_and_failure_preserve_settings_failure(self):
        self.backend.discovery_failure = True
        self.advance(31)
        self.assertEqual(self.output[-1]["settingsError"], "schema_unsupported")
        self.assertEqual(self.output[-1]["error"], "schema_unsupported")
        self.send("start")
        self.advance()
        self.assertEqual(self.output[-1]["error"], "")
        self.assertEqual(self.output[-1]["settingsError"], "schema_unsupported")
        self.advance(4)
        self.assertEqual(self.output[-1]["error"], "record_unconfirmed")
        self.assertEqual(self.output[-1]["settingsError"], "schema_unsupported")

    def test_cancel_queued_key_settles_immediately_while_waiting(self):
        self.backend.meeting = False
        self.send()
        self.advance()
        self.send(value="auto")
        self.assertEqual(self.output[-1]["pending"], {})
        self.assertEqual(self.output[-1]["phase"], "idle")
        self.assertEqual(self.output[-1]["waitingFor"], "")
        self.assertEqual(self.output[-1]["inFlight"], [])
        self.advance(60)
        self.assertEqual(self.backend.calls, [])

    def test_cancel_one_queued_key_retains_other_intention(self):
        self.send()
        self.send(key=KEYS[0], value="small")
        self.send(value="auto")
        self.assertEqual(self.output[-1]["pending"], {KEYS[0]: "small"})
        self.advance()
        self.advance()
        self.assertEqual(self.backend.calls, [("set", KEYS[0], "small"), ("restart",)])

    def test_configured_choice_after_partial_write_keeps_owed_restart(self):
        self.send()
        self.backend.on_set = lambda: setattr(self.backend, "state", "recording")
        self.advance()
        self.send(value="en")
        self.assertEqual(self.output[-1]["pending"], {KEYS[1]: "en"})
        self.assertTrue(self.worker.needs_restart)
        self.backend.on_set = None
        self.backend.state = "idle"
        self.advance()
        self.advance()
        self.assertEqual(self.backend.calls, [("set", KEYS[1], "en"), ("restart",)])
        self.assertEqual(self.worker.applied[KEYS[1]], "en")

    def test_meeting_started_after_last_write_requeues_owed_restart_until_idle(self):
        self.send()
        self.backend.on_set = lambda: setattr(self.backend, "meeting", False)
        self.advance()
        self.assertEqual(self.output[-1]["phase"], "queued")
        self.assertEqual(self.output[-1]["waitingFor"], "meeting")
        self.assertEqual(self.output[-1]["inFlight"], [])
        self.assertEqual(self.output[-1]["settingsError"], "")
        self.assertEqual(self.worker.configured[KEYS[1]], "en")
        self.assertTrue(self.worker.needs_restart)
        self.output.clear()
        for _ in range(3):
            self.advance()
        self.assertEqual([value["phase"] for value in self.output], ["queued"] * 3)
        self.assertEqual(self.backend.calls, [("set", KEYS[1], "en")])
        self.backend.meeting = True
        self.advance()
        self.advance()
        self.assertEqual(self.worker.applied[KEYS[1]], "en")
        self.assertEqual(self.backend.calls, [("set", KEYS[1], "en"), ("restart",)])

    def test_activity_before_first_write_requeues_and_refreshes_without_restart(self):
        self.send()
        observes = []
        observe = self.backend.observe
        def become_active():
            observes.append(True)
            if len(observes) == 2:
                self.backend.state = "recording"
            return observe()
        self.backend.observe = become_active
        self.advance()
        self.assertEqual(self.output[-1]["phase"], "queued")
        self.assertEqual(self.output[-1]["waitingFor"], "dictation")
        self.assertEqual(self.worker.configured, self.backend.config)
        self.assertFalse(self.worker.needs_restart)
        self.assertEqual(self.backend.calls, [])
        self.backend.observe = observe
        self.backend.state = "idle"
        self.advance()
        self.advance()
        self.assertEqual(self.backend.calls, [("set", KEYS[1], "en"), ("restart",)])

    def test_external_config_change_with_activity_cancels_batch_without_replay(self):
        self.send(value="en")
        observe = self.backend.observe
        observations = []
        def external_choice_and_recording():
            observations.append(True)
            if len(observations) == 2:
                self.backend.config[KEYS[1]] = "fr"
                self.backend.hash += 1
                self.backend.state = "recording"
            return observe()
        self.backend.observe = external_choice_and_recording
        self.advance()
        self.assertEqual(self.output[-1]["settingsError"], "config_conflict")
        self.assertEqual(self.output[-1]["error"], "config_conflict")
        self.assertEqual(self.worker.pending, {})
        self.assertEqual(self.output[-1]["inFlight"], [])
        self.backend.observe = observe
        self.backend.state = "idle"
        self.advance()
        self.advance(60)
        self.assertEqual(self.worker.configured[KEYS[1]], "fr")
        self.assertEqual(self.backend.config[KEYS[1]], "fr")
        self.assertEqual(self.backend.calls, [])

    def test_restart_timeout_and_failed_readback_recovers_fence_without_replay(self):
        self.send(value="en")
        read_config = self.backend.read_config
        def unreadable():
            raise worker.Failure("config_readback")
        def timeout_and_unreadable():
            self.backend.calls.append(("restart",))
            self.backend.read_config = unreadable
            raise worker.Failure("command_timeout")
        self.backend.restart = timeout_and_unreadable
        self.advance()
        self.assertEqual(self.output[-1]["configured"], {})
        self.assertFalse(self.output[-1]["settingsAvailable"])
        self.assertEqual(self.output[-1]["pending"], {})
        self.assertEqual(self.output[-1]["inFlight"], [KEYS[1]])
        self.assertEqual(self.output[-1]["settingsError"], "restart_unconfirmed")
        self.advance(21)
        self.assertTrue(self.worker.restart_guard)
        self.assert_set_lockout()
        self.backend.pid += 1
        self.advance()
        self.assertTrue(self.worker.restart_guard)
        self.assertFalse(self.output[-1]["settingsAvailable"])
        self.backend.read_config = read_config
        # An unwritten key must still match the whole verified transaction.
        self.backend.config[KEYS[3]] = "clipboard"
        self.advance()
        self.assertTrue(self.worker.restart_guard)
        self.assertEqual(self.output[-1]["applied"], {})
        self.assertFalse(self.output[-1]["settingsAvailable"])
        self.backend.config[KEYS[3]] = "type"
        self.advance()
        self.assertFalse(self.worker.restart_guard)
        self.assertEqual(self.output[-1]["inFlight"], [])
        self.assertEqual(self.output[-1]["settingsError"], "")
        self.assertFalse(self.output[-1]["settingsAvailable"])
        self.advance()
        self.assertTrue(self.output[-1]["settingsAvailable"])
        self.assertEqual(self.worker.configured, self.backend.config)
        self.assertEqual(self.worker.configured[KEYS[1]], "en")
        self.send("start")
        self.advance()
        self.assertEqual(self.backend.calls, [("set", KEYS[1], "en"),
                                             ("restart",), ("record", "start")])

    def test_external_change_during_activity_refresh_cancels_partial_batch(self):
        self.send(value="en")
        read_config = self.backend.read_config
        reads = []
        def external_choice_during_refresh():
            reads.append(True)
            if len(reads) == 3:
                self.backend.config[KEYS[1]] = "fr"
                self.backend.hash += 1
            return read_config()
        self.backend.read_config = external_choice_during_refresh
        self.backend.on_set = lambda: setattr(self.backend, "state", "recording")
        self.advance()
        self.assertEqual(self.output[-1]["settingsError"], "config_conflict")
        self.assertEqual(self.worker.pending, {})
        self.assertFalse(self.worker.needs_restart)
        self.backend.state = "idle"
        self.advance()
        self.advance(60)
        self.assertEqual(self.worker.configured[KEYS[1]], "fr")
        self.assertEqual(self.backend.calls, [("set", KEYS[1], "en")])

    def test_restart_failure_refresh_cannot_adopt_external_fingerprint_for_confirmation(self):
        self.send()
        def timeout_with_external_change():
            self.backend.calls.append(("restart",))
            self.backend.hash += 1
            raise worker.Failure("command_timeout")
        self.backend.restart = timeout_with_external_change
        self.advance()
        self.assertTrue(self.worker.restart_guard)
        self.backend.pid += 1
        self.advance()
        self.assertFalse(self.worker.restart_guard)
        self.assertEqual(self.output[-1]["settingsError"], "config_conflict")
        self.assertEqual(self.output[-1]["applied"], {})
        self.assertEqual(self.output[-1]["pending"], {})
        self.assertFalse(self.output[-1]["settingsAvailable"])
        self.advance()
        self.assertTrue(self.worker.settings)
        self.advance(60)
        self.assertEqual(self.backend.calls, [("set", KEYS[1], "en"), ("restart",)])

    def test_slow_successful_restart_deadline_retains_fence_until_confirmation(self):
        self.send()
        def slow_restart():
            self.backend.calls.append(("restart",))
        self.backend.restart = slow_restart
        self.advance()
        self.assertEqual(self.output[-1]["settingsError"], "")
        self.assertEqual(self.output[-1]["inFlight"], [KEYS[1]])
        self.advance(21)
        self.assertEqual(self.output[-1]["settingsError"], "restart_unconfirmed")
        self.assertEqual(self.output[-1]["error"], "restart_unconfirmed")
        self.assert_set_lockout()
        self.backend.pid += 1
        self.advance()
        self.assertEqual(self.output[-1]["settingsError"], "")
        self.assertEqual(self.output[-1]["error"], "")
        self.assertEqual(self.output[-1]["inFlight"], [])
        self.assertEqual(self.worker.applied[KEYS[1]], "en")
        self.assertEqual(self.backend.calls.count(("restart",)), 1)

    def test_failed_apply_and_readback_rediscover_without_replaying(self):
        self.send()
        self.backend.fail_set = KEYS[1]
        read_config = self.backend.read_config
        reads = []
        def failed_refresh():
            reads.append(True)
            if len(reads) > 1:
                raise worker.Failure("config_readback")
            return read_config()
        self.backend.read_config = failed_refresh
        self.advance()
        self.assertEqual(self.worker.configured, {})
        self.assertFalse(self.worker.settings)
        self.assertEqual(self.worker.pending, {})
        self.assertEqual(self.worker.retry_discovery, 0)
        self.assertEqual(self.output[-1]["inFlight"], [])
        self.assertEqual(self.output[-1]["settingsError"], "command_failed")
        self.assertIn(("config_readback", "config_readback"), self.logs)
        with self.assertRaisesRegex(worker.Failure, "^choice_unavailable$"):
            self.send(value="fr")
        self.backend.read_config = read_config
        self.backend.fail_set = None
        self.advance()
        self.assertTrue(self.worker.settings)
        self.assertEqual(self.worker.configured, self.backend.config)
        self.advance(60)
        self.assertEqual(self.backend.calls, [("set", KEYS[1], "en")])
        self.send(value="fr")
        self.advance()
        self.advance()
        self.assertEqual(self.worker.applied[KEYS[1]], "fr")

    def test_activity_requeue_with_failed_readback_surfaces_failure_and_recovers_discovery(self):
        self.send()
        read_config = self.backend.read_config
        def unreadable():
            raise worker.Failure("config_readback")
        def become_active_and_unreadable():
            self.backend.state = "recording"
            self.backend.read_config = unreadable
        self.backend.on_set = become_active_and_unreadable
        self.advance()
        self.assertFalse(self.worker.settings)
        self.assertEqual(self.worker.pending, {})
        self.assertEqual(self.worker.configured, {})
        self.assertEqual(self.worker.retry_discovery, 0)
        self.assertEqual(self.output[-1]["settingsError"], "config_readback")
        self.assertEqual(self.output[-1]["inFlight"], [])
        self.backend.read_config = read_config
        self.backend.on_set = None
        self.advance()
        self.assertTrue(self.worker.settings)
        self.assertEqual(self.worker.configured[KEYS[1]], "en")
        self.backend.state = "idle"
        self.advance(60)
        self.assertEqual(self.backend.calls, [("set", KEYS[1], "en")])

    def test_timer_requires_observed_idle_to_recording(self):
        self.backend.state = "recording"
        attached = worker.Worker(self.backend, self.output.append, lambda *_: None, lambda: self.now)
        attached.tick()
        self.assertIsNone(self.output[-1]["elapsed"])
        self.worker.tick()
        self.advance(3)
        self.assertEqual(self.output[-1]["elapsed"], 3)
        self.backend.fail_observe = True
        self.advance()
        self.assertIsNone(self.output[-1]["elapsed"])
        self.backend.fail_observe = False
        self.advance()
        self.assertIsNone(self.output[-1]["elapsed"])
        self.backend.state = "transcribing"
        self.advance()
        self.assertIsNone(self.output[-1]["elapsed"])

    def test_unsupported_settings_keep_status_and_record_usable(self):
        self.backend.discovery_failure = True
        self.advance(31)
        self.assertFalse(self.worker.settings)
        self.assertEqual(self.worker.state, "idle")
        self.send("start")
        self.advance()
        self.assertEqual(self.backend.calls, [("record", "start")])

    def test_missing_binary_quiet_and_inert(self):
        absent = worker.Worker(None, self.output.append, lambda *_: self.fail("missing tool must be quiet"))
        absent.tick()
        absent.accept({"version": 1, "op": "start", "id": 1, "expires": 10000})
        self.assertFalse(self.output[-1]["available"])
        self.assertFalse(self.output[-1]["settingsAvailable"])


class ParserTests(unittest.TestCase):
    def test_parakeet_inventory_streaming_filter_and_no_language_key(self):
        result = worker.capabilities(parakeet_schema(), parakeet_models(), [{"name": "default"}])
        self.assertEqual(set(result[1]), set(worker.ENGINE_KEYS["parakeet"]))
        self.assertEqual(result[2]["parakeet.model"], ["parakeet-unified-en-0.6b"])
        result = worker.capabilities(parakeet_schema(False), parakeet_models(), [])
        self.assertEqual(result[2]["parakeet.model"],
                         ["parakeet-unified-en-0.6b", "parakeet-tdt-0.6b-v3", "custom-streaming"])
        with self.assertRaises(worker.Failure):
            worker.capabilities(parakeet_schema("true"), parakeet_models(), [])

    def test_schema_filters_secrets_and_uninstalled_models(self):
        result = worker.capabilities(schema(), models(), [{"name": "default"}])
        self.assertNotIn("DO_NOT_FORWARD_FIXTURE", repr(result))
        self.assertEqual(result[2][KEYS[0]], ["base.en", "small"])

    def test_capability_gates(self):
        for field, value in (("schema_version", 2), ("voxtype_version", "0.7.5"), ("engine", "parakeet")):
            document = schema()
            document[field] = value
            with self.assertRaises(worker.Failure):
                worker.capabilities(document, models(), [])
        document = schema()
        document["keys"][0]["restart_required"] = False
        with self.assertRaises(worker.Failure):
            worker.capabilities(document, models(), [])

    def test_request_whitelist_rejects_extra_fields_and_injection(self):
        valid = {"version": 1, "op": "set", "id": 1, "engine": "whisper", "key": KEYS[1], "value": "en"}
        for change in ({"key": "whisper.remote_api_key"}, {"value": "en\nrecord start"},
                       {"value": "x" * 257}, {"id": True}, {"extra": True}, {"op": "restart"}):
            with self.assertRaises(worker.Failure):
                worker.request(valid | change)

    def test_status_accepts_alt_or_class_but_never_conflicting_idle(self):
        self.assertEqual(worker.status({"alt": "idle"}), "idle")
        self.assertEqual(worker.status({"class": "recording"}), "recording")
        self.assertEqual(worker.status({"alt": "new-state"}), "unknown")
        with self.assertRaises(worker.Failure):
            worker.status({"alt": "idle", "class": "recording"})


class SubprocessTests(unittest.TestCase):
    def test_parakeet_backend_uses_active_inventory_and_exact_read_write_allowlist(self):
        class FakeRunner:
            def __init__(self):
                self.calls = []
                self.document = parakeet_schema()

            def run(self, argv, timeout=3):
                self.calls.append(argv)
                args = argv[1:]
                if args[:1] == ["--config"]:
                    args = args[2:]
                if args == ["config", "schema", "--json"]:
                    return json.dumps(self.document)
                if args == ["info", "models", "--engine", "parakeet", "--json"]:
                    return json.dumps(parakeet_models())
                if args == ["info", "devices", "--json"]:
                    return '[{"name":"default"}]'
                if args[:2] == ["config", "get"]:
                    key = args[2]
                    value = self.document["engine"] if key == "engine" else next(
                        entry["value"] for entry in self.document["keys"] if entry["key"] == key)
                    return json.dumps({"key": key, "value": value})
                if args[:2] == ["config", "set"]:
                    return "Restart required"
                raise AssertionError(args)

        runner = FakeRunner()
        backend = worker.Backend(runner, "/fixture/voxtype")
        configured, _ = backend.discover()
        self.assertEqual(backend.read_config(), configured)
        before = list(runner.calls)
        for key, value in (("whisper.model", "base.en"), ("parakeet.language", "en"),
                           ("parakeet.model", "parakeet-tdt-0.6b-v3")):
            with self.assertRaisesRegex(worker.Failure, "config_key"):
                backend.set_config(key, value)
        self.assertEqual(runner.calls, before)
        backend.set_config("parakeet.model", "parakeet-unified-en-0.6b")
        self.assertEqual(runner.calls[-1], ["/fixture/voxtype", "--config", "/fixture/config.toml",
                                            "config", "set", "parakeet.model", "--", "parakeet-unified-en-0.6b"])
        runner.document["engine"] = "whisper"
        with self.assertRaisesRegex(worker.Failure, "config_conflict"):
            backend.read_config()
        runner.document["engine"] = "parakeet"
        runner.document["keys"][-1]["value"] = False
        with self.assertRaisesRegex(worker.Failure, "config_conflict"):
            backend.read_config()

    def test_sigterm_reaps_inflight_fake_cli(self):
        with tempfile.TemporaryDirectory(prefix="dictation-shutdown-", dir=PANEL / "tests") as directory:
            root = Path(directory)
            executable = root / "voxtype"
            executable.write_text("#!" + sys.executable + "\n" +
                                  "import os,pathlib,time\n"
                                  "pathlib.Path(__file__).with_name('child-pid').write_text(str(os.getpid()))\n"
                                  "time.sleep(30)\n")
            executable.chmod(0o700)
            with subprocess.Popen([sys.executable, "-B", str(PANEL / "dictation_worker.py"), "--enabled"],
                                  stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                  env=os.environ | {"PATH": directory}) as process:
                try:
                    deadline = time.monotonic() + 3
                    while not (root / "child-pid").exists() and time.monotonic() < deadline:
                        time.sleep(.01)
                    self.assertTrue((root / "child-pid").exists())
                    child = int((root / "child-pid").read_text())
                    process.terminate()
                    process.communicate(timeout=3)
                    self.assertEqual(process.returncode, 0)
                    self.assertFalse(Path(f"/proc/{child}").exists())
                finally:
                    if process.poll() is None:
                        process.kill()
                        process.wait()

    def test_restart_uses_only_injected_systemctl_runner_and_matches_daemon_pid(self):
        class FakeRunner:
            def __init__(self):
                self.calls = []

            def run(self, argv, timeout=3):
                self.calls.append((argv, timeout))
                return "ActiveState=active\nMainPID=1234\n"

        with tempfile.TemporaryDirectory(prefix="dictation-service-", dir=PANEL / "tests") as directory:
            runner = FakeRunner()
            backend = worker.Backend(runner, "/nonexistent/voxtype")
            backend.runtime = Path(directory)
            backend.service_context = lambda _pid: None
            (backend.runtime / "voxtype.lock").write_text("1234")
            self.assertEqual(backend.service_pid(), 1234)
            backend.restart()
            self.assertEqual(runner.calls[-1], (["systemctl", "--user", "restart", "voxtype.service"], 10))
            (backend.runtime / "voxtype.lock").write_text("4321")
            with self.assertRaisesRegex(worker.Failure, "service_identity"):
                backend.service_pid()

    def test_parent_loss_stops_before_launch(self):
        runner = worker.Runner(parent=-1)
        with self.assertRaises(worker.Shutdown):
            runner.run(["/must/not/launch"])

    def test_runner_timeout_and_output_limit_reap_fake_children(self):
        runner = worker.Runner()
        for source, code in (("import time; time.sleep(5)", "command_timeout"),
                             ("print('x' * 300000)", "command_output_limit"),
                             ("import sys; print('PRIVATE_FIXTURE', file=sys.stderr); sys.exit(4)", "command_failed")):
            with self.assertRaisesRegex(worker.Failure, code) as result:
                runner.run([sys.executable, "-B", "-c", source], timeout=.15)
            self.assertNotIn("PRIVATE_FIXTURE", str(result.exception))

    def test_disabled_cli_does_nothing_and_missing_executable_is_quiet(self):
        result = subprocess.run([sys.executable, "-B", str(PANEL / "dictation_worker.py")],
                                capture_output=True, timeout=3, env=os.environ | {"PATH": "/nonexistent"})
        self.assertEqual((result.returncode, result.stdout, result.stderr), (0, b"", b""))
        with subprocess.Popen([sys.executable, "-B", str(PANEL / "dictation_worker.py"), "--enabled"],
                              stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                              env=os.environ | {"PATH": "/nonexistent"}) as process:
            try:
                # stdin remains open long enough for the initial quiet availability snapshot.
                import selectors
                with selectors.DefaultSelector() as poll:
                    poll.register(process.stdout, selectors.EVENT_READ)
                    self.assertTrue(poll.select(3))
                value = json.loads(process.stdout.readline())
                self.assertFalse(value["available"])
                process.terminate()
                _, stderr = process.communicate(timeout=3)
                self.assertEqual(stderr, b"")
            finally:
                if process.poll() is None:
                    process.kill()
                    process.wait()

    def test_fake_executable_config_contract_and_meeting_fail_closed(self):
        with tempfile.TemporaryDirectory(prefix="dictation-fixture-", dir=PANEL / "tests") as directory:
            root = Path(directory)
            fixture = root / "voxtype"
            document = schema()
            document["config_path"] = str(root / "config.toml")
            fixture.write_text("#!" + sys.executable + "\n" + '''import json, pathlib, sys
root = pathlib.Path(__file__).parent
args = sys.argv[1:]
with (root / 'calls').open('a') as log:
    log.write(json.dumps(args) + '\\n')
if args[:1] == ['--config']:
    assert args[1] == str(root / 'config.toml')
    args = args[2:]
config = json.loads((root / 'values').read_text())
if args == ['config', 'schema', '--json']:
    print((root / 'schema').read_text())
elif args == ['info', 'models', '--engine', 'whisper', '--json']:
    print((root / 'models').read_text())
elif args == ['info', 'devices', '--json']:
    print('[{"name":"default","default":true}]')
elif args[:2] == ['config', 'get']:
    assert args[3:] == ['--json']
    value = 'whisper' if args[2] == 'engine' else config[args[2]]
    print(json.dumps(dict(key=args[2], value=value, file_value=value)))
elif args[:2] == ['config', 'set']:
    assert args[3] == '--'
    config[args[2]] = args[4]
    (root / 'values').write_text(json.dumps(config))
    (root / 'config.toml').write_text('changed')
    print('Restart required')
elif args == ['status', '--format', 'json']:
    print('{"alt":"idle","class":"idle"}')
elif args == ['meeting', 'status']:
    print("No meeting currently in progress.\\n\\nUse 'voxtype meeting list' to see past meetings.")
else:
    sys.exit(2)
''')
            fixture.chmod(0o700)
            (root / "schema").write_text(json.dumps(document))
            (root / "models").write_text(json.dumps(models()))
            (root / "values").write_text(json.dumps(dict(zip(KEYS, ("base.en", "auto", "default", "type")))))
            (root / "config.toml").write_text("initial")
            backend = worker.Backend(worker.Runner(), str(fixture))
            backend.runtime = root
            configured, _ = backend.discover()
            self.assertEqual(backend.read_config(), configured)
            old = backend.fingerprint()
            backend.set_config(KEYS[1], "fr")
            self.assertEqual(backend.read_config()[KEYS[1]], "fr")
            self.assertNotEqual(old, backend.fingerprint())
            self.assertEqual(backend.observe(), "idle")
            self.assertTrue(backend.meeting_idle())
            for content in ("paused\nmeeting-id", "recording\nmeeting-id", "", "new-state"):
                (root / "meeting_state").write_text(content)
                self.assertFalse(backend.meeting_idle())
            calls = [json.loads(line) for line in (root / "calls").read_text().splitlines()]
            self.assertFalse(any(call[:2] == ["record", "start"] for call in calls))


if __name__ == "__main__":
    unittest.main()
