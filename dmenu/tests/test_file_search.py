import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import unittest
from unittest.mock import Mock, call, patch


MODULE = Path(__file__).resolve().parents[1] / "file_search.py"
spec = importlib.util.spec_from_file_location("file_search", MODULE)
assert spec is not None and spec.loader is not None
search = importlib.util.module_from_spec(spec)
spec.loader.exec_module(search)


class SearchTests(unittest.TestCase):
    def setUp(self):
        self.stderr = io.StringIO()
        self.enterContext(contextlib.redirect_stderr(self.stderr))

    def process(self, response=None):
        process = Mock(returncode=0)
        process.__enter__ = Mock(return_value=process)
        process.__exit__ = Mock(return_value=False)
        process.communicate.return_value = (json.dumps(response or {"status": "ok", "rows": []}), None)
        return process

    def test_invalid_queries_and_limits_do_not_spawn(self):
        cases = [("", 20, "ok"), ("x", 20, "ok"), ("x" * 513, 20, "error"),
                 ("a\0b", 20, "error"), (None, 20, "error"), ("ab", -1, "error"),
                 ("ab", True, "error"), ("ab", "2", "error"), ("ab", 0, "ok"),
                 ("a\ud800", 20, "error")]
        with patch.object(search.subprocess, "Popen") as popen:
            for query, limit, status in cases:
                with self.subTest(query=query, limit=limit):
                    self.assertEqual(search.search(query, limit)["status"], status)
            popen.assert_not_called()

    def test_query_only_in_stdin_and_limits_clamped(self):
        for query in ('\") } UNION { ?a ?b ?c } #', "x" * 512):
            process = self.process()
            with patch.object(search.subprocess, "Popen", return_value=process) as popen:
                self.assertEqual(search.search(query, 500), {"status": "ok", "rows": []})
            self.assertEqual(popen.call_args.args[0], [sys.executable, "-B", str(MODULE), "--worker"])
            self.assertEqual(json.loads(process.communicate.call_args.args[0]), {"query": query, "limit": 20})
            self.assertEqual(process.communicate.call_args.kwargs, {"timeout": 2})

    def test_timeout_kills_and_reaps(self):
        process = self.process()
        process.communicate.side_effect = subprocess.TimeoutExpired("private", 2)
        with patch.object(search.subprocess, "Popen", return_value=process):
            self.assertEqual(search.search("ab")["status"], "timeout")
        self.assertEqual([call[0] for call in process.method_calls], ["communicate", "kill", "wait"])

    def test_content_request_is_private_bounded_and_cancellable(self):
        process = self.process()
        with patch.object(search.subprocess, "Popen", return_value=process) as popen:
            self.assertEqual(search.search('alpha " OR beta', content=True)["status"], "ok")
        self.assertNotIn("alpha", str(popen.call_args))
        self.assertEqual(json.loads(process.communicate.call_args.args[0]), {
            "query": 'alpha " OR beta', "limit": 20, "content": True,
        })
        for error, status in ((subprocess.TimeoutExpired("worker", 2), "timeout"), (KeyboardInterrupt(), None)):
            process = self.process()
            process.communicate.side_effect = error
            with patch.object(search.subprocess, "Popen", return_value=process):
                if status:
                    self.assertEqual(search.search("alpha", content=True)["status"], status)
                else:
                    with self.assertRaises(KeyboardInterrupt):
                        search.search("alpha", content=True)
            process.kill.assert_called_once_with()
            process.wait.assert_called_once_with()

    def test_content_empty_short_and_punctuation_never_spawn(self):
        with patch.object(search.subprocess, "Popen") as popen:
            for query in ("", "x", "  x ", "   ", '" : * () _ \\'):
                self.assertEqual(search.search(query, content=True), search._result("ok"))
            popen.assert_not_called()

    def test_cancellation_kills_and_reaps_then_propagates(self):
        for exception in (KeyboardInterrupt, SystemExit):
            process = self.process()
            process.communicate.side_effect = exception()
            with patch.object(search.subprocess, "Popen", return_value=process), self.assertRaises(exception):
                search.search("ab")
            process.kill.assert_called_once_with()
            process.wait.assert_called_once_with()

    def test_exited_child_still_reaped_on_cancellation(self):
        process = self.process()
        process.communicate.side_effect = KeyboardInterrupt()
        process.kill.side_effect = ProcessLookupError()
        with patch.object(search.subprocess, "Popen", return_value=process), self.assertRaises(KeyboardInterrupt):
            search.search("ab")
        process.wait.assert_called_once_with()

    def test_invalid_worker_responses_and_exit_failures(self):
        row = {"name": "test", "path": "/test", "uri": "file:///test"}
        for response in ({"status": "bad", "rows": []}, {"status": "ok", "rows": None},
                         {"status": "ok", "rows": [row] * 21},
                         {"status": "error", "rows": [row]},
                         {"status": "ok", "rows": [row | {"path": "relative"}]},
                         {"status": "ok", "rows": [row | {"uri": "file://host/test"}]}):
            with self.subTest(response=response), patch.object(search.subprocess, "Popen", return_value=self.process(response)):
                self.assertEqual(search.search("ab")["status"], "error")
        for output, returncode in (("not json", 0), ("{}", 1)):
            process = self.process()
            process.communicate.return_value = (output, None)
            process.returncode = returncode
            with patch.object(search.subprocess, "Popen", return_value=process):
                self.assertEqual(search.search("ab")["status"], "error")

    def test_default_roots_are_only_approved_home_locations(self):
        self.assertEqual(search.SEARCH_ROOTS, tuple(Path.home() / directory for directory in (
            "Documents", "Downloads", "Desktop", "Pictures", "Developer/memory",
        )))

    def test_allowed_paths_and_encoded_names_without_filesystem_access(self):
        with patch.object(Path, "stat", side_effect=AssertionError("filesystem access")), patch.object(
            Path, "resolve", side_effect=AssertionError("filesystem access"),
        ):
            for root in search.SEARCH_ROOTS:
                path = root / "nested" / "Résumé #100% 'file?.txt"
                row = {"name": path.name, "path": str(path), "uri": path.as_uri()}
                with self.subTest(root=root), patch.object(
                    search.subprocess, "Popen", return_value=self.process({"status": "ok", "rows": [row]}),
                ):
                    self.assertEqual(search.search("file")["rows"], [row])

    def test_worker_response_rejects_outside_roots_and_traversal(self):
        root = search.SEARCH_ROOTS[0]
        uris = [
            root.as_uri(), root.as_uri() + "-backup/file",
            (Path.home() / "Developer/repo/target/debug/deps/file.rlib").as_uri(),
            root.as_uri() + "/../private/file", root.as_uri() + "/%2e%2e/private/file",
            root.as_uri() + "/nested/%2E%2E/file", root.as_uri() + "/./file",
            root.as_uri() + "/nested%2F..%2F..%2Fprivate/file",
            root.as_uri() + "//file", root.as_uri() + "/file%00",
            root.as_uri() + "/file%FF", root.as_uri() + "/file%xx",
        ]
        for uri in uris:
            with self.subTest(uri=uri), self.assertRaises(ValueError):
                search._local_path(uri)
            response = {"status": "ok", "rows": [{"name": "file", "path": "/unused", "uri": uri}]}
            with patch.object(search.subprocess, "Popen", return_value=self.process(response)):
                self.assertEqual(search.search("file")["status"], "error")

    def test_spawn_errors_and_worker_messages_never_expose_details(self):
        with patch.object(search.subprocess, "Popen", side_effect=OSError(2, "/private/query")):
            self.assertEqual(search.search("private query")["status"], "error")
        self.assertNotIn("private", self.stderr.getvalue())
        process = self.process({"status": "error", "rows": [], "message": "/private/query"})
        with patch.object(search.subprocess, "Popen", return_value=process):
            self.assertEqual(search.search("ab"), search._result("error"))

    def test_real_worker_without_bus_returns_one_json_response(self):
        # No session address is inherited, so this cannot contact the index.
        with patch.dict(os.environ, {}, clear=True):
            self.assertEqual(search.search("fixture"), search._result("unavailable"))

    def test_real_stalled_child_is_killed_and_reaped_on_timeout_and_cancellation(self):
        real_popen = subprocess.Popen
        for cancel in (False, True):
            children = []

            def spawn(_command, **kwargs):
                child = real_popen(
                    [sys.executable, "-B", "-c", "import time; time.sleep(60)"], **kwargs,
                )
                children.append(child)
                if cancel:
                    child.communicate = Mock(side_effect=KeyboardInterrupt())
                return child

            with self.subTest(cancel=cancel), patch.object(search.subprocess, "Popen", side_effect=spawn), patch.object(search, "TIMEOUT", 0.05):
                try:
                    if cancel:
                        with self.assertRaises(KeyboardInterrupt):
                            search.search("fixture")
                    else:
                        self.assertEqual(search.search("fixture")["status"], "timeout")
                    self.assertEqual(children[0].returncode, -signal.SIGKILL)
                    with self.assertRaises(ChildProcessError):
                        os.waitpid(children[0].pid, os.WNOHANG)
                    self.assertTrue(children[0].stdin.closed)
                    self.assertTrue(children[0].stdout.closed)
                finally:
                    for child in children:
                        if child.poll() is None:
                            child.kill()
                        child.wait()

    def test_worker_rejects_bad_stdin_with_generic_response(self):
        for request in ("not json", "[]", '{"query":"a\\u0000b"}', '{"query":12}'):
            with patch.object(search.sys, "stdin", io.StringIO(request)):
                self.assertEqual(search._worker_main(), search._result("error"))


