#!/usr/bin/env python3
"""Resident Mako/systemd and notification metadata bridges over JSON lines.

One bounded worker serializes reads and explicit desired-state actions. Gio's
main context owns subscriptions, stdin, reconnects, and published state. Importing
this module does not connect to services. External CLI helpers remain independent.
"""

from concurrent.futures import ThreadPoolExecutor
import functools
import json
import os
import re
import signal
import subprocess
import sys
import threading
import time

DBUS = "org.freedesktop.DBus"
PROPERTIES = DBUS + ".Properties"
MAKO = "fr.emersion.Mako"
MAKO_PATH = "/fr/emersion/Mako"
SYSTEMD = "org.freedesktop.systemd1"
MANAGER = SYSTEMD + ".Manager"
UNIT = SYSTEMD + ".Unit"
SYSTEMD_PATH = "/org/freedesktop/systemd1"
SERVICE = "hypridle.service"
MODE = "do-not-disturb"
CALL_TIMEOUT_MS = 2000
MAX_METADATA_REQUEST = 512


def log_failure(operation, error):
    print(json.dumps({"level": "warning", "operation": operation,
                      "error": str(error)}), file=sys.stderr, flush=True)


def sync_metadata(enabled, run=subprocess.run):
    # WirePlumber's dnd-mode.lua consumes this exact string-valued metadata key.
    try:
        run(["pw-metadata", "-n", "default", "0", "dnd-mode",
             "true" if enabled else "false"], check=True,
            stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, timeout=3)
    except subprocess.CalledProcessError as error:
        detail = (error.stderr or b"").decode(errors="replace").strip()[:1024]
        raise RuntimeError("pw-metadata: " + (detail or str(error))) from error


def read_metadata(run=subprocess.run):
    result = run(["pw-metadata", "-n", "default", "0", "dnd-mode"],
                 check=True, capture_output=True, timeout=3, text=True)
    values = re.findall(r"^update: id:0 key:'dnd-mode' value:'([^']*)' type:.*$",
                        result.stdout, re.MULTILINE)
    return bool(values and values[-1] == "true")


def metadata_error(error):
    detail = getattr(error, "stderr", None)
    if isinstance(detail, bytes):
        detail = detail.decode(errors="replace")
    return (detail or str(error)).strip() or type(error).__name__


def serve_metadata():
    # This mode is single-threaded. Do not use preexec_fn in the Gio monitor.
    from audio_mute_led import child_setup

    run = functools.partial(subprocess.run,
                            preexec_fn=functools.partial(child_setup, os.getpid()))
    print(json.dumps({"version": 1, "type": "ready"}), flush=True)
    while line := sys.stdin.buffer.readline(MAX_METADATA_REQUEST + 1):
        try:
            if len(line) > MAX_METADATA_REQUEST or not line.endswith(b"\n"):
                raise ValueError("invalid frame length")
            request = json.loads(line)
            if not isinstance(request, dict):
                raise ValueError("expected a request object")
            request_id, version, op = request.get("id"), request.get("version"), request.get("op")
            if (type(version) is not int or version != 1 or type(request_id) is not int
                    or not 0 < request_id <= 2147483647
                    or op not in ("get", "set")
                    or (op == "set" and type(request.get("enabled")) is not bool)
                    or (op == "get" and "enabled" in request)):
                raise ValueError("invalid metadata request")
        except (ValueError, RecursionError) as error:
            log_failure("dnd_metadata_request", error)
            return 2

        reply = {"version": 1, "id": request_id, "op": op, "ok": True}
        try:
            if op == "get":
                reply["enabled"] = read_metadata(run)
            else:
                sync_metadata(request["enabled"], run)
        except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
            reply.update(ok=False, error=metadata_error(error)[:256])
        print(json.dumps(reply), flush=True)
    return 0


