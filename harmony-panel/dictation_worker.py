#!/usr/bin/env python3
"""One serialized Voxtype owner. Importing this module performs no I/O.

Only --enabled starts observation. Requests and snapshots are bounded JSON lines;
native stdout, stderr, schema and config contents never enter diagnostics.
"""

import hashlib
import json
import os
from pathlib import Path
import re
import selectors
import shutil
import signal
import subprocess
import sys
import time

KEYS = ("whisper.model", "whisper.language", "audio.device", "output.mode")
ENGINE_KEYS = {"whisper": KEYS, "parakeet": ("parakeet.model", "audio.device", "output.mode")}
# v1.1.0's model inventory has no streaming capability flag. Fail closed for
# unknown models, using the upstream cache-aware streaming compatibility list.
STREAMING_MODELS = {"parakeet-unified-en-0.6b"}
STATES = ("idle", "recording", "streaming", "transcribing", "stopped", "unknown")
MAX_BYTES = 262144
MAX_REQUEST = 4096
DEBOUNCE = 0.5


class Failure(Exception):
    """Message is a fixed diagnostic code, never native output."""


class Shutdown(BaseException):
    pass


def text(value):
    return (isinstance(value, str) and 0 < len(value) <= 256
            and not any(ord(c) < 32 or ord(c) == 127 for c in value))


def status(document):
    if not isinstance(document, dict):
        raise Failure("status_shape")
    value = document.get("alt", document.get("class"))
    if "alt" in document and "class" in document and document["alt"] != document["class"]:
        raise Failure("status_conflict")
    return value if isinstance(value, str) and value in STATES else "unknown"


def request(document):
    if (not isinstance(document, dict) or type(document.get("version")) is not int
            or document["version"] != 1):
        raise Failure("request_version")
    if type(document.get("id")) is not int or not 1 <= document["id"] <= 2147483647:
        raise Failure("request_id")
    op = document.get("op")
    if (op in ("start", "stop", "toggle") and set(document) == {"version", "id", "op", "expires"}
            and type(document["expires"]) is int and 0 < document["expires"] < 2**53):
        return document
    if (op == "set" and set(document) == {"version", "id", "op", "engine", "key", "value"}
            and isinstance(document.get("engine"), str) and document["engine"] in ENGINE_KEYS
            and document["key"] in ENGINE_KEYS[document["engine"]] and text(document["value"])):
        return document
    raise Failure("request_shape")


def capabilities(document, models, devices):
    """Project only approved fields; whole schema can contain remote_api_key."""
    if not isinstance(document, dict):
        raise Failure("schema_shape")
    version = re.fullmatch(r"1\.(\d+)\.(\d+)(?:\+[^\s]+)?", str(document.get("voxtype_version", "")))
    if (document.get("schema_version") != 1 or not version or int(version[1]) < 1
            or not isinstance(document.get("engine"), str) or document["engine"] not in ENGINE_KEYS):
        raise Failure("schema_unsupported")
    entries = document.get("keys")
    if not isinstance(entries, list) or len(entries) > 512:
        raise Failure("schema_keys")
    specs = {entry.get("key"): entry for entry in entries if isinstance(entry, dict)}
    engine = document["engine"]
    keys = ENGINE_KEYS[engine]
    if engine == "whisper" and specs.get("whisper.mode", {}).get("value") != "local":
        raise Failure("engine_unsupported")
    streaming = specs.get("parakeet.streaming", {}).get("value") if engine == "parakeet" else False
    if type(streaming) is not bool:
        raise Failure("schema_key_unsupported")
    for key in keys:
        spec = specs.get(key, {})
        expected_type = "dynamic_enum" if key in (keys[0], "audio.device") else "enum"
        if (spec.get("compiled") is not True or spec.get("restart_required") is not True
                or spec.get("type") != expected_type or not text(spec.get("value"))):
            raise Failure("schema_key_unsupported")
    if specs[keys[0]].get("source") != "models" or specs["audio.device"].get("source") != "devices":
        raise Failure("schema_source")
    try:
        installed = models["engines"][engine]["models"]
        choices = {
            keys[0]: [m["name"] for m in installed if m.get("installed") is True and not m.get("corrupt", False)
                      and (not streaming or m["name"] in STREAMING_MODELS)],
            "audio.device": [d["name"] for d in devices],
            "output.mode": specs["output.mode"]["choices"],
        }
        if engine == "whisper":
            choices["whisper.language"] = specs["whisper.language"]["choices"]
    except (KeyError, TypeError, AttributeError):
        raise Failure("inventory_shape") from None
    for values in choices.values():
        if not isinstance(values, list) or len(values) > 256 or not all(text(v) for v in values):
            raise Failure("inventory_values")
    if not set(choices[KEYS[3]]) <= {"type", "paste", "clipboard", "file"}:
        raise Failure("output_modes")
    path = document.get("config_path")
    if not isinstance(path, str) or not path.startswith("/") or len(path) > 4096:
        raise Failure("config_path")
    return path, {key: specs[key]["value"] for key in keys}, choices