class WorkerTests(unittest.TestCase):
    def setUp(self):
        self.enterContext(patch.object(search, "SEARCH_ROOTS", (Path("/fixture"),)))
        try:
            self.Gio, self.GLib, self.Tsparql = search._load_gi()
        except (ImportError, ValueError) as error:
            self.skipTest(f"GI unavailable: {type(error).__name__}")
        self.stderr = io.StringIO()
        self.enterContext(contextlib.redirect_stderr(self.stderr))
        self.enterContext(patch.dict(os.environ, {"DBUS_SESSION_BUS_ADDRESS": "unix:path=/fixture/bus"}))
        self.bus = Mock()
        self.bus.call_sync.return_value = self.GLib.Variant("(s)", (":1.42",))
        self.bus.close_sync.return_value = True
        self.connection = Mock()
        self.cursor = self.connection.query_statement.return_value.execute.return_value
        self.cursor.next.return_value = False
        self.bus_new = self.enterContext(patch.object(self.Gio.DBusConnection, "new_for_address_sync", return_value=self.bus))
        self.sparql_new = self.enterContext(patch.object(self.Tsparql.SparqlConnection, "bus_new", return_value=self.connection))

    def run_search(self, query="needle", limit=20):
        return search._worker_search(query, limit)

    def test_missing_or_nonunix_bus_never_connects(self):
        for address in ("", "autolaunch:", "tcp:host=localhost", "unix:path=/x;autolaunch:"):
            with self.subTest(address=address), patch.dict(os.environ, {"DBUS_SESSION_BUS_ADDRESS": address}):
                self.assertEqual(self.run_search()["status"], "unavailable")
        self.bus_new.assert_not_called()
        self.sparql_new.assert_not_called()

    def test_missing_gi_returns_unavailable(self):
        with patch.object(search, "_load_gi", side_effect=ImportError("private")):
            self.assertEqual(self.run_search()["status"], "unavailable")
        self.bus_new.assert_not_called()

    def test_private_bus_no_activation_and_pinned_unique_owner(self):
        self.assertEqual(self.run_search()["status"], "ok")
        self.bus_new.assert_called_once_with(
            "unix:path=/fixture/bus",
            self.Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | self.Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION,
            None, None,
        )
        args = self.bus.call_sync.call_args.args
        self.assertEqual(args[:4], ("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "GetNameOwner"))
        self.assertEqual(args[4].unpack(), ("org.freedesktop.LocalSearch3",))
        self.assertEqual(args[6:], (self.Gio.DBusCallFlags.NO_AUTO_START, 250, None))
        self.sparql_new.assert_called_once_with(":1.42", "/org/freedesktop/Tracker3/Endpoint", self.bus)
        self.cursor.close.assert_called_once_with()
        self.connection.close.assert_called_once_with()
        self.bus.close_sync.assert_called_once_with(None)

    def test_absent_name_closes_bus_without_sparql_connection(self):
        self.bus.call_sync.side_effect = self.GLib.Error.new_literal(
            self.Gio.dbus_error_quark(), "private query/path", self.Gio.DBusError.NAME_HAS_NO_OWNER,
        )
        self.assertEqual(self.run_search()["status"], "unavailable")
        self.sparql_new.assert_not_called()
        self.bus.close_sync.assert_called_once_with(None)
        self.assertNotIn("private", self.stderr.getvalue())

    def test_content_uses_same_nonactivating_owner_lookup_and_bound_fts(self):
        with patch.object(Path, "open", side_effect=AssertionError("content scan")), patch.object(
            Path, "stat", side_effect=AssertionError("filesystem access"),
        ):
            self.assertEqual(search._worker_search('alpha" OR beta*', 20, content=True)["status"], "ok")
        args = self.bus.call_sync.call_args.args
        self.assertEqual(args[3], "GetNameOwner")
        self.assertEqual(args[6:], (self.Gio.DBusCallFlags.NO_AUTO_START, 250, None))
        self.sparql_new.assert_called_once_with(":1.42", "/org/freedesktop/Tracker3/Endpoint", self.bus)
        self.connection.query_statement.assert_called_once_with(
            search.CONTENT_QUERY % "STRSTARTS(STR(?uri), ~root0)", None,
        )
        self.assertEqual(self.connection.query_statement.return_value.bind_string.call_args_list, [
            call("needle", '"nie:plainTextContent":"alpha"AND"nie:plainTextContent":"OR"AND"nie:plainTextContent":"beta"'),
            call("root0", "file:///fixture/"),
        ])

    def test_content_absent_service_does_not_start_it(self):
        self.bus.call_sync.side_effect = self.GLib.Error.new_literal(
            self.Gio.dbus_error_quark(), "private", self.Gio.DBusError.NAME_HAS_NO_OWNER,
        )
        self.assertEqual(search._worker_search("alpha", 20, content=True)["status"], "unavailable")
        self.sparql_new.assert_not_called()

    def test_connect_bus_failure_returns_unavailable(self):
        self.bus_new.side_effect = OSError("private path")
        self.assertEqual(self.run_search()["status"], "unavailable")
        self.sparql_new.assert_not_called()

    def test_injection_like_query_is_bound_literally(self):
        needle = '\") } UNION { ?a ?b ?c } # % _ \\ '
        self.run_search(needle, 90)
        self.connection.query_statement.assert_called_once_with(
            search.QUERY % "STRSTARTS(STR(?uri), ~root0)", None,
        )
        statement = self.connection.query_statement.return_value
        self.assertEqual(statement.bind_string.call_args_list, [
            call("needle", needle), call("root0", "file:///fixture/"),
        ])
        statement.bind_int.assert_called_once_with("limit", 20)
        self.assertNotIn(needle, search.QUERY)

    def test_failures_and_cancellation_close_acquired_resources(self):
        for stage in ("connect", "prepare", "execute", "next", "close"):
            for exception in (RuntimeError("private"), KeyboardInterrupt()):
                with self.subTest(stage=stage, exception=type(exception).__name__):
                    self.connection.reset_mock()
                    self.bus.reset_mock()
                    self.cursor.reset_mock()
                    target = {"connect": self.sparql_new, "prepare": self.connection.query_statement,
                              "execute": self.connection.query_statement.return_value.execute,
                              "next": self.cursor.next, "close": self.cursor.close}[stage]
                    target.side_effect = exception
                    try:
                        if isinstance(exception, KeyboardInterrupt):
                            with self.assertRaises(KeyboardInterrupt):
                                self.run_search()
                        else:
                            self.assertEqual(self.run_search()["status"], "error")
                        self.bus.close_sync.assert_called_once_with(None)
                        if stage != "connect":
                            self.connection.close.assert_called_once_with()
                        if stage in ("next", "close"):
                            self.cursor.close.assert_called_once_with()
                    finally:
                        target.side_effect = None

    def test_cleanup_failures_surface_and_other_resources_still_close(self):
        self.connection.close.side_effect = RuntimeError("private")
        self.assertEqual(self.run_search()["status"], "error")
        self.bus.close_sync.assert_called_once_with(None)
        self.connection.close.side_effect = None
        self.bus.close_sync.return_value = False
        self.assertEqual(self.run_search()["status"], "error")

    def test_bus_timeout_is_reported(self):
        self.bus.call_sync.side_effect = self.GLib.Error.new_literal(
            self.Gio.io_error_quark(), "private", self.Gio.IOErrorEnum.TIMED_OUT,
        )
        self.assertEqual(self.run_search()["status"], "timeout")
        self.bus.close_sync.assert_called_once_with(None)

    def test_invalid_rows_skipped_and_spaces_unicode_decoded(self):
        entries = [("remote", "file://host/a"), ("http", "https://example.com/a"),
                   ("bad", "file:///a%xx"), ("nul", "file:///a%00"),
                   ("relative", "file:relative"), ("fragment", "file:///a#b"),
                   ("query", "file:///a?b"), ("network", "file:////host/a"),
                   ("invalid utf8", "file:///a%FF"), (None, "file:///a"),
                   ("sibling", "file:///fixture-backup/file"),
                   ("repo", "file:///Developer/repo/target/file.rlib"),
                   ("traversal", "file:///fixture/%2e%2e/private/file"),
                   ("Résumé file", "file:///fixture/R%C3%A9sum%C3%A9%20file")]
        self.cursor.next.side_effect = [True] * len(entries) + [False]
        self.cursor.get_string.side_effect = [(value, 0) for entry in entries for value in entry]
        self.assertEqual(self.run_search()["rows"], [{
            "name": "Résumé file", "path": "/fixture/Résumé file",
            "uri": "file:///fixture/R%C3%A9sum%C3%A9%20file",
        }])

    def test_glib_hostname_rejected_and_cursor_limit_enforced(self):
        self.cursor.next.return_value = True
        self.cursor.get_string.side_effect = lambda column: ("name" if column == 0 else "file:///fixture/name", 0)
        with patch.object(self.GLib, "filename_from_uri", return_value=("/fixture/name", "remote")):
            self.assertEqual(self.run_search(limit=2)["rows"], [])
        self.assertEqual(self.cursor.next.call_count, 2)


class InMemoryQueryTests(unittest.TestCase):
    def setUp(self):
        try:
            _, self.GLib, Tsparql = search._load_gi()
        except (ImportError, ValueError) as error:
            self.skipTest(f"GI unavailable: {type(error).__name__}")
        # Explicit store=None creates a new in-memory database. The embedded
        # ontology resource is local; no bus, indexed database, or files are read.
        self.connection = Tsparql.SparqlConnection.new(
            Tsparql.SparqlConnectionFlags.NONE, None, Tsparql.sparql_get_ontology_nepomuk(), None,
        )
        self.addCleanup(self.connection.close)

    def test_real_sparql_literal_matching_ranking_filters_and_limits(self):
        self.enterContext(patch.object(search, "SEARCH_ROOTS", (Path("/fixture"),)))
        connection, GLib = self.connection, self.GLib
        connection.update(search.PREFIXES + """
            INSERT DATA { GRAPH tracker:FileSystem {
                <urn:online> a tracker:IndexedFolder ; tracker:available true .
                <urn:offline> a tracker:IndexedFolder ; tracker:available false .
                <urn:one> a nfo:FileDataObject ; nfo:fileName 'Needle' ;
                    nie:url 'file:///fixture/Needle' ; nie:dataSource <urn:online> .
                <urn:two> a nfo:FileDataObject ; nfo:fileName 'needle-prefix' ;
                    nie:url 'file:///fixture/prefix' ; nie:dataSource <urn:online> .
                <urn:three> a nfo:FileDataObject ; nfo:fileName 'a-needle' ;
                    nie:url 'file:///fixture/substring' ; nie:dataSource <urn:online> .
                <urn:four> a nfo:FileDataObject ; nfo:fileName 'needle-offline' ;
                    nie:url 'file:///fixture/offline' ; nie:dataSource <urn:offline> .
                <urn:five> a nfo:FileDataObject ; nfo:fileName 'needle-folder' ;
                    nie:url 'file:///fixture/folder' ; nie:dataSource <urn:online> ;
                    nie:interpretedAs <urn:folder> .
                <urn:folder> a nfo:Folder .
                <urn:six> a nfo:FileDataObject ; nfo:fileName 'needle-remote' ;
                    nie:url 'https://example.com/needle' ; nie:dataSource <urn:online> .
                <urn:unicode> a nfo:FileDataObject ; nfo:fileName 'Straße résumé' ;
                    nie:url 'file:///fixture/Stra%C3%9Fe%20r%C3%A9sum%C3%A9' ; nie:dataSource <urn:online> .
            } }
        """, None)
        self.assertEqual([row["name"] for row in search._query(connection, GLib, "NEEDLE", 20)],
                         ["Needle", "needle-prefix", "a-needle"])
        self.assertEqual([row["name"] for row in search._query(connection, GLib, "needle", 1)], ["Needle"])
        self.assertEqual(search._query(connection, GLib, '\") } UNION { ?a ?b ?c } #', 20), [])
        self.assertEqual(search._query(connection, GLib, "%_", 20), [])
        self.assertEqual(search._query(connection, GLib, "STRASSE", 20)[0]["path"], "/fixture/Straße résumé")

    def insert_files(self, paths):
        rows = "\n".join(
            f'<urn:file{index}> a nfo:FileDataObject ; nfo:fileName "needle" ; '
            f'nie:url {json.dumps(path.as_uri())} ; nie:dataSource <urn:online> .'
            for index, path in enumerate(paths)
        )
        self.connection.update(search.PREFIXES + "INSERT DATA { GRAPH tracker:FileSystem { "
                               "<urn:online> a tracker:IndexedFolder ; tracker:available true . "
                               + rows + " } }", None)

    def test_all_roots_filter_before_limit_and_exclude_siblings_repos_builds(self):
        allowed = [root / "nested/needle" for root in search.SEARCH_ROOTS]
        # More excluded exact matches than LIMIT, sorted before the allowed URIs.
        excluded = [Path(f"/aaa/repo/target/debug/deps/needle{index}.rlib") for index in range(30)]
        excluded += [Path(str(root) + "-backup/needle") for root in search.SEARCH_ROOTS]
        excluded += [Path.home() / "Developer/repo/needle", Path.home() / "Developer/memory-old/needle"]
        self.insert_files(excluded + allowed)
        rows = search._query(self.connection, self.GLib, "needle", 20)
        self.assertEqual({row["path"] for row in rows}, {str(path) for path in allowed})
        rows = search._query(self.connection, self.GLib, "needle", 1)
        self.assertEqual([row["path"] for row in rows], [str(sorted(allowed)[0])])

    def test_editable_roots_bound_with_percent_encoding_unicode_and_quotes(self):
        roots = (Path('/fixture/Résumé #100% "root"'), Path("/fixture/other"))
        with patch.object(search, "SEARCH_ROOTS", roots):
            paths = [root / "Résumé #100% needle" for root in roots]
            self.insert_files(paths + [Path(str(roots[0]) + "-sibling/needle")])
            rows = search._query(self.connection, self.GLib, "needle", 20)
            self.assertEqual({row["path"] for row in rows}, {str(path) for path in paths})

    def test_empty_roots_return_no_matches(self):
        self.insert_files([search.SEARCH_ROOTS[0] / "needle"])
        with patch.object(search, "SEARCH_ROOTS", ()):
            self.assertEqual(search._query(self.connection, self.GLib, "needle", 20), [])

    def insert_document(self, index, path, text, title="", online=True, folder=False):
        # All values are synthetic; no live index or document content is read.
        self.connection.update(search.PREFIXES + f'''INSERT DATA {{
            GRAPH tracker:FileSystem {{
                <urn:source{index}> a tracker:IndexedFolder ; tracker:available {str(online).lower()} .
                <urn:file{index}> a nfo:FileDataObject ; nfo:fileName {json.dumps(path.name)} ;
                    nie:url {json.dumps(path.as_uri())} ; nie:dataSource <urn:source{index}> ;
                    nie:interpretedAs <urn:doc{index}> .
                <urn:doc{index}> a {"nfo:Folder" if folder else "nfo:Document"} .
            }}
            GRAPH tracker:Documents {{
                <urn:doc{index}> a nfo:Document ; nie:isStoredAs <urn:file{index}> ;
                    nie:plainTextContent {json.dumps(text, ensure_ascii=False)} ; nie:title {json.dumps(title, ensure_ascii=False)} .
            }}
        }}''', None)

    def content_rows(self, query, limit=20):
        return search._query(self.connection, self.GLib, query, limit, content=True)

    def test_content_literals_and_column_scope_on_installed_fts_engine(self):
        self.enterContext(patch.object(search, "SEARCH_ROOTS", (Path("/fixture"),)))
        self.insert_document(1, Path("/fixture/body.txt"), "alpha distant beta résumé strasse")
        self.insert_document(2, Path("/fixture/title.txt"), "unrelated prose", "alpha beta")
        self.insert_document(3, Path("/fixture/split.txt"), "alpha", "beta")
        self.insert_document(4, Path("/fixture/operator.txt"), "alpha OR beta")
        self.assertEqual([row["name"] for row in self.content_rows("alpha beta")], ["body.txt", "operator.txt"])
        self.assertEqual([row["name"] for row in self.content_rows('alpha" OR beta*')], ["operator.txt"])
        self.assertEqual([row["name"] for row in self.content_rows("beta alph")], ["body.txt", "operator.txt"])
        self.assertEqual([row["name"] for row in self.content_rows("résum")], ["body.txt"])
        for query in ('") } UNION { ?a ?b ?c } #', 'alpha NOT beta', 'nie:title:alpha', 'alpha NEAR(beta)', '" : * ()'):
            with self.subTest(query=query):
                self.assertEqual(self.content_rows(query), [])

    def test_content_scope_before_limit_availability_folders_and_stable_order(self):
        self.enterContext(patch.object(search, "SEARCH_ROOTS", (Path("/fixture"),)))
        for index in range(25):
            self.insert_document(index, Path(f"/aaa/repo/build/{index}.txt"), "neutralword")
        self.insert_document(30, Path("/fixture-backup/aaa.txt"), "neutralword")
        self.insert_document(31, Path("/fixture/aaa-offline.txt"), "neutralword", online=False)
        self.insert_document(32, Path("/fixture/aaa-folder"), "neutralword", folder=True)
        self.insert_document(33, Path("/fixture/zulu.txt"), "neutralword")
        self.insert_document(34, Path("/fixture/alpha.txt"), "neutralword")
        self.assertEqual([row["name"] for row in self.content_rows("neutralword", 1)], ["alpha.txt"])
        self.assertEqual([row["name"] for row in self.content_rows("neutralword")], ["alpha.txt", "zulu.txt"])
        with patch.object(search, "SEARCH_ROOTS", ()):
            self.assertEqual(self.content_rows("neutralword"), [])

    def test_content_duplicate_document_resources_return_one_file(self):
        self.enterContext(patch.object(search, "SEARCH_ROOTS", (Path("/fixture"),)))
        self.insert_document(1, Path("/fixture/alpha.txt"), "neutralword")
        self.connection.update(search.PREFIXES + '''INSERT DATA { GRAPH tracker:Documents {
            <urn:duplicate> a nfo:Document ; nie:isStoredAs <urn:file1> ; nie:plainTextContent 'neutralword' .
        } }''', None)
        self.assertEqual(len(self.content_rows("neutralword")), 1)


if __name__ == "__main__":
    unittest.main()