class Backend:
    def __init__(self, kind, call, wait_job, metadata=sync_metadata):
        self.kind, self.call, self.wait_job = kind, call, wait_job
        self.metadata = metadata
        self.subscribed = False

    def modes(self):
        result = self.call(MAKO_PATH, MAKO, "ListModes")[0]
        if not isinstance(result, list) or any(not isinstance(x, str) for x in result):
            raise ValueError("Invalid Mako modes")
        return result

    def read(self):
        if self.kind == "dnd":
            return MODE in self.modes()
        if not self.subscribed:
            self.call(SYSTEMD_PATH, MANAGER, "Subscribe")
            self.subscribed = True
        path = self.call(SYSTEMD_PATH, MANAGER, "GetUnit", "(s)", (SERVICE,))[0]
        properties = self.call(path, PROPERTIES, "GetAll", "(s)", (UNIT,))[0]
        if (properties.get("LoadState") != "loaded"
                or properties.get("ActiveState") not in ("active", "inactive")):
            raise ValueError("hypridle missing, failed, or transitioning")
        return properties["ActiveState"] == "inactive"

    def set_enabled(self, desired):
        if type(desired) is not bool:
            raise ValueError("Expected boolean desired state")
        current = self.read()  # Unknown service state never becomes a blind write.
        if self.kind == "dnd":
            modes = self.modes()  # Preserve unrelated modes from the latest read.
            if (MODE in modes) != desired:
                modes = [mode for mode in modes if mode != MODE]
                if desired:
                    modes.append(MODE)
                self.call(MAKO_PATH, MAKO, "SetModes", "(as)", (modes,))
        elif current != desired:
            job = self.call(SYSTEMD_PATH, MANAGER,
                            "StopUnit" if desired else "StartUnit",
                            "(ss)", (SERVICE, "replace"))[0]
            self.wait_job(job)

    def collect(self, desired=None):
        action_error = ""
        if desired is not None:
            try:
                self.set_enabled(desired)
            except Exception as error:
                log_failure(self.kind + "_set", error)
                action_error = "Change failed: " + str(error)
        try:
            enabled = self.read()
            status_error = ""
        except Exception as error:
            log_failure(self.kind + "_read", error)
            enabled, status_error = None, "Status unavailable: " + str(error)
        if desired is not None:
            if enabled is not desired:
                action_error = (action_error + " Change was not confirmed.").strip()
            if self.kind == "dnd" and enabled is not None:
                try:
                    self.metadata(enabled)
                except Exception as error:
                    log_failure("dnd_metadata", error)
                    action_error = (action_error + " PipeWire DND metadata sync failed.").strip()
        return enabled, status_error, action_error


