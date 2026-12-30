#!/usr/bin/env python3
"""Async Unix socket transport for resident panel capabilities."""

import argparse
import asyncio
import ctypes
import json
import logging
import os
from pathlib import Path
import re
import signal
import socket


LOG = logging.getLogger("harmony-panel-backend")
VERSION = 1
MAX_FRAME = 65536
MAX_CLIENTS = 4
MAX_PENDING = 8
IO_TIMEOUT = 2
REQUEST_TIMEOUT = 5


class ProtocolError(Exception):
    """The connection sent an invalid request frame."""


def reject_constant(_value):
    raise ValueError("non-JSON number")


async def read_request(reader, previous_id):
    # An idle connection has no deadline. A started frame does.
    first = await reader.read(1)
    if not first:
        return None
    try:
        if first == b"\n":
            raise ValueError("empty frame")
        async with asyncio.timeout(IO_TIMEOUT):
            frame = first + await reader.readuntil(b"\n")
        if len(frame) > MAX_FRAME:
            raise ValueError("frame too large")
        request = json.loads(frame.decode("utf-8"), parse_constant=reject_constant)
    except (ValueError, RecursionError, asyncio.LimitOverrunError, asyncio.IncompleteReadError) as error:
        raise ProtocolError("invalid request frame") from error
    if (not isinstance(request, dict)
            or type(request.get("version")) is not int or request["version"] != VERSION
            or type(request.get("id")) is not int or not previous_id < request["id"] <= 2147483647
            or not isinstance(request.get("operation"), str) or not request["operation"]
            or not isinstance(request.get("args"), dict)):
        raise ProtocolError("invalid request envelope")
    return request


def error_reply(request_id, code):
    return {"id": request_id, "ok": False, "error": code}


def encode_reply(reply):
    frame = (json.dumps(reply, allow_nan=False, separators=(",", ":")) + "\n").encode("utf-8")
    if len(frame) > MAX_FRAME:
        raise ValueError("reply too large")
    return frame


async def respond(writer, request, work, timeout):
    request_id = request["id"]
    operation = request["operation"]
    try:
        async with asyncio.timeout(timeout):
            result = await work
        if not isinstance(result, dict):
            raise TypeError("invalid handler result")
        frame = encode_reply({"id": request_id, "ok": True, "result": result})
    except NotImplementedError:
        frame = encode_reply(error_reply(request_id, "unknown_operation"))
    except TimeoutError:
        LOG.warning("request timed out: operation=%s id=%d", operation, request_id)
        await write_frame(writer, encode_reply(error_reply(request_id, "timeout")))
        writer.close()
        raise
    except Exception as error:
        # Exception messages can contain request data or credentials.
        LOG.error("request failed: operation=%s id=%d error_type=%s",
                  operation, request_id, type(error).__name__)
        frame = encode_reply(error_reply(request_id, "internal_error"))
    await write_frame(writer, frame)


async def write_frame(writer, frame):
    async with asyncio.timeout(IO_TIMEOUT):
        writer.write(frame)
        await writer.drain()


async def connection(reader, writer, operations, sessions=None):
    pending = {}
    previous_id = 0
    handlers = {}
    ordered = asyncio.Lock()
    active = None

    async def serve_request(request):
        nonlocal active
        operation = request["operation"]
        prefix, _, name = operation.partition(".")
        try:
            if operation in operations:
                await respond(writer, request, operations[operation](request["args"]), REQUEST_TIMEOUT)
            elif sessions and prefix in sessions and name:
                # A fair lock preserves wire order while the reader watches for EOF.
                async with ordered:
                    if writer.is_closing() or active is not None:
                        return
                    factory, timeout = sessions[prefix]
                    if prefix not in handlers:
                        handlers[prefix] = factory()
                    message = {"id": request["id"], "operation": name, "args": request["args"]}
                    active = asyncio.create_task(asyncio.to_thread(handlers[prefix].dispatch, message))
                    await respond(writer, request, asyncio.shield(active), timeout)
                    active = None
            else:
                await write_frame(writer, encode_reply(error_reply(request["id"], "unknown_operation")))
        finally:
            pending.pop(request["id"])

    try:
        async with asyncio.TaskGroup() as requests:
            while not writer.is_closing() and (request := await read_request(reader, previous_id)) is not None:
                previous_id = request["id"]
                if len(pending) >= MAX_PENDING:
                    LOG.warning("too many pending requests: id=%d", previous_id)
                    await write_frame(writer, encode_reply(error_reply(previous_id, "busy")))
                    continue
                pending[previous_id] = requests.create_task(serve_request(request))
            # The peer disconnected. Don't keep work alive for replies it won't read.
            for task in pending.values():
                task.cancel()
    except* (OSError, TimeoutError, ProtocolError) as errors:
        for error in errors.exceptions:
            LOG.warning("connection closed: %s", str(error) or type(error).__name__)
    finally:
        writer.transport.abort()
        # Cancellation stops admission, not a thread already changing session state.
        try:
            if active is not None:
                await active
        finally:
            for handler in handlers.values():
                await asyncio.to_thread(handler.close)


