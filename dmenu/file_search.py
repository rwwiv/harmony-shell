"""Bounded, non-activating LocalSearch filename and content search."""

import importlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
from urllib.parse import unquote, urlsplit

TIMEOUT = 2
MAX_LIMIT = 20
MAX_SHORTCUT_BYTES = 64 * 1024
ICON_NAME = re.compile(r"[A-Za-z0-9_.+-]{1,128}")
# Editable launcher scope; these are literal home locations, not XDG aliases.
SEARCH_ROOTS = tuple(Path.home() / directory for directory in (
    "Documents", "Downloads", "Desktop", "Pictures", "Developer/memory",
))
_DIAGNOSTIC_STREAM = None
MESSAGES = {
    "unavailable": "File search is unavailable.",
    "timeout": "File search timed out.",
    "error": "File search failed.",
}
PREFIXES = """
PREFIX nfo: <http://www.semanticdesktop.org/ontologies/2007/03/22/nfo#>
PREFIX nie: <http://www.semanticdesktop.org/ontologies/2007/01/19/nie#>
PREFIX rdf: <http://www.w3.org/1999/02/22-rdf-syntax-ns#>
PREFIX tracker: <http://tracker.api.gnome.org/ontology/v3/tracker#>
PREFIX fts: <http://tracker.api.gnome.org/ontology/v3/fts#>
"""
QUERY = PREFIXES + """
SELECT DISTINCT ?filename ?uri
WHERE {
    GRAPH tracker:FileSystem {
        ?file a nfo:FileDataObject ;
              nfo:fileName ?filename ;
              nie:url ?uri ;
              nie:dataSource/tracker:available true .
        FILTER (%s)
        FILTER CONTAINS(tracker:case-fold(?filename), tracker:case-fold(~needle))
        FILTER NOT EXISTS { ?file nie:interpretedAs/rdf:type nfo:Folder }
    }
}
ORDER BY DESC(tracker:case-fold(?filename) = tracker:case-fold(~needle))
         DESC(STRSTARTS(tracker:case-fold(?filename), tracker:case-fold(~needle)))
         ?filename ?uri
LIMIT ~limit
"""
CONTENT_QUERY = PREFIXES + """
SELECT DISTINCT ?filename ?uri
WHERE {
    GRAPH tracker:Documents {
        ?document nie:isStoredAs ?file ; fts:match ~needle .
    }
    GRAPH tracker:FileSystem {
        ?file a nfo:FileDataObject ;
              nfo:fileName ?filename ;
              nie:url ?uri ;
              nie:dataSource/tracker:available true .
        FILTER (%s)
        FILTER NOT EXISTS { ?file nie:interpretedAs/rdf:type nfo:Folder }
    }
}
ORDER BY ?filename ?uri
LIMIT ~limit
"""


def _content_needle(query):
    # Never accept FTS syntax from the input. Punctuation (including quotes,
    # wildcards and column selectors) separates literal Unicode word tokens.
    # TinySPARQL rewrites spaces outside quotes and appends a final '*'; keep
    # generated operators adjacent to quotes. Tested against the installed GI
    # engine, including metadata-only matches and operator-injection attempts.
    tokens = re.findall(r"[^\W_]+", query, re.UNICODE)
    return "AND".join(f'"nie:plainTextContent":"{token}"' for token in tokens)


def _result(status, rows=None):
    result = {"status": status, "rows": rows if rows is not None else []}
    if status in MESSAGES:
        result["message"] = MESSAGES[status]
    return result


def _diagnostic(operation, error=None):
    # Never stringify exceptions: GI errors can include SPARQL and file paths.
    domain = getattr(error, "domain", "python")
    if not isinstance(domain, str) or not re.fullmatch(r"[A-Za-z0-9_.-]{1,80}", domain):
        domain = "unknown"
    code = getattr(error, "code", getattr(error, "errno", 0))
    if not isinstance(code, int):
        code = 0
    print(
        f"file-search: operation={operation} domain={domain} code={int(code)}",
        file=_DIAGNOSTIC_STREAM or sys.stderr,
    )


def _validate(query, limit):
    if not isinstance(query, str) or "\0" in query or len(query) > 512:
        return _result("error")
    if type(limit) is not int or limit < 0:
        return _result("error")
    try:
        query.encode("utf-8")
    except UnicodeError:
        return _result("error")
    if len(query.strip()) < 2 or limit == 0:
        return _result("ok")
    return None


def _local_path(uri):
    """Validate URI syntax without filesystem access or importing GI in the parent."""
    if not isinstance(uri, str) or not uri.startswith("file:///"):
        raise ValueError("nonlocal URI")
    if any(ord(char) <= 32 or ord(char) == 127 for char in uri):
        raise ValueError("invalid URI character")
    if re.search(r"%(?![0-9a-fA-F]{2})", uri) or "?" in uri or "#" in uri:
        raise ValueError("malformed URI")
    parts = urlsplit(uri)
    if parts.netloc:
        raise ValueError("URI hostname")
    path = unquote(parts.path, encoding="utf-8", errors="strict")
    path.encode("utf-8")
    if not path.startswith("/") or path.startswith("//") or "\0" in path:
        raise ValueError("invalid local path")
    if any(part in {".", "..", ""} for part in path.split("/")[1:]):
        raise ValueError("noncanonical local path")
    if not any(path.startswith(str(root) + "/") for root in SEARCH_ROOTS):
        raise ValueError("path outside search roots")
    return path


