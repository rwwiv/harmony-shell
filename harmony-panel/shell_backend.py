#!/usr/bin/env python3
"""Critical child of the primary shell; no desktop actions at startup."""

import asyncio
import json
import os
from pathlib import Path
import signal
import sys
import tempfile
import time
import uuid

from system_monitor import Sampler

VERSION = 1
MAX_FRAME = 65536
LINK_DEADLINE = 5


class Backend:
    def __init__(self):
        self.epoch = uuid.uuid4().hex
        self.writer = None
        self.subscribed = False
        self.active = False
        self.changed = asyncio.Event()
        self.revision = 0
        self.data = None

    def send(self, writer, kind, **fields):
        frame = json.dumps(
            {"version": VERSION, "type": kind, **fields}, allow_nan=False, separators=(",", ":")
        ).encode() + b"\n"
        if len(frame) > MAX_FRAME:
            raise ValueError("oversized outgoing frame")
        if writer.is_closing() or writer.transport.get_write_buffer_size() + len(frame) > MAX_FRAME:
            writer.transport.abort()
            raise ConnectionError("client disconnected or output buffer full")
        writer.write(frame)

    def snapshot(self, writer):
        self.send(writer, "snapshot", capability="system.stats", epoch=self.epoch,
                  revision=self.revision, status="ready" if self.data is not None else "unavailable",
                  data=self.data)

    async def sample(self):
        sampler = Sampler()
        while True:
            self.changed.clear()
            sampler.set_active(self.active, time.monotonic())
            data = await asyncio.to_thread(sampler.sample, time.monotonic())
            if data is not None:
                self.revision += 1
                self.data = data
                if self.subscribed:
                    try:
                        self.snapshot(self.writer)
                    except ConnectionError as error:
                        print(f"operation=publish capability=system.stats error={error}", file=sys.stderr)
            try:
                await asyncio.wait_for(self.changed.wait(), sampler.delay(time.monotonic()))
            except TimeoutError:
                pass

    @staticmethod
    async def receive(reader):
        frame = await reader.readline()
        if not frame:
            return None
        if len(frame) > MAX_FRAME or not frame.endswith(b"\n"):
            raise ValueError("invalid frame length or delimiter")
        message = json.loads(frame.decode("utf-8"))
        if not isinstance(message, dict) or type(message.get("version")) is not int or message["version"] != VERSION:
            raise ValueError("invalid protocol version")
        return message

    def dispatch(self, writer, message):
        kind = message.get("type")
        request_id = message.get("id")
        if kind == "ping" and type(request_id) is int and 0 < request_id <= 2147483647:
            self.send(writer, "pong", id=request_id)
        elif kind == "subscribe" and message.get("capability") == "system.stats" and not self.subscribed:
            self.subscribed = True
            self.snapshot(writer)
        elif kind == "request" and type(request_id) is int and 0 < request_id <= 2147483647:
            self.request(writer, request_id, message)
        else:
            raise ValueError("unsupported message")

    def request(self, writer, request_id, message):
        args = message.get("args")
        deadline = message.get("timeoutMs")
        if (not self.subscribed or message.get("capability") != "system.stats"
                or message.get("operation") != "setActive"
                or type(deadline) is not int or not 0 < deadline <= 5000
                or not isinstance(args, dict) or type(args.get("active")) is not bool):
            self.send(writer, "reply", id=request_id, ok=False, error="invalid_request")
            return
        self.send(writer, "accepted", id=request_id)
        self.active = args["active"]
        self.changed.set()
        self.send(writer, "reply", id=request_id, ok=True, result={})

    async def client(self, reader, writer):
        if self.writer is not None:
            writer.transport.abort()
            return
        self.writer = writer
        try:
            hello = await asyncio.wait_for(self.receive(reader), LINK_DEADLINE)
            if hello is None:
                return
            if hello.get("type") != "hello":
                raise ValueError("handshake required")
            self.send(writer, "hello", epoch=self.epoch)
            while (message := await self.receive(reader)) is not None:
                self.dispatch(writer, message)
                await asyncio.wait_for(writer.drain(), LINK_DEADLINE)
        except (ValueError, OSError, TimeoutError, RecursionError) as error:
            # JSON decoder errors can contain input; never log the message itself.
            print(f"operation=read_client error={type(error).__name__}", file=sys.stderr, flush=True)
        finally:
            self.subscribed = False
            self.writer = None
            self.active = False
            self.changed.set()
            writer.transport.abort()


async def serve(path):
    loop = asyncio.get_running_loop()
    stop = asyncio.Event()
    parent = sys.stdin.fileno()

    def parent_pipe():
        # Only EOF is expected. An unexpected message also ends the lease.
        try:
            if os.read(parent, 1):
                print("operation=parent_pipe error=unexpected_input", file=sys.stderr, flush=True)
        except OSError as error:
            print(f"operation=parent_pipe error={error}", file=sys.stderr, flush=True)
        stop.set()
        loop.remove_reader(parent)

    loop.add_reader(parent, parent_pipe)
    loop.add_signal_handler(signal.SIGTERM, stop.set)
    backend = Backend()
    try:
        async with await asyncio.start_unix_server(backend.client, path=path, limit=MAX_FRAME):
            print(json.dumps({"path": str(path)}), flush=True)
            sampling = asyncio.create_task(backend.sample())
            stopping = asyncio.create_task(stop.wait())
            try:
                await asyncio.wait((sampling, stopping), return_when=asyncio.FIRST_COMPLETED)
                if sampling.done():
                    sampling.result()
            finally:
                if backend.writer is not None:
                    backend.writer.transport.abort()
                for task in (sampling, stopping):
                    task.cancel()
                await asyncio.gather(sampling, stopping, return_exceptions=True)
    finally:
        loop.remove_reader(parent)
        loop.remove_signal_handler(signal.SIGTERM)


def main():
    try:
        runtime = os.environ["XDG_RUNTIME_DIR"]
        if not Path(runtime).is_absolute():
            raise ValueError("XDG_RUNTIME_DIR must be absolute")
        with tempfile.TemporaryDirectory(prefix="harmony-backend-", dir=runtime) as root:
            asyncio.run(serve(Path(root) / "s"))
    except (OSError, ValueError, KeyError) as error:
        print(f"operation=backend error={error}", file=sys.stderr, flush=True)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