class Runner:
    """Bound output while reading, reap children on timeout, signal or parent loss."""

    def __init__(self, parent=None):
        self.parent = os.getppid() if parent is None else parent

    def alive(self):
        if os.getppid() != self.parent:
            raise Shutdown()

    def run(self, argv, timeout=3):
        self.alive()
        try:
            child = subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                     stderr=subprocess.DEVNULL, start_new_session=True)
        except OSError:
            raise Failure("command_unavailable") from None
        output = bytearray()
        try:
            with selectors.DefaultSelector() as poll:
                poll.register(child.stdout, selectors.EVENT_READ)
                deadline = time.monotonic() + timeout
                while poll.get_map():
                    self.alive()
                    if time.monotonic() >= deadline:
                        raise Failure("command_timeout")
                    for key, _ in poll.select(0.1):
                        chunk = os.read(key.fd, 8192)
                        if not chunk:
                            poll.unregister(key.fd)
                        else:
                            output.extend(chunk)
                            if len(output) > MAX_BYTES:
                                raise Failure("command_output_limit")
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    raise Failure("command_timeout")
                try:
                    code = child.wait(timeout=remaining)
                except subprocess.TimeoutExpired:
                    raise Failure("command_timeout") from None
                if code:
                    raise Failure("command_failed")
            try:
                return output.decode("utf-8")
            except UnicodeError:
                raise Failure("command_encoding") from None
        finally:
            # Includes descendants retaining stdout after the direct child exits.
            try:
                os.killpg(child.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            child.wait()
            child.stdout.close()


class Backend:
    def __init__(self, runner, executable):
        self.runner, self.executable = runner, executable
        self.path = None
        self.engine = ""
        self.streaming = False
        self.runtime = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / "voxtype"

    def cli(self, *args, json_output=True, pinned=False):
        argv = [self.executable]
        if pinned:
            argv += ["--config", self.path]
        result = self.runner.run(argv + list(args))
        if not json_output:
            return result
        try:
            return json.loads(result)
        except (ValueError, RecursionError):
            raise Failure("command_json") from None

    def discover(self):
        schema = self.cli("config", "schema", "--json")
        engine = schema.get("engine") if isinstance(schema, dict) else None
        if not isinstance(engine, str) or engine not in ENGINE_KEYS:
            raise Failure("engine_unsupported")
        models = self.cli("info", "models", "--engine", engine, "--json")
        devices = self.cli("info", "devices", "--json")
        self.path, configured, choices = capabilities(schema, models, devices)
        self.engine = engine
        self.streaming = next((entry["value"] for entry in schema["keys"]
                               if entry.get("key") == "parakeet.streaming"), False) if engine == "parakeet" else False
        return configured, choices

    def observe(self):
        return status(self.cli("status", "--format", "json"))

    def meeting_idle(self):
        # v1.1.0 meeting status is text-only. Check the underlying file too:
        # its CLI treats an unreadable/empty file as idle, which is unsafe here.
        result = self.cli("meeting", "status", json_output=False)
        if result != "No meeting currently in progress.\n\nUse 'voxtype meeting list' to see past meetings.\n":
            if result.startswith(("Meeting Status: recording\n", "Meeting Status: paused\n")):
                return False
            raise Failure("meeting_status_unsupported")
        try:
            with (self.runtime / "meeting_state").open("rb") as source:
                value = source.read(4097)
        except FileNotFoundError:
            return True
        except OSError:
            raise Failure("meeting_read") from None
        return value.strip() == b"idle"

    def fingerprint(self):
        try:
            with open(self.path, "rb") as source:
                value = source.read(MAX_BYTES + 1)
            if len(value) > MAX_BYTES:
                raise Failure("config_limit")
            return hashlib.sha256(value).digest()
        except FileNotFoundError:
            return None
        except OSError:
            raise Failure("config_read") from None

    def read_config(self):
        result = {}
        engine = self.cli("config", "get", "engine", "--json", pinned=True)
        if not isinstance(engine, dict) or engine.get("value") != self.engine:
            raise Failure("config_conflict")
        if self.engine == "parakeet":
            streaming = self.cli("config", "get", "parakeet.streaming", "--json", pinned=True)
            if not isinstance(streaming, dict) or streaming.get("value") is not self.streaming:
                raise Failure("config_conflict")
        for key in ENGINE_KEYS[self.engine]:
            value = self.cli("config", "get", key, "--json", pinned=True)
            if not isinstance(value, dict) or value.get("key") != key or not text(value.get("value")):
                raise Failure("config_readback")
            result[key] = value["value"]
        return result

    def set_config(self, key, value):
        if (key not in ENGINE_KEYS.get(self.engine, ()) or not text(value)
                or key == "parakeet.model" and self.streaming and value not in STREAMING_MODELS):
            raise Failure("config_key")
        self.cli("config", "set", key, "--", value, json_output=False, pinned=True)

    def record(self, operation):
        if operation not in ("start", "stop"):
            raise Failure("record_operation")
        self.cli("record", operation, json_output=False)

    def service_pid(self):
        result = self.runner.run(["systemctl", "--user", "show", "voxtype.service",
                                  "--property=ActiveState", "--property=MainPID"])
        fields = dict(line.split("=", 1) for line in result.splitlines() if "=" in line)
        try:
            pid = int(fields.get("MainPID", "0"))
            daemon_pid = int((self.runtime / "voxtype.lock").read_text()[:32].strip())
        except (ValueError, OSError):
            raise Failure("service_identity") from None
        if fields.get("ActiveState") != "active" or pid <= 1 or pid != daemon_pid:
            raise Failure("service_identity")
        self.service_context(pid)
        return pid

    def service_context(self, pid):
        # A service override can point at another config or environment. Reject
        # that rather than claiming our readback is what this daemon loaded.
        try:
            args = (Path("/proc") / str(pid) / "cmdline").read_bytes().split(b"\0")[1:]
            environment = (Path("/proc") / str(pid) / "environ").read_bytes().split(b"\0")
            env = dict(entry.decode().split("=", 1) for entry in environment if b"=" in entry)
            args = [arg.decode() for arg in args if arg]
        except (OSError, ValueError, UnicodeError):
            raise Failure("service_context") from None
        explicit = None
        while args:
            arg = args.pop(0)
            if arg in ("daemon", "-q", "--quiet"):
                continue
            if arg in ("-c", "--config") and args:
                explicit = args.pop(0)
            elif arg.startswith("--config="):
                explicit = arg.split("=", 1)[1]
            else:
                raise Failure("service_arguments")
        if explicit is not None and explicit != self.path:
            raise Failure("service_config")
        relevant = {key for key in set(env) | set(os.environ)
                    if key.startswith("VOXTYPE_") or key in ("HOME", "XDG_CONFIG_HOME", "XDG_RUNTIME_DIR")}
        if any(env.get(key) != os.environ.get(key) for key in relevant):
            raise Failure("service_environment")

    def restart(self):
        self.runner.run(["systemctl", "--user", "restart", "voxtype.service"], timeout=10)


class Worker:
    def __init__(self, backend, emit, diagnostic, clock=time.monotonic, wall=time.time):
        self.backend, self.emit, self.diagnostic, self.clock = backend, emit, diagnostic, clock
        self.wall = wall
        self.available = backend is not None
        self.settings = False
        self.engine = ""
        self.state = "unknown"
        self.configured, self.applied, self.choices, self.pending = {}, {}, {}, {}
        self.fingerprint = None
        self.phase, self.error = "idle", ""
        self.settings_error = ""
        self.waiting_for = ""
        self.in_flight = []
        self.last_id = 0
        self.due = 0
        self.records = []
        self.awaiting = None
        self.stop_saw_active = False
        self.record_deadline = 0
        self.record_uncertain = False
        self.restart_guard = False
        self.needs_restart = False
        self.recording_since = None
        self.retry_discovery = 0
        self.last_diagnostic = None

    def fail(self, operation, failure):
        code = str(failure) if isinstance(failure, Failure) else "internal_failure"
        marker = (operation, code)
        if marker != self.last_diagnostic:
            self.diagnostic(operation, code)
            self.last_diagnostic = marker

    def publish(self, admission_error=""):
        elapsed = None
        if self.state in ("recording", "streaming") and self.recording_since is not None:
            elapsed = max(0, int(self.clock() - self.recording_since))
        waiting = ""
        if self.pending and self.phase == "queued":
            if self.state in ("unknown", "stopped"):
                waiting = "service"
            elif self.awaiting or self.state in ("recording", "streaming", "transcribing"):
                waiting = "dictation"
            elif self.record_uncertain:
                waiting = "service"
            else:
                waiting = self.waiting_for
        self.emit({"version": 1, "available": self.available, "settingsAvailable": self.settings,
                   "engine": self.engine,
                   "state": self.state, "elapsed": elapsed, "configured": self.configured,
                   "applied": self.applied, "choices": self.choices, "pending": self.pending,
                   "phase": self.phase, "error": self.error, "id": self.last_id,
                   "settingsError": self.settings_error, "waitingFor": waiting,
                   "inFlight": list(self.in_flight), "admissionError": admission_error})

    def reject(self, code):
        self.fail("request", Failure(code))
        self.publish(code)

    def accept(self, document):
        value = request(document)
        if value["id"] <= self.last_id:
            raise Failure("request_order")
        self.last_id = value["id"]
        if value["op"] == "set":
            key, desired = value["key"], value["value"]
            if self.in_flight:
                return self.reject("write_in_flight")
            if not self.available or not self.settings or value["engine"] != self.engine:
                return self.reject("choice_unavailable")
            cancel = (desired == self.configured[key] and not self.needs_restart
                      and not self.restart_guard)
            if desired not in self.choices.get(key, []) and not (cancel and key in self.pending):
                return self.reject("choice_unavailable")
            if cancel:
                self.pending.pop(key, None)
            else:
                self.pending[key] = desired
            self.error = self.settings_error = ""
            if not self.restart_guard:
                self.phase = "queued" if self.pending else "idle"
            if not self.pending:
                self.waiting_for = ""
            self.due = self.clock() + DEBOUNCE
        elif self.available:
            if len(self.records) >= 16:
                raise Failure("record_queue_limit")
            remaining = min(5, value["expires"] / 1000 - self.wall())
            self.records.append((value["op"], self.clock() + remaining))
        self.publish()

    def observe(self):
        previous = self.state
        try:
            self.state = self.backend.observe()
        except Failure as failure:
            self.state = "unknown"
            self.fail("status", failure)
        if self.state in ("unknown", "stopped"):
            self.applied = {}
        if self.state in ("recording", "streaming"):
            if previous == "idle":
                self.recording_since = self.clock()
            elif previous not in ("recording", "streaming"):
                self.recording_since = None
            self.record_uncertain = False
        else:
            self.recording_since = None
            if self.state == "idle" and previous in ("recording", "streaming", "transcribing"):
                self.record_uncertain = False
        if self.awaiting:
            if self.awaiting == "stop" and self.state in ("recording", "streaming"):
                self.stop_saw_active = True
            confirmed = (self.state in ("recording", "streaming") if self.awaiting == "start"
                         else self.state == "transcribing" or self.state == "idle" and self.stop_saw_active)
            if confirmed:
                self.awaiting = None
                self.record_uncertain = False
            elif self.clock() >= self.record_deadline:
                self.awaiting = None
                self.record_uncertain = True
                self.error = "record_unconfirmed"
                self.fail("record", Failure("record_unconfirmed"))

    def run_record(self):
        operation, expires = self.records.pop(0)
        if self.clock() >= expires:
            self.error = "record_expired"
            self.fail("record", Failure(self.error))
            return
        if operation == "toggle":
            operation = "start" if self.state == "idle" else "stop" if self.state in ("recording", "streaming") else ""
        if not operation or self.state in ("unknown", "stopped"):
            self.error = "record_unavailable"
            self.fail("record", Failure(self.error))
            return
        if ((operation == "start" and self.state != "idle")
                or (operation == "stop" and self.state == "transcribing")):
            return
        if operation == "stop" and self.state == "idle" and not self.record_uncertain:
            return
        try:
            self.stop_saw_active = self.state in ("recording", "streaming")
            self.backend.record(operation)
            self.awaiting = operation
            self.record_deadline = self.clock() + 3
            self.record_uncertain = True
            self.error = ""
        except Failure as failure:
            self.record_uncertain = True
            self.error = "record_unconfirmed"
            self.fail("record", failure)
        self.due = self.clock() + DEBOUNCE

    def apply(self):
        """No record dispatch can interleave with this transaction or restart."""
        wanted = dict(self.pending)
        try:
            if not self.backend.meeting_idle():
                self.phase = "queued"
                self.waiting_for = "meeting"
                return
            self.waiting_for = ""
            self.in_flight = list(wanted)
            self.phase = "applying"
            self.publish()
            pid = self.backend.service_pid()
            if self.backend.fingerprint() != self.fingerprint:
                raise Failure("config_conflict")
            before = self.backend.read_config()
            if before != self.configured:
                raise Failure("config_conflict")
            if not self.needs_restart and all(before[key] == value for key, value in wanted.items()):
                self.pending = {}
                self.phase = "idle"
                return
            for key, value in wanted.items():
                if self.backend.fingerprint() != self.fingerprint:
                    raise Failure("config_conflict")
                self.observe()
                if self.state != "idle" or not self.backend.meeting_idle():
                    raise Failure("activity_changed")
                if self.configured[key] != value:
                    # Set may have committed even if its response times out.
                    self.applied = {}
                    self.needs_restart = True
                    self.backend.set_config(key, value)
                    self.fingerprint = self.backend.fingerprint()
                    expected = dict(self.configured, **{key: value})
                    self.configured = self.backend.read_config()
                    if self.configured != expected:
                        raise Failure("config_readback")
                    self.publish()
            if self.backend.fingerprint() != self.fingerprint:
                raise Failure("config_conflict")
            self.observe()
            if self.state != "idle" or not self.backend.meeting_idle():
                raise Failure("activity_changed")
            self.applied = {}
            self.restart_guard = True
            self.old_pid = pid
            self.confirming_wanted = wanted
            # Recovery readback may become unavailable after the restart request.
            # Keep the verified transaction truth separate from published truth.
            self.confirming_config = dict(self.configured)
            self.confirming_fingerprint = self.fingerprint
            self.confirm_deadline = self.clock() + 20
            self.backend.restart()
            self.phase = "confirming"
            self.publish()
            # No second restart on a slow startup. Later ticks confirm readiness.
        except Failure as failure:
            self.phase = "queued" if str(failure) == "activity_changed" else "failed"
            self.error = self.settings_error = "" if str(failure) == "activity_changed" else str(failure)
            if str(failure) == "activity_changed" and self.state == "idle":
                self.waiting_for = "meeting"
            if str(failure) == "config_conflict":
                self.pending = {}
                self.retry_discovery = 0
            # A timed-out systemctl client does not cancel its systemd job.
            # Keep record/config dispatch fenced until read-only confirmation.
            if self.restart_guard:
                self.error = self.settings_error = "restart_unconfirmed"
            self.applied = {}
            self.fail("settings", failure)
            # Refresh disk truth after a partial write, without retrying mutations.
            try:
                if (str(failure) == "activity_changed"
                        and self.backend.fingerprint() != self.fingerprint):
                    raise Failure("config_conflict")
                self.configured = self.backend.read_config()
                fingerprint = self.backend.fingerprint()
                if str(failure) == "activity_changed" and fingerprint != self.fingerprint:
                    raise Failure("config_conflict")
                self.fingerprint = fingerprint
            except Failure as read_failure:
                self.configured = {}
                self.settings = False
                self.pending = {}
                self.retry_discovery = 0
                if str(failure) == "activity_changed":
                    self.phase = "failed"
                    self.error = self.settings_error = str(read_failure)
                    if str(read_failure) == "config_conflict":
                        self.needs_restart = False
                self.fail("config_readback", read_failure)
        finally:
            if not self.restart_guard:
                self.in_flight = []

    def confirm(self):
        try:
            pid = self.backend.service_pid()
            if pid == self.old_pid or self.state != "idle":
                raise Failure("restart_unconfirmed")
            if self.backend.fingerprint() != self.confirming_fingerprint:
                raise Failure("config_conflict")
            values = self.backend.read_config()
            if values != self.confirming_config or any(values[k] != v for k, v in self.confirming_wanted.items()):
                raise Failure("config_readback")
            self.observe()
            if self.backend.service_pid() != pid or self.state != "idle":
                raise Failure("restart_unconfirmed")
            self.applied = dict(values)
            self.restart_guard = False
            self.in_flight = []
            self.needs_restart = False
            self.pending = {k: v for k, v in self.pending.items() if values[k] != v}
            self.phase, self.error = "queued" if self.pending else "idle", ""
            self.settings_error = ""
        except Failure as failure:
            if str(failure) == "config_conflict":
                self.pending = {}
                self.applied = {}
                self.settings = False
                self.phase, self.error = "failed", "config_conflict"
                self.settings_error = "config_conflict"
                self.fail("restart", failure)
                # The restart may still be in flight. Release its fence only
                # after observing a new idle daemon, then rediscover disk truth.
                if pid != self.old_pid and self.state == "idle":
                    self.restart_guard = False
                    self.in_flight = []
                    self.needs_restart = False
                    self.retry_discovery = 0
                return
            if self.clock() >= self.confirm_deadline or str(failure) == "config_conflict":
                self.phase, self.error = "failed", "restart_unconfirmed"
                self.settings_error = "restart_unconfirmed"
                self.fail("restart", failure)

    def tick(self):
        if not self.available:
            self.publish()
            return
        self.observe()
        # External config changes cancel queued intentions, including common
        # audio/output keys. Never replay a request against a different engine.
        if self.pending and not self.restart_guard:
            try:
                if self.backend.fingerprint() != self.fingerprint:
                    self.pending = {}
                    self.applied = {}
                    self.needs_restart = False
                    self.phase, self.error = "failed", "config_conflict"
                    self.settings_error = "config_conflict"
                    self.retry_discovery = 0
                    self.fail("settings", Failure("config_conflict"))
            except Failure as failure:
                self.settings = False
                self.error = self.settings_error = str(failure)
                self.fail("config_readback", failure)
                self.publish()
                return
        if self.restart_guard:
            self.confirm()
        elif self.records and not self.awaiting:
            self.run_record()
        elif not self.pending and not self.awaiting and self.clock() >= self.retry_discovery:
            self.retry_discovery = self.clock() + 30
            try:
                configured, choices = self.backend.discover()
                fingerprint = self.backend.fingerprint()
                if configured != self.configured or fingerprint != self.fingerprint:
                    self.applied = {}
                self.configured = configured
                self.choices = choices
                self.engine = self.backend.engine
                self.fingerprint = fingerprint
                self.settings = True
            except Failure as failure:
                self.settings = False
                self.error = self.settings_error = str(failure)
                self.fail("capabilities", failure)
        elif (self.pending and self.phase == "queued" and self.clock() >= self.due
              and self.state == "idle" and not self.awaiting and not self.record_uncertain):
            self.apply()
        self.publish()


def main():
    if sys.argv[1:] != ["--enabled"]:
        return 0
    runner = Runner()

    def terminate(*_args):
        raise Shutdown()

    for signum in (signal.SIGTERM, signal.SIGINT):
        signal.signal(signum, terminate)

    def emit(value):
        line = json.dumps(value, ensure_ascii=True, separators=(",", ":"))
        if len(line) > MAX_BYTES:
            raise Failure("snapshot_limit")
        print(line, flush=True)

    def diagnostic(operation, code):
        print(json.dumps({"operation": operation, "error": code}), file=sys.stderr, flush=True)

    executable = shutil.which("voxtype")
    worker = Worker(Backend(runner, executable) if executable else None, emit, diagnostic)
    buffer = b""
    next_tick = 0
    try:
        with selectors.DefaultSelector() as poll:
            poll.register(sys.stdin, selectors.EVENT_READ)
            while True:
                runner.alive()
                for key, _ in poll.select(max(0, min(0.25, next_tick - time.monotonic()))):
                    chunk = os.read(key.fd, MAX_REQUEST)
                    if not chunk:
                        return 0
                    buffer += chunk
                    while b"\n" in buffer:
                        line, buffer = buffer.split(b"\n", 1)
                        if len(line) > MAX_REQUEST:
                            raise Failure("request_limit")
                        try:
                            document = json.loads(line)
                            worker.accept(document)
                            if document["op"] != "set":
                                next_tick = 0
                        except (ValueError, RecursionError, Failure) as failure:
                            worker.fail("request", failure)
                    if len(buffer) > MAX_REQUEST:
                        raise Failure("request_limit")
                if time.monotonic() >= next_tick:
                    worker.tick()
                    interval = (5 if not worker.available else .25 if worker.records or worker.awaiting
                                else .5 if worker.state in ("recording", "streaming", "transcribing") else 1)
                    next_tick = time.monotonic() + interval
    except (Shutdown, BrokenPipeError):
        return 0
    except Exception as failure:
        worker.fail("worker", failure)
        return 1


if __name__ == "__main__":
    sys.exit(main())