def _response(text, limit):
    response = json.loads(text)
    if not isinstance(response, dict) or response.get("status") not in {"ok", *MESSAGES}:
        raise ValueError("invalid status")
    rows = response.get("rows")
    if not isinstance(rows, list) or len(rows) > limit:
        raise ValueError("invalid rows")
    if response["status"] != "ok" and rows:
        raise ValueError("unexpected rows")
    for row in rows:
        if not isinstance(row, dict) or set(row) != {"name", "path", "uri", "badge"}:
            raise ValueError("invalid row")
        if not isinstance(row["name"], str) or not row["name"] or "\0" in row["name"]:
            raise ValueError("invalid filename")
        if row["path"] != _local_path(row["uri"]):
            raise ValueError("invalid path")
        if not isinstance(row["badge"], str) or (row["badge"] and not ICON_NAME.fullmatch(row["badge"])):
            raise ValueError("invalid badge")
    # Do not propagate arbitrary worker messages to the UI.
    return _result(response["status"], rows)


def _kill_and_reap(process):
    try:
        process.kill()
    except ProcessLookupError:
        pass  # It exited between interruption and kill; still reap it.
    finally:
        process.wait()


def search(query: str, limit=20, *, content=False) -> dict:
    """Search via a private worker; cancellation propagates after killing/reaping it."""
    invalid = _validate(query, limit)
    if invalid is not None:
        return invalid
    if content and not _content_needle(query):
        return _result("ok")
    limit = min(limit, MAX_LIMIT)
    try:
        with subprocess.Popen(
            [sys.executable, "-B", os.path.abspath(__file__), "--worker"],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE,
            text=True, encoding="utf-8",
        ) as process:
            try:
                output, _ = process.communicate(
                    json.dumps({"query": query, "limit": limit, **({"content": True} if content else {})}), timeout=TIMEOUT,
                )
            except subprocess.TimeoutExpired:
                _kill_and_reap(process)
                _diagnostic("worker-timeout")
                return _result("timeout")
            except BaseException:
                _kill_and_reap(process)
                raise
            if process.returncode != 0:
                _diagnostic("worker-exit")
                return _result("error")
        return _response(output, limit)
    except (OSError, ValueError, TypeError) as error:
        _diagnostic("worker-response", error)
        return _result("error")


def _load_gi():
    import gi

    gi.require_version("Tsparql", "3.0")
    return tuple(importlib.import_module(f"gi.repository.{name}") for name in ("Gio", "GLib", "Tsparql"))


def _shortcut_badge(GLib, path):
    # Treat search results as data, never launch them or follow their icon paths.
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    with os.fdopen(fd, "rb") as source:
        if not stat.S_ISREG(os.fstat(source.fileno()).st_mode):
            return ""
        data = source.read(MAX_SHORTCUT_BYTES + 1)
    if len(data) > MAX_SHORTCUT_BYTES:
        return ""
    entry = GLib.KeyFile()
    entry.load_from_data(data.decode("utf-8"), len(data), GLib.KeyFileFlags.NONE)
    icon = entry.get_string("Desktop Entry", "Icon")
    return icon if ICON_NAME.fullmatch(icon) else ""


def _file_badge(Gio, GLib, path, handlers):
    try:
        if path.endswith(".desktop"):
            return _shortcut_badge(GLib, path)
        content_type, uncertain = Gio.content_type_guess(path, None)
        if uncertain:
            return ""
        if content_type not in handlers:
            app = Gio.AppInfo.get_default_for_type(content_type, False)
            icon = app.get_icon() if app else None
            names = icon.get_names() if isinstance(icon, Gio.ThemedIcon) else []
            handlers[content_type] = next((name for name in names if ICON_NAME.fullmatch(name)), "")
        return handlers[content_type]
    except (OSError, UnicodeError, GLib.Error):
        # A missing file, association or icon never makes the result unusable.
        return ""