class Monitor:
    def __init__(self, kind, gio, glib, glib_unix):
        self.kind, self.gio, self.glib, self.glib_unix = kind, gio, glib, glib_unix
        self.name = "org.freedesktop.Notifications" if kind == "dnd" else SYSTEMD
        self.loop = glib.MainLoop()
        self.executor = ThreadPoolExecutor(max_workers=1)
        self.bus = None
        self.owner = ""
        self.generation = 0
        self.cancel = gio.Cancellable()
        self.connecting = None
        self.connect_timeout = None
        self.subscriptions = []
        self.backend = None
        self.active = False
        self.desired = None
        self.dirty = False
        self.enabled = None
        self.error = "Connecting to service"
        self.action_error = ""
        self.action = False
        self.request_id = 0
        self.stopped = False
        self.retry = None
        self.delay = 1
        self.sources = []
        self.input = b""
        self.jobs = {}
        self.condition = threading.Condition()

    def emit(self):
        try:
            print(json.dumps({"enabled": self.enabled, "error": self.error,
                              "actionError": self.action_error,
                              "requestId": self.request_id,
                              "busy": self.action or self.desired is not None}), flush=True)
        except BrokenPipeError:
            self.stop()
            # Prevent Python's final buffered flush from raising a second error.
            fd = os.open(os.devnull, os.O_WRONLY)
            try:
                os.dup2(fd, sys.stdout.fileno())
            finally:
                os.close(fd)

    def retry_later(self):
        if self.retry is None and not self.stopped:
            self.retry = self.glib.timeout_add_seconds(self.delay, self.recover)
            self.delay = min(30, self.delay * 2)

    def recover(self):
        self.retry = None
        if self.bus is None:
            self.connect()
        elif not self.owner:
            self.resolve_owner()
        else:
            self.request_refresh()
        return False

    def connect(self):
        if self.stopped or self.connecting is not None:
            return
        try:
            address = self.gio.dbus_address_get_for_bus_sync(self.gio.BusType.SESSION, None)
            self.connecting = self.gio.Cancellable()
            self.connect_timeout = self.glib.timeout_add(3000, self.cancel_connect)
            flags = (self.gio.DBusConnectionFlags.AUTHENTICATION_CLIENT
                     | self.gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION)
            self.gio.DBusConnection.new_for_address(
                address, flags, None, self.connecting, self.connected, None)
        except Exception as error:
            log_failure("bus_connect", error)
            self.clear_connect()
            self.retry_later()

    def cancel_connect(self):
        self.connect_timeout = None
        if self.connecting is not None:
            self.connecting.cancel()
        return False

    def clear_connect(self):
        if self.connect_timeout is not None:
            self.glib.source_remove(self.connect_timeout)
            self.connect_timeout = None
        self.connecting = None

    def connected(self, source, result, data):
        self.clear_connect()
        try:
            bus = self.gio.DBusConnection.new_for_address_finish(result)
            bus.set_exit_on_close(False)
            if self.stopped:
                bus.close(None, None, None)
                return
            self.bus = bus
            bus.connect("closed", self.bus_closed)
            self.subscriptions.append(bus.signal_subscribe(
                DBUS, DBUS, "NameOwnerChanged", "/org/freedesktop/DBus", self.name,
                self.gio.DBusSignalFlags.NONE, self.owner_changed, None))
            self.resolve_owner()
        except Exception as error:
            log_failure("bus_setup", error)
            self.retry_later()

    def resolve_owner(self):
        bus, generation = self.bus, self.generation
        if bus is None or self.stopped:
            return

        def finished(connection, result, data):
            try:
                owner = connection.call_finish(result).unpack()[0]
            except Exception as error:
                log_failure("service_owner", error)
                owner = ""
            if bus is self.bus and generation == self.generation and not self.stopped:
                self.set_owner(owner)

        bus.call(DBUS, "/org/freedesktop/DBus", DBUS, "GetNameOwner",
                 self.glib.Variant("(s)", (self.name,)), None,
                 self.gio.DBusCallFlags.NO_AUTO_START, CALL_TIMEOUT_MS,
                 self.cancel, finished, None)

    def owner_changed(self, bus, sender, path, interface, member, parameters, data):
        if bus is self.bus:
            self.set_owner(parameters.unpack()[2])

    def invalidate(self):
        self.generation += 1
        self.cancel.cancel()
        self.cancel = self.gio.Cancellable()
        with self.condition:
            self.jobs.clear()
            self.condition.notify_all()
        self.enabled = None
        self.error = "Service unavailable"
        if self.action or self.desired is not None:
            self.action_error = "Service disconnected during change; state not confirmed."
        self.desired = None
        self.action = False
        self.dirty = False
        self.backend = None

    def set_owner(self, owner):
        if owner == self.owner and self.backend is not None:
            return
        self.invalidate()
        if self.bus is not None:
            for subscription in self.subscriptions[1:]:
                self.bus.signal_unsubscribe(subscription)
            self.subscriptions = self.subscriptions[:1]
        self.owner = owner
        if owner and self.bus is not None:
            self.subscriptions.append(self.bus.signal_subscribe(
                owner, PROPERTIES, "PropertiesChanged", None, None,
                self.gio.DBusSignalFlags.NONE, self.changed, None))
            if self.kind == "idle":
                self.subscriptions.append(self.bus.signal_subscribe(
                    owner, MANAGER, None, SYSTEMD_PATH, None,
                    self.gio.DBusSignalFlags.NONE, self.changed, None))
            bus, generation, cancel = self.bus, self.generation, self.cancel

            def call(path, interface, method, signature=None, args=()):
                if self.stopped or generation != self.generation:
                    raise RuntimeError("Service owner changed")
                try:
                    value = bus.call_sync(owner, path, interface, method,
                                          self.glib.Variant(signature, args) if signature else None,
                                          None, self.gio.DBusCallFlags.NO_AUTO_START,
                                          CALL_TIMEOUT_MS, cancel).unpack()
                except self.glib.Error as error:
                    if (interface != MANAGER or method != "Subscribe"
                            or self.gio.DBusError.get_remote_error(error) != SYSTEMD + ".AlreadySubscribed"):
                        raise
                    # A prior subscription can outlive the Backend on this connection.
                    value = ()
                if self.stopped or generation != self.generation:
                    raise RuntimeError("Service owner changed")
                return value

            def wait_job(job):
                deadline = time.monotonic() + 10
                with self.condition:
                    while job not in self.jobs:
                        if self.stopped or generation != self.generation:
                            raise RuntimeError("Service owner changed")
                        remaining = deadline - time.monotonic()
                        if remaining <= 0:
                            raise TimeoutError("hypridle job completion timed out")
                        self.condition.wait(remaining)
                    result = self.jobs.pop(job)
                if result != "done":
                    raise RuntimeError("hypridle job " + result)

            def metadata(enabled):
                if self.stopped or generation != self.generation:
                    raise RuntimeError("Service owner changed before metadata sync")
                sync_metadata(enabled)

            self.backend = Backend(self.kind, call, wait_job, metadata)
            self.request_refresh()
        else:
            self.retry_later()
        self.emit()

    def bus_closed(self, bus, remote, error):
        if bus is not self.bus or self.stopped:
            return
        log_failure("bus_closed", error)
        self.bus = None
        self.subscriptions = []
        self.owner = ""
        self.invalidate()
        self.emit()
        self.retry_later()

    def changed(self, bus, sender, path, interface, member, parameters, data):
        if bus is not self.bus or sender != self.owner:
            return
        values = parameters.unpack()
        if interface == PROPERTIES:
            target, changed, invalidated = values
            relevant = ({"Modes"} if self.kind == "dnd" else {"LoadState", "ActiveState"})
            if self.kind == "dnd":
                if path != MAKO_PATH or target != MAKO:
                    return
            elif target != UNIT or path != SYSTEMD_PATH + "/unit/hypridle_2eservice":
                return
            if not relevant.intersection(set(changed) | set(invalidated)):
                return
        elif member == "JobRemoved":
            _, job, unit, result = values
            if unit != SERVICE:
                return
            with self.condition:
                # A completion can arrive before StartUnit/StopUnit's reply.
                self.jobs[job] = result
                if len(self.jobs) > 32:
                    del self.jobs[next(iter(self.jobs))]
                self.condition.notify_all()
        elif member in ("UnitNew", "UnitRemoved"):
            if values[0] != SERVICE:
                return
        else:
            return
        self.request_refresh()

    def request_refresh(self):
        self.dirty = True
        self.dispatch()

    def request(self, value):
        if (not isinstance(value, dict) or set(value) not in ({"enabled"}, {"enabled", "requestId"})
                or type(value["enabled"]) is not bool
                or type(value.get("requestId", 0)) is not int
                or value.get("requestId", 0) < 0):
            raise ValueError("Request requires boolean enabled and optional nonnegative integer requestId")
        self.request_id = value.get("requestId", 0)
        if self.enabled is None or self.backend is None:
            self.action_error = "Cannot change unknown service state."
            self.emit()
            return
        self.desired = value["enabled"]
        self.action_error = ""
        self.emit()
        self.dispatch()

    def dispatch(self):
        if self.active or self.backend is None or self.stopped:
            return
        desired = self.desired
        if desired is None and not self.dirty:
            return
        self.desired, self.dirty = None, False
        self.active = True
        self.action = desired is not None
        generation = self.generation
        self.emit()
        future = self.executor.submit(self.backend.collect, desired)
        future.add_done_callback(lambda completed: self.glib.idle_add(
            self.completed, generation, desired, completed))

    def completed(self, generation, desired, future):
        self.active = False
        if self.stopped:
            return False
        if generation == self.generation:
            self.action = False
            try:
                self.enabled, self.error, action_error = future.result()
                if desired is not None:
                    self.action_error = action_error
            except Exception as error:
                log_failure("worker", error)
                self.enabled, self.error = None, "Bridge operation failed"
                if desired is not None:
                    self.action_error = "Change failed; state not confirmed."
            if self.error:
                self.retry_later()
            else:
                self.delay = 1
                if self.retry is not None:
                    self.glib.source_remove(self.retry)
                    self.retry = None
            self.emit()
        self.dispatch()
        return False

    def stdin_ready(self, fd, condition):
        try:
            chunk = os.read(fd, 4096)
            if not chunk:
                self.stop()
                return True
            self.input += chunk
            if len(self.input) > 65536:
                raise ValueError("Request exceeds input limit")
            while b"\n" in self.input:
                line, self.input = self.input.split(b"\n", 1)
                try:
                    self.request(json.loads(line))
                except (ValueError, UnicodeError) as error:
                    log_failure("request", error)
                    self.action_error = "Invalid bridge request"
                    self.emit()
        except BlockingIOError:
            pass
        except (OSError, ValueError) as error:
            log_failure("stdin", error)
            self.stop()
        return True

    def stop(self, *args):
        self.stopped = True
        self.cancel.cancel()
        if self.connecting is not None:
            self.connecting.cancel()
        with self.condition:
            self.condition.notify_all()
        self.loop.quit()
        return True

    def run(self):
        try:
            self.emit()
            os.set_blocking(sys.stdin.fileno(), False)
            self.sources.append(self.glib_unix.fd_add_full(
                self.glib.PRIORITY_DEFAULT, sys.stdin.fileno(),
                self.glib.IO_IN | self.glib.IO_HUP | self.glib.IO_ERR,
                self.stdin_ready))
            self.sources.extend(self.glib_unix.signal_add(
                self.glib.PRIORITY_DEFAULT, sig, self.stop)
                for sig in (signal.SIGTERM, signal.SIGINT))
            self.connect()
            if not self.stopped:
                self.loop.run()
        finally:
            self.stop()
            self.executor.shutdown(wait=True, cancel_futures=True)
            for source in self.sources + [self.retry, self.connect_timeout]:
                if source is not None:
                    self.glib.source_remove(source)
            if self.bus is not None:
                for subscription in self.subscriptions:
                    self.bus.signal_unsubscribe(subscription)
                # Closing this private connection also drops systemd Subscribe.
                cancel = self.gio.Cancellable()
                timer = threading.Timer(2, cancel.cancel)
                timer.start()
                try:
                    self.bus.close_sync(cancel)
                except Exception as error:
                    log_failure("bus_close", error)
                finally:
                    timer.cancel()
                    timer.join()


def main():
    arguments = sys.argv[1:]
    if arguments == ["dnd-metadata", "--serve"]:
        try:
            return serve_metadata()
        except OSError as error:
            log_failure("dnd_metadata_listen", error)
            return 1
    if arguments in (["dnd-metadata", "get"], ["dnd-metadata", "set", "true"],
                     ["dnd-metadata", "set", "false"]):
        try:
            if arguments[1] == "set":
                sync_metadata(arguments[2] == "true")
            else:
                print(json.dumps({"enabled": read_metadata()}), flush=True)
        except Exception as error:
            print("pw-metadata: " + metadata_error(error)[:1024], file=sys.stderr)
            return 1
        return 0
    if sys.argv[1:] not in (["dnd"], ["idle"]):
        print("Usage: toggle_monitor.py dnd|idle | dnd-metadata {--serve|get|set true|false}",
              file=sys.stderr)
        return 2
    try:
        import gi
        gi.require_version("Gio", "2.0")
        gi.require_version("GLibUnix", "2.0")
        from gi.repository import Gio, GLib, GLibUnix
        Monitor(sys.argv[1], Gio, GLib, GLibUnix).run()
    except Exception as error:
        log_failure("monitor", error)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