async def serve(path, operations, stop, sessions=None):
    directory = path.parent.stat()
    if not path.is_absolute() or directory.st_uid != os.getuid() or directory.st_mode & 0o077:
        raise ValueError("socket path must be absolute and inside a private, user-owned directory")
    clients = {}

    def finished(task):
        clients.pop(task)
        if not task.cancelled() and (error := task.exception()) is not None:
            LOG.error("connection failed: error_type=%s", type(error).__name__)

    def accept(reader, writer):
        if stop.is_set() or len(clients) >= MAX_CLIENTS:
            if not stop.is_set():
                LOG.warning("connection rejected: client limit reached")
            writer.transport.abort()
            return
        task = asyncio.create_task(connection(reader, writer, operations, sessions))
        clients[task] = writer
        task.add_done_callback(finished)

    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as listener:
        # Passing a path to start_unix_server would unlink an existing socket.
        listener.bind(str(path))
        owned = path.lstat()
        try:
            path.chmod(0o600)
            server = await asyncio.start_unix_server(accept, sock=listener, limit=MAX_FRAME,
                                                     start_serving=False)
            try:
                await server.start_serving()
                LOG.info("listening on %s", path)
                print('{"ready":true}', flush=True)
                await stop.wait()
            finally:
                stop.set()
                server.close()
                for writer in clients.values():
                    writer.transport.abort()
                await asyncio.gather(*clients, return_exceptions=True)
                await server.wait_closed()
        finally:
            try:
                current = path.lstat()
                if os.path.samestat(owned, current):
                    path.unlink()
            except FileNotFoundError:
                pass


async def run(path, screenshot):
    stop = asyncio.Event()
    asyncio.get_running_loop().add_signal_handler(signal.SIGTERM, stop.set)
    guardian = screenshot.GUARDIAN
    listener = asyncio.create_task(serve(path, {}, stop, {"screenshot": (screenshot.Session, 30)}))
    try:
        while not listener.done():
            if guardian.failed or os.waitpid(guardian.pid, os.WNOHANG)[0]:
                raise RuntimeError("Screenshot guardian exited")
            await asyncio.wait([listener], timeout=1)
    finally:
        stop.set()
        await listener


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("socket", type=Path, help="unused socket path in a private directory")
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="harmony-panel-backend: %(levelname)s %(message)s")
    try:
        import screenshot_handler as screenshot
        if args.socket.parent != screenshot.runtime_directory() or not re.fullmatch(
                r"harmony-panel-[A-Za-z0-9_-]+\.sock", args.socket.name):
            raise ValueError("invalid panel socket path")
        parent = os.getppid()
        if ctypes.CDLL(None).prctl(1, signal.SIGTERM) != 0:
            raise RuntimeError("cannot monitor parent exit")
        if os.getppid() != parent:
            return 0
        screenshot.GUARDIAN = screenshot.Guardian()
        try:
            asyncio.run(run(args.socket, screenshot))
        finally:
            screenshot.GUARDIAN.close()
    except KeyboardInterrupt:
        return 0
    except (OSError, ValueError, RuntimeError) as error:
        LOG.error("server failed: %s", error)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
