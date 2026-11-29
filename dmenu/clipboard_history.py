"""Resident launcher clipboard provider, backed by stable cliphist IDs."""

import base64
import json
import os
import selectors
import subprocess
import sys
import time

TIMEOUT = 5
MAX_IMAGE_BYTES = 8 * 1024 * 1024
MAX_IMAGE_PIXELS = 16 * 1024 * 1024
MAX_THUMBNAILS = 64
PREVIEW_SECONDS = 2


def decode_preview(entry_id, deadline):
    """Read a capped payload; cancellation and every failure reap the child."""
    with subprocess.Popen(["cliphist", "decode", entry_id], stdin=subprocess.DEVNULL,
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as process:
        try:
            output = bytearray()
            with selectors.DefaultSelector() as selector:
                selector.register(process.stdout, selectors.EVENT_READ)
                while True:
                    remaining = deadline - time.monotonic()
                    if remaining <= 0 or not selector.select(remaining):
                        raise ValueError("preview deadline exceeded")
                    chunk = os.read(process.stdout.fileno(), min(65536, MAX_IMAGE_BYTES + 1 - len(output)))
                    if not chunk:
                        break
                    output.extend(chunk)
                    if len(output) > MAX_IMAGE_BYTES:
                        raise ValueError("preview payload exceeds limit")
            process.wait(timeout=max(0.001, deadline - time.monotonic()))
            if process.returncode:
                raise ValueError("preview decode failed")
            return bytes(output)
        finally:
            if process.poll() is None:
                try:
                    process.kill()
                except ProcessLookupError:
                    pass
            process.wait()


def thumbnail(data):
    """Only raster formats, bounded pixels/allocation, no original metadata or files."""
    from PySide6.QtCore import QBuffer, QIODevice, QSize, Qt
    from PySide6.QtGui import QImage, QImageReader, QPainter

    if len(data) > MAX_IMAGE_BYTES:
        raise ValueError("preview payload exceeds limit")
    # Do not let Qt probe vector/other plugins for arbitrary binary clipboard data.
    signatures = ((b"\x89PNG\r\n\x1a\n", b"png"), (b"\xff\xd8\xff", b"jpeg"),
                  (b"GIF87a", b"gif"), (b"GIF89a", b"gif"), (b"BM", b"bmp"),
                  (b"II\x2a\x00", b"tiff"), (b"MM\x00\x2a", b"tiff"))
    kind = next((kind for signature, kind in signatures if data.startswith(signature)), b"")
    if data.startswith(b"RIFF") and data[8:12] == b"WEBP":
        kind = b"webp"
    if not kind:
        raise ValueError("unsupported preview format")
    buffer = QBuffer()
    buffer.setData(data)
    if not buffer.open(QIODevice.OpenModeFlag.ReadOnly):
        raise ValueError("preview buffer failed")
    reader = QImageReader(buffer, kind)
    reader.setAutoDetectImageFormat(False)
    reader.setAllocationLimit(64)
    size = reader.size()
    if size.width() <= 0 or size.height() <= 0 or size.width() * size.height() > MAX_IMAGE_PIXELS:
        raise ValueError("preview dimensions exceed limit")
    scaled = size.scaled(QSize(192, 80), Qt.AspectRatioMode.KeepAspectRatio)
    reader.setScaledSize(QSize(max(1, scaled.width()), max(1, scaled.height())))
    image = reader.read()
    if image.isNull():
        raise ValueError("invalid preview image")
    # Copy pixels into a fresh image so clipboard metadata never reaches the UI.
    clean = QImage(image.size(), QImage.Format.Format_RGBA8888)
    clean.fill(Qt.GlobalColor.transparent)
    painter = QPainter(clean)
    if not painter.isActive():
        raise ValueError("preview rendering failed")
    try:
        painter.drawImage(0, 0, image)
    finally:
        painter.end()
    encoded = QBuffer()
    if not encoded.open(QIODevice.OpenModeFlag.WriteOnly) or not clean.save(encoded, "PNG"):
        raise ValueError("preview encoding failed")
    return "data:image/png;base64," + base64.b64encode(bytes(encoded.data())).decode("ascii")


def run(argv, stdin=None):
    """Bound each child and reap it on timeout or provider cancellation."""
    try:
        with subprocess.Popen(argv, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL) as process:
            try:
                output, _ = process.communicate(stdin, timeout=TIMEOUT)
            except BaseException:
                try:
                    process.kill()
                except ProcessLookupError:
                    pass
                finally:
                    process.wait()
                raise
            if process.returncode != 0:
                raise ValueError(f"{argv[0]} {argv[1] if len(argv) > 1 else 'copy'}: exit {process.returncode}")
            return output
    except FileNotFoundError as error:
        raise ValueError(f"{argv[0]} is not installed") from error


def preview_stream():
    """Decode only the uncached image IDs selected by the native listing."""
    def publish(rows):
        print(json.dumps({"status": "ok", "rows": rows}), flush=True)

    try:
        request = json.loads(sys.stdin.readline(8193))
        ids = request.get("ids") if isinstance(request, dict) else None
        if not isinstance(ids, list) or len(ids) > MAX_THUMBNAILS or any(
                not isinstance(entry_id, str) or not entry_id.isascii() or not entry_id.isdigit()
                for entry_id in ids):
            raise ValueError("invalid preview IDs")
    except (ValueError, UnicodeError):
        print(json.dumps({"status": "error", "rows": []}), flush=True)
        return 0
    rows = []
    failures = 0
    deadline = time.monotonic() + PREVIEW_SECONDS
    last_publish = time.monotonic()
    for entry_id in dict.fromkeys(ids):
        if time.monotonic() >= deadline:
            break
        try:
            source = thumbnail(decode_preview(entry_id, deadline))
        except (ValueError, OSError, ImportError, subprocess.TimeoutExpired):
            failures += 1
            continue
        rows.append({"clipboardId": entry_id, "thumbnailSource": source})
        if time.monotonic() - last_publish >= 0.1:
            publish(rows)
            last_publish = time.monotonic()
    if failures:
        print(f"harmony-launcher: clipboard previews unavailable: {failures}", file=sys.stderr)
    publish(rows)
    return 0


def copy(entry_id):
    if not entry_id or not entry_id.isascii() or not entry_id.isdigit():
        raise ValueError("invalid clipboard entry ID")
    # wl-copy forks to serve the selection after the bounded handoff completes.
    run(["wl-copy"], stdin=run(["cliphist", "decode", entry_id]))


def main():
    from launcher_cli import launcher_main

    return launcher_main(["--mode", "clipboard"])
