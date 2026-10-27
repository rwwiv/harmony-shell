"""Real CalendarState and shell wiring, private offscreen helpers, no EDS access."""

import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest


HELPER = '''import json,sys
def emit(request, status='ready', **extra):
    event = dict(id='a'*64,title=request['first'],allDay=False,start=1,end=2,
                 first=request['first'],last=request['last'])
    value = dict(version=request['version'],id=request['id'],first=request['first'],
                 last=request['last'],status=status,events=[event])
    if request['version'] == 2:
        value.update(accounts=[],offline=False,unreadable=0)
    value.update(extra)
    print(json.dumps(value),flush=True)
'''


class CalendarStateNativeTests(unittest.TestCase):
    def run_fixture(self, helper, body, *, flag=None, setup="", images=False, month_fade=True):
        panel = Path(__file__).resolve().parents[1]
        # Exercise the actual shell's startup flag binding, not a copy in the test.
        block = re.search(r"^    CalendarState \{.*?^    \}",
                          (panel / "PanelShell.qml").read_text(), re.M | re.S)[0]
        with tempfile.TemporaryDirectory(prefix="calendar-state-", dir="/tmp/opencode") as directory:
            root = Path(directory)
            for name in ("CalendarState.qml", "Calendar.js"):
                (root / name).write_text((panel / name).read_text())
            (root / "CalendarMenu.qml").write_text((panel / "CalendarMenu.qml").read_text())
            (root / "components").symlink_to(panel / "components")
            (root / "calendar_monitor.py").write_text(HELPER + helper)
            (root / "shell.qml").write_text(
                'import QtQuick\nimport Quickshell\nimport "."\nScope {\n'
                'id: root\nproperty string panelDirectory: ' + json.dumps(directory) + '\n'
                'property alias state: calendarService\n'
                'QtObject { id: clock; property date date: new Date(NaN) }\n'
                'QtObject { id: panelSettings; property var snapshot: ({appearance: {calendarMonthFadeTogether: '
                + json.dumps(month_fade) + '}}) }\n'
                + block + '\nComponent.onCompleted: {\n'
                'state.replyDeadlineMs = 1500; state.idleDeadlineMs = 3000;\n'
                'state.retryBaseMs = 50; state.sendDelayMs = 5; state.killDeadlineMs = 50;\n'
                + setup + '\n}\n' + body
                + '\nTimer { interval: 9000; running: true; onTriggered: { console.error("FIXTURE_TIMEOUT", state.snapshot.status, state.failures); Qt.exit(1); } }\n}\n'
            )
            runtime = root / "runtime"
            runtime.mkdir(mode=0o700)
            env = {key: value for key, value in os.environ.items()
                   if not key.startswith("HARMONY_") and key not in
                   ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")}
            env.update(QT_QPA_PLATFORM="offscreen", XDG_RUNTIME_DIR=str(runtime),
                       XDG_CONFIG_HOME=str(root / "config"), XDG_CACHE_HOME=str(root / "cache"),
                       XDG_STATE_HOME=str(root / "state"), HARMONY_CALENDAR_EVENTS="1",
                       PYTHONDONTWRITEBYTECODE="1")
            env["PATH"] = "/usr/bin:" + env.get("PATH", "")
            if flag is not None:
                env["HARMONY_CALENDAR_V2"] = flag
            result = subprocess.run(["quickshell", "--path", directory], env=env,
                                    capture_output=True, text=True, timeout=12)
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("CALENDAR_OK", output)
            self.assertNotIn("Error:", output)
            self.assertNotIn("private-calendar", output)
            if images:
                from PIL import Image
                expected_size = None
                names = ("before", *(f"transition-{i}" for i in range(len(images))), "after")
                for name in names:
                    with Image.open(root / (name + ".png")) as image:
                        self.assertGreaterEqual(image.height, 640, (name, image.size, output))
                        expected_size = expected_size or image.size
                        self.assertEqual(image.size, expected_size, (name, output))
                        # Event surfaces and ink must occupy the full viewport,
                        # not just a heading, placeholder, or opacity property.
                        base = image.getpixel((0, 0))
                        painted = sum(image.getpixel((x, y)) != base
                                      for y in range(350, 600) for x in range(12, 300))
                        self.assertGreater(painted, 10000, (name, painted, output))
                for index, first in enumerate(images):
                    self.assertIn(f"FRAME {index} ready {first} {first}", output)
                    self.assertIn(f"RENDERED_FRAME {index} ready {first} {first} true", output)
                self.assertIn("SUPERSEDED_REPLY_OBSERVED", output)
            return output

    def test_rendered_rapid_navigation_through_five_held_months_never_blanks_the_event_list(self):
        offsets = (0, 1, 2, 3, 4, 2, 1, 4, 0)
        ranges = (
            ("2026-09-27", "2026-11-08"),
            ("2026-11-01", "2026-12-13"),
            ("2026-11-29", "2027-01-10"),
            ("2026-12-27", "2027-02-07"),
            ("2027-01-31", "2027-03-14"),
        )
        self.run_fixture(
            '''import time
ranges = RANGES
for line in sys.stdin:
    request=json.loads(line)
    if request['id'] > 1:
        # The UI navigates every 35ms. Replies arrive after multiple later
        # selections, including reversal and return to an evicted recent range.
        time.sleep(.12)
    emit(request, generation=request['id'])
    if request['id'] == 1:
        for first,last in ranges[1:]:
            emit(dict(request,first=first,last=last),preload=True,generation=1)
    if request['id'] == 2:
        print(json.dumps(dict(operation='prefetch_limit')),file=sys.stderr,flush=True)
'''.replace("RANGES", repr(ranges)),
            '''
FloatingWindow {
    implicitWidth: 328; implicitHeight: 700; color: "#25211d"
    CalendarMenu {
        id: menu; width: 328; now: new Date(2026, 9, 1)
        locale: Qt.locale("en_US"); calendarState: root.state
        background: Rectangle { color: "#25211d" }
    }
}
property int step: 0
property int transition: 0
property bool capturing: false
property bool observedSuperseded: false
property var offsets: OFFSETS
onStepChanged: if (step === 2 && state.requestId <= 2)
    throw new Error("Rapid fixture did not supersede helper replies")
Connections {
    target: root.state
    function onLastCodeChanged() {
        if (root.state.lastCode === "prefetch_limit") {
            if (root.state.requestId <= 2)
                throw new Error("Helper reply was not superseded");
            root.observedSuperseded = true;
            console.log("SUPERSEDED_REPLY_OBSERVED");
        }
    }
}
function capture(name, done) {
    menu.grabToImage(image => {
        if (!image.saveToFile(root.panelDirectory + "/" + name + ".png"))
            throw new Error("Capture failed");
        done();
    });
}
Timer { interval: 35; running: true; repeat: true; onTriggered: {
    if (step === 0 && state.snapshot.status === "ready"
            && state.preloadCache.some(value => value.first === "2027-01-31")) {
        step = 1;
        capturing = true;
        capture("before", () => { capturing = false; });
    } else if (step === 1 && !capturing) {
        capturing = true;
        menu.select(new Date(2026, 9 + offsets[transition], 1), false);
        console.log("FRAME", transition, state.snapshot.status, state.snapshot.first,
                    state.snapshot.events[0]?.title, menu.implicitHeight);
        const expectedRequest = state.requestId;
        capture("transition-" + transition, () => {
            // Check the snapshot on the rendered frame too, not only on press.
            console.log("RENDERED_FRAME", transition, state.snapshot.status, state.snapshot.first,
                        state.snapshot.events[0]?.title,
                        state.snapshot.id === expectedRequest && state.snapshot.first === state.first);
            transition++;
            capturing = false;
            if (transition === offsets.length)
                step = 2;
        });
    } else if (step === 2 && observedSuperseded && state.snapshot.status === "ready"
            && state.snapshot.generation === state.requestId) {
        step = 3;
        capture("after", () => { console.log("CALENDAR_OK"); Qt.quit(); });
    }
} }
'''.replace("OFFSETS", json.dumps(offsets)), images=tuple(ranges[i][0] for i in offsets), month_fade=False)

    def test_month_comparison_setting_reaches_the_reader_and_changes_live(self):
        self.run_fixture(
            "for line in sys.stdin: emit(json.loads(line))",
            '''Timer { interval: 20; running: true; onTriggered: {
    if (state.monthFadeTogether !== true)
        throw new Error("Together setting did not reach the reader");
    panelSettings.snapshot = {appearance: {calendarMonthFadeTogether: false}};
    if (state.monthFadeTogether !== false)
        throw new Error("Opaque comparison did not reach the reader live");
    panelSettings.snapshot = {appearance: {calendarMonthFadeTogether: true}};
    if (state.monthFadeTogether !== true)
        throw new Error("Together comparison did not recover live");
    console.log("CALENDAR_OK"); Qt.quit();
} }''')

    def test_preloads_are_correlated_and_invalidated_during_navigation(self):
        for reason in ("sources_changed", "events_changed"):
            with self.subTest(reason=reason):
                self.run_fixture(
                    '''import time
for line in sys.stdin:
    request=json.loads(line)
    if request['id'] == 1:
        emit(request,generation=10)
        emit(dict(request,first='2026-11-01',last='2026-12-13'),preload=True,generation=10)
        emit(dict(request,first='2026-12-01',last='2027-01-12'),preload=True,generation=9)
        emit(dict(request,id=0,first='2027-01-01',last='2027-02-12'),preload=True,generation=10)
    else:
        # Invalidation for the superseded request still fences cached private
        # facts while navigation waits, including late speculative replies.
        emit(dict(request,id=1),'loading',reason=REASON,events=[],generation=11)
        emit(request,preload=True,generation=10)
        time.sleep(.15)
        emit(request,generation=11)
        emit(dict(request,first='2026-11-01',last='2026-12-13'),preload=True,generation=10)
'''.replace("REASON", repr(reason)),
                    '''
property int step: 0
Timer { interval: 20; running: true; repeat: true; onTriggered: {
    if (step === 0) { state.requestRange(new Date(2026, 9, 1, 12)); step = 1; }
    else if (step === 1 && state.preloadCache.length >= 2) {
        if (state.preloadCache.length !== 2 || state.snapshot.first !== "2026-10-01")
            throw new Error("Uncorrelated preload admitted or replaced foreground");
        state.requestRange(new Date(2027, 1, 1, 12));
        if (state.eventState.kind !== "unknown" || state.snapshot.events.length)
            throw new Error("True miss retained wrong-month details");
        step = 2;
    } else if (step === 2 && state.preloadCache.length === 0) {
        if (state.preloadCache.length || state.rangeCache.length || state.snapshot.events.length
                || state.snapshot.accounts.length || state.preloadGeneration !== -1)
            throw new Error("Invalidation retained speculative private facts");
        step = 3;
    } else if (step === 3 && state.snapshot.status === "ready") {
        if (state.preloadCache.length !== 1 || state.preloadCache[0].first !== state.first
                || state.preloadGeneration !== 11)
            throw new Error("Previous epoch repopulated preload cache");
        console.log("CALENDAR_OK"); Qt.quit();
    }
} }
''')

    def test_old_request_preload_is_rejected_then_current_replay_keeps_future_visit_ready(self):
        self.run_fixture(
            '''import time
first=json.loads(sys.stdin.readline())
emit(first,generation=1)
second=json.loads(sys.stdin.readline())
assert second['id'] == 2 and second['first'] == '2026-11-01'
future=dict(first,first='2026-11-29',last='2027-01-10')
# Deterministic pipe race: this chunk was prefetched for request 1, but
# its old-id publication arrives only after the UI has sent request 2.
emit(future,preload=True,generation=1)
print(json.dumps(dict(operation='prefetch_limit')),file=sys.stderr,flush=True)
time.sleep(.15)
emit(second,generation=2)
emit(dict(future,id=second['id']),preload=True,generation=2)
third=json.loads(sys.stdin.readline())
assert third['id'] == 3 and third['first'] == future['first'] and third['last'] == future['last']
emit(third,generation=3)
for line in sys.stdin:
    emit(json.loads(line))
''',
            '''
property int step: 0
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (step === 0) { state.requestRange(new Date(2026, 8, 27, 12)); step = 1; }
    else if (step === 1 && state.snapshot.status === "ready") {
        state.requestRange(new Date(2026, 10, 1, 12)); step = 2;
    } else if (step === 2 && state.lastCode === "prefetch_limit") {
        if (state.snapshot.status !== "loading" || state.preloadCache.length !== 1
                || state.preloadGeneration !== -1)
            throw new Error("Old-id preload was admitted during navigation");
        step = 3;
    } else if (step === 3) {
        const held = state.preloadCache.find(value => value.first === "2026-11-29");
        if (state.snapshot.status === "loading" && held)
            throw new Error("Late old-id preload was admitted");
        if (held && state.snapshot.status === "ready") {
            if (held.id !== 2 || held.generation !== 2 || state.snapshot.first !== "2026-11-01")
                throw new Error("Replay was uncorrelated or changed visible data");
            state.requestRange(new Date(2026, 10, 29, 12));
            if (state.snapshot.status !== "ready" || state.snapshot.first !== "2026-11-29"
                    || state.snapshot.events[0].title !== "2026-11-29")
                throw new Error("Future navigation lost its replayed chunk");
            step = 4;
        }
    } else if (step === 4 && state.snapshot.generation === 3) {
        console.log("CALENDAR_OK"); Qt.quit();
    }
} }
''')

    def test_preload_stream_does_not_extend_idle_watchdog(self):
        self.run_fixture(
            '''from pathlib import Path
import time
marker=Path(__file__).with_name('started')
first=not marker.exists()
marker.touch()
request=json.loads(sys.stdin.readline())
emit(request,generation=1)
if first:
    while True:
        emit(dict(request,first='2026-11-01',last='2026-12-13'),preload=True,generation=1)
        time.sleep(.02)
for line in sys.stdin:
    emit(json.loads(line),generation=2)
''',
            '''
property bool interrupted: false
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (!state.first) state.requestRange(new Date(2026, 9, 1, 12));
    if (state.lastCode === "query_timeout" && state.failures > 0) {
        if (state.preloadCache.length || state.rangeCache.length || state.snapshot.events.length)
            throw new Error("Watchdog retained replayed contents");
        interrupted = true;
    }
    if (interrupted && state.snapshot.status === "ready") {
        console.log("CALENDAR_OK"); Qt.quit();
    }
} }
''', setup="state.idleDeadlineMs = 250;")

    def test_shell_flag_selects_protocol_v2_by_default_and_v1_rollback(self):
        for flag, version in ((None, 2), ("1", 2), ("0", 1)):
            with self.subTest(flag=flag):
                self.run_fixture(
                    f"for line in sys.stdin:\n    request=json.loads(line)\n    assert request['version']=={version}\n    emit(request)\n",
                    '''
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (!state.first) state.requestRange(new Date(2026, 9, 1, 12));
    else if (state.snapshot.status === "ready") {
        if (state.snapshot.version !== VERSION) throw new Error("Wrong protocol");
        console.log("CALENDAR_OK"); Qt.quit();
    }
} }
'''.replace("VERSION", str(version)), flag=flag)

    def test_v2_navigation_bypasses_legacy_send_debounce(self):
        self.run_fixture(
            "for line in sys.stdin:\n    emit(json.loads(line))\n",
            '''
property int step: 0
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (!state.first) state.requestRange(new Date(2026, 9, 1, 12));
    else if (state.snapshot.status === "ready" && step === 0) {
        state.requestRange(new Date(2026, 10, 1, 12)); step = 1;
    } else if (step === 1 && state.snapshot.status === "ready") {
        console.log("CALENDAR_OK"); Qt.quit();
    }
} }
''', setup="state.sendDelayMs = 20000;")

    def test_prefetch_limit_diagnostic_preserves_ready_foreground(self):
        self.run_fixture(
            '''for line in sys.stdin:
    emit(json.loads(line))
    print(json.dumps(dict(operation='prefetch_limit')),file=sys.stderr,flush=True)
''',
            '''
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (!state.first) state.requestRange(new Date(2026, 9, 1, 12));
    else if (state.lastCode === "prefetch_limit" && state.snapshot.status === "ready") {
        if (state.snapshot.status !== "ready" || state.snapshot.events.length !== 1
                || state.stopping || state.terminalCode) throw new Error("Prefetch limit poisoned foreground");
        console.log("CALENDAR_OK"); Qt.quit();
    }
} }
''')

    def test_superseded_event_change_clears_every_qml_range_and_accepts_watch_failure_code(self):
        self.run_fixture(
            '''for line in sys.stdin:
    request=json.loads(line)
    emit(request)
    if request['id'] == 2:
        emit(dict(request,id=1,first='2026-10-01',last='2026-11-12'),
             'loading',reason='events_changed',events=[])
    if request['id'] == 3:
        print(json.dumps(dict(operation='calendar_watch_failed')),file=sys.stderr,flush=True)
''',
            '''
property int step: 0
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (step === 0) {
        state.requestRange(new Date(2026, 9, 1, 12)); step = 1;
    } else if (step === 1 && state.snapshot.status === "ready") {
        state.requestRange(new Date(2026, 10, 1, 12)); step = 2;
    } else if (step === 2 && state.snapshot.status === "loading" && state.rangeCache.length === 0) {
        state.requestRange(new Date(2026, 9, 1, 12));
        if (state.snapshot.status !== "loading" || state.snapshot.events.length) throw new Error("Stale event cache");
        step = 3;
    } else if (step === 3 && state.snapshot.status === "ready" && state.lastCode === "calendar_watch_failed") {
        if (state.stopping) throw new Error("Watch failure code was rejected");
        console.log("CALENDAR_OK"); Qt.quit();
    }
} }
''')

    def test_range_cache_is_immediate_bounded_and_source_change_invalidates_all_ranges(self):
        self.run_fixture(
            '''import time
for line in sys.stdin:
    request=json.loads(line)
    if request['id'] == 3:
        emit(request, 'loading', events=[])
        time.sleep(.1)
        emit(request, events=[dict(id='a'*64,title='refreshed',allDay=False,start=1,end=2,
                                  first=request['first'],last=request['last'])])
    else:
        emit(request)
    if request['id'] == 6:
        time.sleep(.1)
        emit(request, 'loading', reason='sources_changed', events=[])
''',
            '''
property int step: 0
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (step === 0) {
        state.requestRange(new Date(2026, 9, 1, 12)); step = 1;
    } else if (step === 1 && state.snapshot.status === "ready") {
        state.requestRange(new Date(2026, 10, 1, 12)); step = 2;
        if (state.eventState.kind !== "unknown") throw new Error("Unheld range claimed data");
    } else if (step === 2 && state.snapshot.status === "ready") {
        state.requestRange(new Date(2026, 9, 1, 12)); step = 3;
        if (state.snapshot.status !== "ready" || state.snapshot.events[0].title !== "2026-10-01")
            throw new Error("Held range did not show synchronously");
    } else if (step === 3) {
        if (state.snapshot.status !== "ready" || state.rangeCache.length !== 2)
            throw new Error("Loading discarded held cache");
        if (state.snapshot.events[0].title === "refreshed") {
            state.requestRange(new Date(2026, 11, 1, 12)); step = 4;
        }
    } else if (step === 4 && state.snapshot.status === "ready") {
        state.requestRange(new Date(2027, 0, 1, 12)); step = 5;
    } else if (step === 5 && state.snapshot.status === "ready") {
        if (state.rangeCache.length !== 3 || state.rangeCache.some(value => value.first === "2026-11-01"))
            throw new Error("Oldest unused range not evicted");
        state.requestRange(new Date(2027, 1, 1, 12)); step = 6;
    } else if (step === 6 && state.snapshot.reason === "sources_changed") {
        if (state.rangeCache.length || state.snapshot.events.length || state.eventState.kind !== "unknown")
            throw new Error("Source change kept cached contents");
        console.log("CALENDAR_OK"); Qt.quit();
    }
} }
''')

    def test_v1_rollback_keeps_legacy_stale_diagnostic_behavior_without_cache(self):
        self.run_fixture(
            '''import time
request=json.loads(sys.stdin.readline())
assert request['version'] == 1
emit(request)
time.sleep(.15)
print(json.dumps(dict(operation='output_limit')),file=sys.stderr,flush=True)
for line in sys.stdin:
    pass
''',
            '''
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (!state.first) state.requestRange(new Date(2026, 9, 1, 12));
    if (state.snapshot.status === "stale") {
        if (!state.snapshot.events.length || state.rangeCache.length || state.eventState.kind !== "offline")
            throw new Error("Rollback changed legacy diagnostics or enabled cache");
        console.log("CALENDAR_OK"); Qt.quit();
    }
} }
''', flag="0")

    def test_exit_clears_cache_and_is_unknown_until_restart_reply(self):
        self.run_fixture(
            '''from pathlib import Path
import time
marker=Path(__file__).with_name('started')
first=not marker.exists()
marker.touch()
request=json.loads(sys.stdin.readline())
if first:
    emit(request)
    time.sleep(.15)
    sys.exit(1)
time.sleep(.15)
emit(request)
for line in sys.stdin:
    emit(json.loads(line))
''',
            '''
property int step: 0
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (step === 0) { state.requestRange(new Date(2026, 9, 1, 12)); step = 1; }
    else if (step === 1 && state.snapshot.status === "ready") step = 2;
    else if (step === 2 && state.failures > 0) {
        if (state.eventState.kind !== "unknown" || state.rangeCache.length || state.snapshot.events.length)
            throw new Error("Exit retained contents or claimed unavailable early");
        step = 3;
    } else if (step === 3 && state.snapshot.status === "ready") {
        if (state.failures !== 0) throw new Error("Reply did not reset backoff");
        console.log("CALENDAR_OK"); Qt.quit();
    }
} }
''')

    def test_three_starts_without_reply_are_unavailable_not_before(self):
        self.run_fixture(
            '''from pathlib import Path
import time
marker=Path(__file__).with_name('starts')
starts=int(marker.read_text()) if marker.exists() else 0
marker.write_text(str(starts+1))
if starts < 3:
    sys.exit(1)
request=json.loads(sys.stdin.readline())
emit(request,'loading',events=[])
time.sleep(.15)
emit(request)
for line in sys.stdin:
    emit(json.loads(line))
''',
            '''
property bool exhausted: false
Timer { interval: 5; running: true; repeat: true; onTriggered: {
    if (!exhausted && state.failures < 3 && state.eventState.kind !== "unknown")
        throw new Error("Unavailable before three failed starts");
    if (!exhausted && state.failures >= 3) {
        state.requestRange(new Date(2026, 9, 1, 12));
        exhausted = true;
    }
    if (exhausted && state.failures >= 3 && state.eventState.kind !== "unavailable")
        throw new Error("Navigation or loading hid exhausted retries");
    if (exhausted && state.snapshot.status === "ready") {
        if (state.failures !== 0) throw new Error("Recovery did not reset failures");
        console.log("CALENDAR_OK"); Qt.quit();
    }
} }
''')

    def test_superseded_source_change_clears_every_cached_event_and_account(self):
        self.run_fixture(
            '''import time
previous=None
for line in sys.stdin:
    request=json.loads(line)
    if request['id'] == 3:
        emit(previous,'loading',reason='sources_changed',events=[])
        time.sleep(.15)
        emit(request)
    else:
        emit(request,accounts=[dict(provider='google',state='signin',selected=True)])
    previous=request
''',
            '''
property int step: 0
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (step === 0) { state.requestRange(new Date(2026, 9, 1, 12)); step = 1; }
    else if (step === 1 && state.snapshot.status === "ready") {
        state.requestRange(new Date(2026, 10, 1, 12)); step = 2;
    } else if (step === 2 && state.snapshot.status === "ready") {
        if (state.rangeCache.length !== 2) throw new Error("Fixture did not hold both ranges");
        state.requestRange(new Date(2026, 9, 1, 12));
        if (!state.snapshot.events.length || !state.snapshot.accounts.length)
            throw new Error("Fixture did not restore held details");
        step = 3;
    } else if (step === 3 && state.snapshot.status === "loading") {
        if (state.rangeCache.length || state.snapshot.events.length || state.snapshot.accounts.length)
            throw new Error("Superseded invalidation kept private details");
        step = 4;
    } else if (step === 4 && state.snapshot.status === "ready") {
        if (state.snapshot.id !== 3 || state.snapshot.accounts.length)
            throw new Error("New range did not replace invalidated account facts");
        console.log("CALENDAR_OK"); Qt.quit();
    }
} }
''')

    def test_malformed_stderr_flood_cannot_extend_forced_kill_deadline(self):
        self.run_fixture(
            '''from pathlib import Path
import signal,time
marker=Path(__file__).with_name('started')
first=not marker.exists()
marker.touch()
request=json.loads(sys.stdin.readline())
if first:
    signal.signal(signal.SIGTERM,signal.SIG_IGN)
    while True:
        print('malformed diagnostic',file=sys.stderr,flush=True)
        time.sleep(.005)
else:
    emit(request)
    for line in sys.stdin:
        emit(json.loads(line))
''',
            '''
property bool interrupted: false
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (!state.first) state.requestRange(new Date(2026, 9, 1, 12));
    if (state.lastCode === "invalid_response" && state.failures > 0)
        interrupted = true;
    if (interrupted && state.snapshot.status === "ready") {
        console.log("CALENDAR_OK"); Qt.quit();
    }
} }
''')

    def test_stale_reply_resets_backoff_and_logs_only_constant_code_changes(self):
        output = self.run_fixture(
            '''import time
request=json.loads(sys.stdin.readline())
emit(request)
for code in ['calendar_read_failed','calendar_read_failed','ssl_failed','ssl_failed','calendar_read_failed']:
    print(json.dumps(dict(operation=code)),file=sys.stderr,flush=True)
    time.sleep(.03)
emit(request,'stale',reason='calendar_read_failed')
for line in sys.stdin:
    emit(json.loads(line))
''',
            '''
property bool armed: false
Timer { interval: 5; running: true; repeat: true; onTriggered: {
    if (!state.first) state.requestRange(new Date(2026, 9, 1, 12));
    if (!armed && state.snapshot.status === "ready") { state.failures = 4; armed = true; }
    if (armed && state.snapshot.status === "stale") {
        if (state.failures !== 0 || state.eventState.kind !== "refresh-failed" || !state.snapshot.events.length)
            throw new Error("Stale reply lost snapshot or backoff");
        console.log("CALENDAR_OK"); Qt.quit();
    }
} }
''')
        self.assertEqual(output.count("harmony-panel: calendar calendar_read_failed"), 2, output)
        self.assertEqual(output.count("harmony-panel: calendar ssl_failed"), 1, output)

    def test_no_request_for_unsupported_years_and_rapid_navigation_ignores_old_reply(self):
        self.run_fixture(
            '''import time
for line in sys.stdin:
    request=json.loads(line)
    assert request['first'][:4] not in ['1970','2101']
    if request['id'] == 1:
        time.sleep(.15)
    emit(request)
''',
            '''
property int step: 0
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (step === 0) {
        state.requestRange(new Date(1970, 11, 1, 12));
        state.requestRange(new Date(2101, 0, 1, 12));
        if (state.requestId !== 0 || state.first) throw new Error("Unsupported range admitted");
        state.requestRange(new Date(2026, 9, 1, 12)); step = 1;
    } else if (step === 1) {
        state.requestRange(new Date(2026, 10, 1, 12)); step = 2;
    } else if (step === 2 && state.snapshot.status === "ready") {
        if (state.snapshot.first !== "2026-11-01" || state.snapshot.id !== 2)
            throw new Error("Old reply replaced navigation");
        console.log("CALENDAR_OK"); Qt.quit();
    }
} }
''')

    def test_send_and_idle_watchdogs_kill_and_restart_unresponsive_helper(self):
        for idle in (False, True):
            with self.subTest(idle=idle):
                self.run_fixture(
                    '''from pathlib import Path
import signal,time
marker=Path(__file__).with_name('started')
first=not marker.exists()
marker.touch()
request=json.loads(sys.stdin.readline())
if first:
    signal.signal(signal.SIGTERM,signal.SIG_IGN)
    if IDLE:
        emit(request)
    time.sleep(5)
else:
    emit(request)
    for line in sys.stdin:
        emit(json.loads(line))
'''.replace("IDLE", str(idle)),
                    '''
property bool timedOut: false
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (!state.first) state.requestRange(new Date(2026, 9, 1, 12));
    if (state.lastCode === "query_timeout" && state.failures > 0) {
        timedOut = true;
        if (state.rangeCache.length || state.snapshot.events.length)
            throw new Error("Watchdog kept contents");
    }
    if (timedOut && state.snapshot.status === "ready") {
        console.log("CALENDAR_OK"); Qt.quit();
    }
} }
''', setup="state.replyDeadlineMs = 250; state.idleDeadlineMs = 350;")

    def test_terminal_codes_are_unavailable_and_untrusted_diagnostics_are_redacted(self):
        for code in ("registry_unavailable", "output_limit", "bridge_unavailable"):
            with self.subTest(code=code):
                self.run_fixture(
                    f"request=json.loads(sys.stdin.readline())\nprint(json.dumps(dict(operation='{code}')),file=sys.stderr,flush=True)\nfor line in sys.stdin: pass\n",
                    '''
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (!state.first) state.requestRange(new Date(2026, 9, 1, 12));
    if (state.terminalCode) {
        if (state.eventState.kind !== "unavailable" || state.rangeCache.length)
            throw new Error("Terminal code did not clear state");
        console.log("CALENDAR_OK"); Qt.quit();
    }
} }
''')
        self.run_fixture(
            "request=json.loads(sys.stdin.readline())\nprint('private-calendar native diagnostic',file=sys.stderr,flush=True)\nfor line in sys.stdin: pass\n",
            '''
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (!state.first) state.requestRange(new Date(2026, 9, 1, 12));
    if (state.lastCode === "invalid_response") { console.log("CALENDAR_OK"); Qt.quit(); }
} }
''')


if __name__ == "__main__":
    unittest.main()