def _query(connection, Gio, GLib, query, limit, *, content=False):
    # Only parameter names enter the query text; URI values are always bound.
    roots = [root.as_uri().rstrip("/") + "/" for root in SEARCH_ROOTS]
    root_filter = " || ".join(
        f"STRSTARTS(STR(?uri), ~root{index})" for index in range(len(roots))
    ) or "false"
    needle = _content_needle(query) if content else query
    if not needle:
        return []
    statement = connection.query_statement((CONTENT_QUERY if content else QUERY) % root_filter, None)
    statement.bind_string("needle", needle)
    for index, root in enumerate(roots):
        statement.bind_string(f"root{index}", root)
    statement.bind_int("limit", limit)
    cursor = statement.execute(None)
    try:
        rows = []
        # Bound iteration too, even if an endpoint ignores the query's LIMIT.
        for _ in range(limit):
            if not cursor.next(None):
                break
            name = cursor.get_string(0)[0]
            uri = cursor.get_string(1)[0]
            try:
                if not isinstance(name, str) or not name or "\0" in name:
                    raise ValueError("invalid filename")
                expected = _local_path(uri)
                path, hostname = GLib.filename_from_uri(uri)
                if hostname or path != expected:
                    raise ValueError("nonlocal filename")
            except (ValueError, UnicodeError, GLib.Error) as error:
                _diagnostic("decode-row", error)
                continue
            rows.append({"name": name, "path": path, "uri": uri})
    finally:
        cursor.close()
    handlers = {}
    for row in rows:
        row["badge"] = _file_badge(Gio, GLib, row["path"], handlers)
    return rows


def _worker_search(query, limit, *, content=False):
    invalid = _validate(query, limit)
    if invalid is not None:
        return invalid
    if type(content) is not bool:
        return _result("error")
    if content and not _content_needle(query):
        return _result("ok")
    limit = min(limit, MAX_LIMIT)
    address = os.environ.get("DBUS_SESSION_BUS_ADDRESS", "")
    # A single explicit Unix transport cannot fall back to autolaunch or TCP.
    if not address.startswith("unix:") or ";" in address or "\0" in address:
        return _result("unavailable")
    try:
        Gio, GLib, Tsparql = _load_gi()
    except (ImportError, ValueError) as error:
        _diagnostic("load-gi", error)
        return _result("unavailable")

    bus = connection = None
    result = _result("error")
    operation = "connect-bus"
    try:
        bus = Gio.DBusConnection.new_for_address_sync(
            address,
            Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION,
            None, None,
        )
        bus.set_exit_on_close(False)
        operation = "get-owner"
        reply = bus.call_sync(
            "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
            "GetNameOwner", GLib.Variant("(s)", ("org.freedesktop.LocalSearch3",)),
            GLib.VariantType.new("(s)"), Gio.DBusCallFlags.NO_AUTO_START, 250, None,
        )
        owner = reply.unpack()[0]
        if not Gio.dbus_is_unique_name(owner):
            raise ValueError("invalid unique owner")
        operation = "connect-sparql"
        connection = Tsparql.SparqlConnection.bus_new(owner, "/org/freedesktop/Tracker3/Endpoint", bus)
        operation = "query"
        result = _result("ok", _query(connection, Gio, GLib, query, limit, content=content))
    except Exception as error:
        _diagnostic(operation, error)
        matches = getattr(error, "matches", lambda domain, code: False)
        if operation == "connect-bus" or (
            isinstance(error, GLib.Error)
            and matches(Gio.dbus_error_quark(), Gio.DBusError.NAME_HAS_NO_OWNER)
        ):
            result = _result("unavailable")
        elif isinstance(error, GLib.Error) and (
            matches(Gio.io_error_quark(), Gio.IOErrorEnum.TIMED_OUT)
            or matches(Gio.dbus_error_quark(), Gio.DBusError.TIMEOUT)
            or matches(Gio.dbus_error_quark(), Gio.DBusError.NO_REPLY)
        ):
            result = _result("timeout")
        else:
            result = _result("error")
    finally:
        # Nested finally ensures even cancellation during SPARQL close closes the
        # private bus. The parent's deadline includes all synchronous cleanup.
        try:
            if connection is not None:
                try:
                    connection.close()
                except Exception as error:
                    _diagnostic("close-sparql", error)
                    result = _result("error")
        finally:
            if bus is not None:
                try:
                    if not bus.close_sync(None):
                        raise RuntimeError("bus close failed")
                except Exception as error:
                    _diagnostic("close-bus", error)
                    result = _result("error")
    return result


def _worker_main():
    try:
        # 512 Unicode characters fit even as JSON surrogate-pair escapes.
        request = json.loads(sys.stdin.read(8193))
        if not isinstance(request, dict):
            raise ValueError("invalid request")
        return _worker_search(request.get("query"), request.get("limit", MAX_LIMIT), content=request.get("content", False))
    except Exception as error:
        _diagnostic("worker-request", error)
        return _result("error")


if __name__ == "__main__":
    if sys.argv[1:] != ["--worker"]:
        sys.exit(2)
    # GI/native diagnostics may contain query text. Keep native stdout/stderr
    # private while retaining streams for our one response and sanitized errors.
    with os.fdopen(os.dup(1), "w", encoding="utf-8") as response_stream, os.fdopen(
        os.dup(2), "w", encoding="utf-8",
    ) as diagnostic_stream, open(os.devnull, "w") as sink:
        os.dup2(sink.fileno(), 1)
        os.dup2(sink.fileno(), 2)
        _DIAGNOSTIC_STREAM = diagnostic_stream
        try:
            print(json.dumps(_worker_main()), file=response_stream, flush=True)
        finally:
            _DIAGNOSTIC_STREAM = None
