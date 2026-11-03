"""Run real QML pipe controller against a fake helper, offscreen and bus-free."""

import os
import subprocess
import tempfile
import unittest
from pathlib import Path


class WirelessNativeTests(unittest.TestCase):
    def test_pair_phase_and_code_sent_precede_settlement_and_reset_on_request_and_loss(self):
        self.run_fixture(
            '''import json,sys
def emit(request_id=0,busy=False,phase='',sent=False,error='',code='',withdrawal=0):
    print(json.dumps(dict(snapshot=dict(adapters=[],entries=[]),ready=True,error=error,code=code,busy=busy,requestId=request_id,phase=phase,codeSent=sent,promptWithdrawal=withdrawal)),flush=True)
emit()
pair = json.loads(sys.stdin.readline())
assert pair['action'] == 'pair'
request_id = pair['requestId']
emit(request_id,True,'pairing')
assert json.loads(sys.stdin.readline())['action'] == 'advance'
emit(request_id,True,'pairing',True)
assert json.loads(sys.stdin.readline())['action'] == 'advance'
emit(request_id,True,'connecting',True,withdrawal=1)
assert json.loads(sys.stdin.readline())['action'] == 'advance'
emit(request_id,False,'connecting',True,'Pair outcome','AuthenticationFailed',1)
retry = json.loads(sys.stdin.readline())
assert retry['action'] == 'pair' and retry['requestId'] > request_id
emit(retry['requestId'],withdrawal=1)
for line in sys.stdin: pass
''',
            '''
property int step: 0
property bool settledWithMetadata: false
Panel.WirelessController { id: controller; kind: "bluetooth" }
Connections { target: controller; function onBusyChanged() {
    if (!controller.busy && controller.errorCode === "AuthenticationFailed")
        settledWithMetadata = controller.phase === "connecting" && controller.codeSent && controller.replyRequestId === controller.requestId;
} }
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (step === 0 && controller.ready) {
        if (controller.phase || controller.codeSent) throw new Error("Non-default initial metadata");
        controller.request("pair", "/device", null, controller.acquire()); step = 1;
    } else if (step === 1 && controller.phase === "pairing" && controller.busy) {
        if (controller.codeSent) throw new Error("Code sent before response");
        controller.send({action:"advance"}); step = 2;
    } else if (step === 2 && controller.codeSent) {
        if (controller.phase !== "pairing") throw new Error("Unexpected response phase");
        controller.send({action:"advance"}); step = 3;
    } else if (step === 3 && controller.phase === "connecting") {
        if (!controller.codeSent || !controller.busy || controller.promptWithdrawal !== 1) throw new Error("Lost live phase metadata");
        controller.send({action:"advance"}); step = 4;
    } else if (step === 4 && !controller.busy) {
        if (!settledWithMetadata) throw new Error("Settled before outcome metadata");
        controller.request("pair", "/device", null, controller.lease);
        if (controller.phase || controller.codeSent || controller.promptWithdrawal !== 1) throw new Error("Previous attempt leaked into retry");
        step = 5;
    } else if (step === 5 && !controller.busy) {
        if (controller.phase || controller.codeSent || controller.replyRequestId !== controller.requestId)
            throw new Error("Fresh reply retained old metadata");
        controller.invalidate();
        if (controller.phase || controller.codeSent) throw new Error("Lost helper retained metadata");
        console.log("WIRELESS_OK"); Qt.quit();
    }
} }
''',
        )

    def test_discovery_pending_has_no_empty_claim_and_holds_no_pair_write_slot(self):
        self.run_fixture(
            '''import json,sys
def emit(request_id=0):
    print(json.dumps(dict(snapshot=dict(adapters=[dict(path='/adapter',powered=True,powerState='on')],entries=[]),ready=True,error='',busy=False,requestId=request_id)),flush=True)
emit()
scan = json.loads(sys.stdin.readline())
pair = json.loads(sys.stdin.readline())
assert scan['action'] == 'scan' and pair['action'] == 'pair'
emit(scan['requestId'])
emit(pair['requestId'])
for line in sys.stdin: assert json.loads(line)['action'] == 'cancel'
''',
            '''
property int step: 0
Panel.WirelessController { id: controller; kind: "bluetooth" }
Panel.WirelessControls { id: controls; controller: controller; flatPresentation: true; width: 328 }
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (step === 0 && controller.ready) {
        controls.reset(); controls.showAvailable = true;
        if (controls.inventoryEmpty) { console.log("EMPTY_BEFORE_DISCOVERY_REPLY"); Qt.quit(); return; }
        if (controller.busy || controller.pending) throw new Error("Discovery holds a write slot");
        controller.request("pair", "/device", null, controls.lease); step = 1;
    } else if (step === 1 && !controller.busy && !controller.scanPending) {
        console.log("WIRELESS_OK"); Qt.quit();
    }
} }
''',
        )

    def test_invalidated_reader_drops_its_previous_absent_daemon_claim_immediately(self):
        self.run_fixture(
            '''import json,sys
print(json.dumps(dict(snapshot=dict(adapters=[],entries=[]),ready=False,service='absent',error='',busy=False,requestId=0)),flush=True)
for line in sys.stdin: pass
''',
            '''
Panel.WirelessController { id: controller; kind: "bluetooth" }
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (controller.service !== "absent") return;
    controller.invalidate();
    if (controller.service || !controller.failed || controller.ready)
        throw new Error("Invalid reader retained a daemon-absence claim");
    console.log("WIRELESS_OK"); Qt.quit();
} }
''',
        )

    def test_bluetooth_service_absence_is_forwarded_and_cleared_on_recovery(self):
        self.run_fixture(
            '''import json,sys
def emit(ready,service):
    print(json.dumps(dict(snapshot=dict(adapters=[],entries=[]),ready=ready,service=service,error='',busy=False,requestId=0)),flush=True)
emit(False,'absent')
assert json.loads(sys.stdin.readline())['action'] == 'probe'
emit(True,'')
for line in sys.stdin: pass
''',
            '''
property int step: 0
Panel.WirelessController { id: controller; kind: "bluetooth" }
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (step === 0 && controller.service === "absent") {
        if (controller.ready || controller.unavailable) throw new Error("Absence became a helper failure");
        controller.send({action: "probe"}); step = 1;
    } else if (step === 1 && controller.ready) {
        if (controller.service) throw new Error("Absence survived recovery");
        console.log("WIRELESS_OK"); Qt.quit();
    }
} }
''',
        )

    def test_bluetooth_scan_does_not_hold_pair_before_start_acknowledgement(self):
        self.run_fixture(
            '''import json,sys
def emit(request_id=0):
    print(json.dumps(dict(snapshot=dict(adapters=[],entries=[]),ready=True,error='',busy=False,requestId=request_id)),flush=True)
emit()
scan = json.loads(sys.stdin.readline())
pair = json.loads(sys.stdin.readline())
assert scan['action'] == 'scan' and pair['action'] == 'pair'
assert pair['requestId'] == scan['requestId'] + 1
emit(scan['requestId'])
emit(pair['requestId'])
for line in sys.stdin: assert json.loads(line)['action'] == 'cancel'
''',
            '''
property int step: 0
Panel.WirelessController { id: controller; kind: "bluetooth" }
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (step === 0 && controller.ready) {
        const owner = controller.acquire();
        controller.request("scan", "/adapter", null, owner);
        if (controller.busy || controller.pending) throw new Error("Discovery holds frontend write slot");
        controller.request("pair", "/device", null, owner);
        if (controller.requestId !== 2 || !controller.busy) throw new Error("Pair waited for discovery");
        step = 1;
    } else if (step === 1 && !controller.busy) {
        console.log("WIRELESS_OK"); Qt.quit();
    }
} }
''',
        )

    def test_wifi_guarded_disconnect_and_known_forget_preserve_wire_targets(self):
        self.run_fixture(
            '''import json,sys
def emit(request_id=0):
    print(json.dumps(dict(snapshot=dict(adapters=[],entries=[]),ready=True,error='',code='',busy=False,requestId=request_id)),flush=True)
emit()
for action, target, value in [('disconnect','/station','/network'),('forget','/known',None)]:
    request = json.loads(sys.stdin.readline())
    assert (request['action'],request['target'],request['value']) == (action,target,value)
    emit(request['requestId'])
for line in sys.stdin: assert json.loads(line)['action'] == 'cancel'
''',
            '''
property int step: 0
property string owner: ""
Panel.WirelessController { id: controller; kind: "wifi" }
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (!controller.ready || controller.busy) return;
    if (step === 0) {
        owner = controller.acquire();
        controller.request("disconnect", "/station", "/network", owner); step = 1;
    } else if (step === 1) {
        controller.request("forget", "/known", null, owner); step = 2;
    } else {
        if (controller.errorCode || controller.errorText || controller.requestId !== 2)
            throw new Error("Guarded operation did not settle");
        console.log("WIRELESS_OK"); Qt.quit();
    }
} }
''',
        )

    def test_unavailable_holds_across_three_failed_starts_and_clears_only_on_ready(self):
        for kind in ("bluetooth", "wifi"):
            with self.subTest(kind=kind):
                self.run_fixture(
                    '''import json,time
from pathlib import Path
counter = Path(__file__).with_name('attempts')
attempt = int(counter.read_text()) + 1 if counter.exists() else 1
counter.write_text(str(attempt))
print(json.dumps(dict(snapshot=dict(adapters=[],entries=[],attempt=attempt),ready=attempt == 4,error='',busy=False,requestId=0)),flush=True)
if attempt == 4: time.sleep(.2)
''',
                    '''
property bool sawUnavailable: false
property bool sawReady: false
property bool sawUnknown: false
Panel.WirelessController { id: controller; kind: "KIND" }
Connections { target: controller
    function onUnavailableChanged() {
        if (controller.unavailable) sawUnavailable = true;
        else if (sawUnavailable && !controller.ready)
            throw new Error("Unavailable flickered during a retry");
    }
}
Timer { interval: 5; running: true; repeat: true; onTriggered: {
    if (controller.ready) {
        if (controller.unavailable || controller.snapshot.attempt !== 4 || !sawUnavailable)
            throw new Error("Ready did not clear unavailable after three failures");
        sawReady = true;
    }
    if (sawReady && !controller.ready && controller.snapshot.attempt === 4) {
        if (controller.unavailable) throw new Error("A previously ready helper must restart as Unknown");
        if (controller.errorText !== "Wireless controller unavailable; use external controls.")
            throw new Error("Legacy copy changed");
        sawUnknown = true;
    }
    if (controller.snapshot.attempt >= 5 && controller.unavailable) {
        if (!sawReady || !sawUnknown || controller.ready)
            throw new Error("Failed restart did not become unavailable");
        console.log("WIRELESS_OK"); Qt.quit();
    }
} }
'''.replace("KIND", kind),
                    timeout=26,
                )

    def test_wifi_scan_does_not_block_connect_before_acknowledgement(self):
        self.run_fixture(
            '''import json,sys
snapshot = dict(adapters=[], entries=[])
def emit(request_id=0, busy=False):
    print(json.dumps(dict(snapshot=snapshot,ready=True,error='',busy=busy,requestId=request_id)),flush=True)
emit()
scan = json.loads(sys.stdin.readline())
join = json.loads(sys.stdin.readline())
assert scan['action'] == 'scan' and join['action'] == 'connect'
assert join['requestId'] == scan['requestId'] + 1
emit(scan['requestId'])
emit(join['requestId'])
for line in sys.stdin: assert json.loads(line)['action'] == 'cancel'
''',
            '''
property int step: 0
Panel.WirelessController { id: controller; kind: "wifi" }
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (step === 0 && controller.ready) {
        const owner = controller.acquire();
        controller.request("scan", "/station", null, owner);
        if (controller.busy || controller.pending) throw new Error("Scan holds frontend write slot");
        controller.request("connect", "/network", null, owner);
        if (controller.requestId !== 2 || !controller.busy) throw new Error("Choice waited for scan acknowledgement");
        step = 1;
    } else if (step === 1 && !controller.busy) {
        console.log("WIRELESS_OK"); Qt.quit();
    }
} }
''',
        )

    def test_only_same_lease_wifi_connect_supersedes_while_busy(self):
        self.run_fixture(
            '''import json,sys,time
snapshot = dict(adapters=[], entries=[])
def emit(request_id=0, busy=False, code=''):
    print(json.dumps(dict(snapshot=snapshot,ready=True,error='',code=code,busy=busy,requestId=request_id)),flush=True)
emit()
first = json.loads(sys.stdin.readline())
assert first['action'] == 'connect'
emit(first['requestId'], True)
second = json.loads(sys.stdin.readline())
assert second['action'] == 'connect' and second['target'] == '/second' and second['lease'] == first['lease']
assert second['requestId'] == first['requestId'] + 1
emit(first['requestId'], False, 'Superseded')
time.sleep(.05)
emit(second['requestId'])
for line in sys.stdin: assert json.loads(line)['action'] == 'cancel'
''',
            '''
property int step: 0
property string owner: ""
Panel.WirelessController { id: controller; kind: "wifi" }
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (step === 0 && controller.ready) {
        owner = controller.acquire();
        controller.request("connect", "/first", null, owner);
        controller.request("connect", "/foreign", null, "other");
        controller.request("scan", "/station", null, owner);
        controller.request("power", "/station", false, owner);
        if (controller.requestId !== 1) throw new Error("Unrelated request preempted");
        controller.request("connect", "/second", null, owner);
        if (controller.requestId !== 2 || !controller.busy) throw new Error("New choice refused");
        step = 1;
    } else if (step === 1 && !controller.busy) {
        if (controller.errorCode || controller.requestId !== 2) throw new Error("Moot settlement completed newer choice");
        console.log("WIRELESS_OK"); Qt.quit();
    }
} }
''',
        )

    def test_error_code_and_passphrase_attempt_reach_controller(self):
        self.run_fixture(
            '''import json,sys
snapshot = dict(adapters=[], entries=[])
print(json.dumps(dict(snapshot=snapshot,ready=True,error='Legacy failure',code='Unconfirmed',passphraseSent=True,busy=False,requestId=0)),flush=True)
for line in sys.stdin: pass
''',
            '''
Panel.WirelessController { id: controller; kind: "wifi" }
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (!controller.ready) return;
    if (controller.errorCode !== "Unconfirmed" || !controller.passphraseSent || controller.errorText !== "Legacy failure")
        throw new Error("Failure fields lost");
    console.log("WIRELESS_OK"); Qt.quit();
} }
''',
        )

    def run_fixture(self, helper, body, timeout=12):
        panel = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory(
            prefix="wireless-native-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            (root / "WirelessController.qml").symlink_to(
                panel / "WirelessController.qml"
            )
            for name in ("WirelessControls.qml", "WirelessEntry.qml", "NetworkMenu.qml", "NetworkActions.qml", "NetworkAction.qml", "NetworkConnection.qml", "NetworkIcon.qml", "NetworkPower.qml", "Network.js", "UtilityIcon.qml", "GlyphIcon.qml", "CustomIcon.qml", "AudioIcons.js", "BatteryIcon.qml", "Battery.js", "HeavyIcon.qml", "assets", "components"):
                (root / name).symlink_to(panel / name)
            (root / "wireless_control.py").write_text(helper)
            (root / "shell.qml").write_text(
                'import QtQuick\nimport Quickshell\nimport "." as Panel\nScope {\n'
                + body
                + "\n}\n"
            )
            runtime = root / "runtime"
            runtime.mkdir(mode=0o700)
            env = os.environ | {
                "QT_QPA_PLATFORM": "offscreen",
                "XDG_RUNTIME_DIR": str(runtime),
                "XDG_CACHE_HOME": str(root / "cache"),
                "XDG_STATE_HOME": str(root / "state"),
            }
            env.pop("WAYLAND_DISPLAY", None)
            result = subprocess.run(
                ["quickshell", "--path", str(root)],
                env=env,
                capture_output=True,
                text=True,
                timeout=timeout,
                check=False,
            )
            output = result.stdout + result.stderr
            self.assertEqual(0, result.returncode, output)
            self.assertIn("WIRELESS_OK", output)
            self.assertNotIn("synthetic-password", output)
            self.assertNotIn("Error:", output)

    def test_private_prompt_protocol_readback_and_stale_lease(self):
        self.run_fixture(
            """import json,sys
snapshot = dict(adapters=[dict(path='/station',name='wlan0',powered=True)], entries=[])
def emit(busy=False, request_id=0, prompt=None):
    print(json.dumps(dict(snapshot=snapshot, ready=True,error='',busy=busy,requestId=request_id,prompt=prompt,discovering=False)),flush=True)
emit()
request = json.loads(sys.stdin.readline())
assert request['action'] == 'connect'
emit(True,request['requestId'],dict(id='prompt-1',requestId=request['requestId'],lease=request['lease'],kind='RequestPassphrase',name='Synthetic network',display=False,code=''))
reply = json.loads(sys.stdin.readline())
assert reply['action'] == 'respond' and reply['value'] == 'synthetic-password'
assert reply['lease'] == request['lease'] and reply['promptId'] == 'prompt-1'
del reply
snapshot['entries'] = [dict(path='/network', connected=True)]
emit(False, request['requestId'])
for line in sys.stdin:
    assert json.loads(line)['action'] == 'cancel'
""",
            """
property int step: 0
property string lease: ""
Panel.WirelessController { id: controller; kind: "wifi" }
Timer {
    interval: 20; running: true; repeat: true
    onTriggered: {
        if (step === 0 && controller.ready) {
            lease = controller.acquire();
            controller.request("connect", "/network", null, lease);
            if (!controller.busy || controller.snapshot.entries.length)
                throw new Error("Optimistic readback");
            step = 1;
        } else if (step === 1 && controller.prompt) {
            controller.respond("other", "prompt-1", "incorrect");
            if (!controller.prompt)
                throw new Error("Wrong owner consumed prompt");
            controller.respond(lease, "prompt-1", "synthetic-password");
            step = 2;
        } else if (step === 2 && !controller.busy) {
            if (!controller.snapshot.entries[0].connected || controller.prompt)
                throw new Error("Readback or prompt cleanup");
            controller.release(lease);
            console.log("WIRELESS_OK");
            Qt.quit();
        }
    }
}
""",
        )

    def test_power_latest_intent_replays_only_after_correlated_settlement(self):
        for action in ("power", "connect", "disconnect", "forget", "trust"):
            with self.subTest(action=action):
                self.run_fixture(
                    '''import json,sys,time
snapshot = dict(adapters=[dict(path='/adapter',powered=True)], entries=[])
def emit(request_id=0, busy=False):
    print(json.dumps(dict(snapshot=snapshot,ready=True,error='',busy=busy,requestId=request_id)),flush=True)
emit()
first = json.loads(sys.stdin.readline())
time.sleep(.08)
if first['action'] == 'power':
    assert first['value'] is False
    snapshot['adapters'][0]['powered'] = False
emit(first['requestId'] - 1)
time.sleep(.08)
emit(first['requestId'])
second = json.loads(sys.stdin.readline())
assert second['action'] == 'power' and second['value'] == (first['action'] == 'power')
snapshot['adapters'][0]['powered'] = second['value']
emit(second['requestId'])
for line in sys.stdin:
    assert json.loads(line)['action'] == 'cancel'
''',
                    '''
property int step: 0
property string owner: ""
Panel.WirelessController { id: controller }
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (step === 0 && controller.ready) {
        owner = controller.acquire();
        if ("ACTION" === "power") {
            controller.requestPower("/adapter", false, owner);
            controller.requestPower("/adapter", true, owner);
        } else {
            controller.request("ACTION", "/device", null, owner);
            controller.requestPower("/adapter", false, owner);
        }
        if (controller.requestId !== 1 || !controller.busy)
            throw new Error("Power did not wait for first write");
        step = 1;
    } else if (step === 1 && controller.requestId === 2 && !controller.busy) {
        if (controller.powerIntent !== null || controller.snapshot.adapters[0].powered !== ("ACTION" === "power"))
            throw new Error("Latest intent not confirmed");
        controller.release(owner);
        step = 2;
    } else if (step === 2) {
        if (controller.requestId !== 2) throw new Error("Duplicate replay");
        console.log("WIRELESS_OK"); Qt.quit();
    }
} }
'''.replace("ACTION", action),
                )

    def test_power_failure_returns_observed_value_and_names_failed_request(self):
        self.run_fixture(
            '''import json,sys,time
snapshot = dict(adapters=[dict(path='/adapter',powered=True)],entries=[])
def emit(request_id=0, error=''):
    print(json.dumps(dict(snapshot=snapshot,ready=True,error=error,busy=False,requestId=request_id)),flush=True)
emit()
request = json.loads(sys.stdin.readline())
time.sleep(.05)
emit(request['requestId'], 'Synthetic failure')
for line in sys.stdin:
    assert json.loads(line)['action'] == 'cancel'
''',
            '''
property int step: 0
Panel.WirelessController { id: controller }
Timer { interval: 10; running: true; repeat: true; onTriggered: {
    if (step === 0 && controller.ready) {
        const owner = controller.acquire();
        controller.requestPower("/adapter", false, owner);
        controller.requestPower("/adapter", true, owner);
        step = 1;
    } else if (step === 1 && !controller.busy) {
        if (controller.powerIntent !== null || controller.requestId !== 1 || !controller.snapshot.adapters[0].powered)
            throw new Error("Failed power replayed or changed readback");
        if (controller.powerError !== "Could not turn Bluetooth off.")
            throw new Error("Failure names latest intent instead of failed request");
        console.log("WIRELESS_OK"); Qt.quit();
    }
} }
''',
        )

    def test_disabled_controller_never_launches_helper(self):
        self.run_fixture(
            'raise RuntimeError("Disabled helper launched")\n',
            """
Panel.WirelessController { id: controller; active: false }
Timer { interval: 100; running: true; onTriggered: {
    if (controller.ready || controller.busy || controller.unavailable) throw new Error("Disabled controller active");
    console.log("WIRELESS_OK"); Qt.quit();
} }
""",
        )

    def test_inline_prompt_survives_missing_entry_and_popup_lease_transfer(self):
        self.run_fixture(
            """import json,sys
entry = dict(path='/network', adapter='/station', name='Synthetic network', connected=False, saved=False, available=True, known='', security='psk', signal=70)
snapshot = dict(adapters=[dict(path='/station',name='wlan0',powered=True,connected=False,state='disconnected',network='',scanning=False)], entries=[entry])
def emit(busy=False, request_id=0, prompt=None):
    print(json.dumps(dict(snapshot=snapshot,ready=True,error='',busy=busy,requestId=request_id,prompt=prompt,discovering=False)),flush=True)
emit()
for line in sys.stdin:
    request = json.loads(line)
    if request['action'] == 'cancel':
        continue
    if request['action'] == 'scan':
        emit(False, request['requestId'])
        continue
    assert request['action'] == 'connect' and request['target'] == '/network'
    snapshot['entries'] = []
    emit(True, request['requestId'], dict(id='prompt-1',requestId=request['requestId'],lease=request['lease'],kind='RequestPassphrase',name='Synthetic network',display=False,code=''))
""",
            """
property int step: 0
Panel.WirelessController { id: backend; kind: "wifi" }
Panel.NetworkMenu { id: first; controller: backend; width: 328; animationsEnabled: false }
Panel.NetworkMenu { id: second; controller: backend; width: 328; animationsEnabled: false }
function child(item, name) {
    if (item.objectName === name) return item;
    for (const node of item.children || []) {
        const found = child(node, name);
        if (found) return found;
    }
    return null;
}
Timer {
    interval: 20; running: true; repeat: true
    onTriggered: {
        if (step === 0 && backend.ready) {
            first.reset();
            first.chooseNetwork();
            first.actions.connectEntry("/network");
            step = 1;
        } else if (step === 1 && first.actions.prompt && child(first, "credentials").showing) {
            if (backend.snapshot.entries.length || first.actions.displayedEntries[0].path !== "/network")
                throw new Error("Pending entry was not retained");
            const field = child(first, "passwordField");
            if (!field || !field.visible) throw new Error("Inline prompt missing");
            field.text = "synthetic-password";
            backend.snapshot = Object.assign({}, backend.snapshot);
            if (child(first, "passwordField") !== field || field.text !== "synthetic-password")
                throw new Error("Refresh replaced the draft");
            const requestId = backend.requestId;
            second.reset();
            if (field.text || first.actions.prompt || first.actions.ownsLease)
                throw new Error("Stale popup retained credentials");
            first.actions.respond("prompt-1", "synthetic-password");
            first.closed();
            if (backend.lease !== second.actions.owner) throw new Error("Stale close released new owner");
            if (backend.requestId !== requestId) throw new Error("Lease transfer replayed a request");
            second.closed();
            console.log("WIRELESS_OK"); Qt.quit();
        }
    }
}
""",
        )


if __name__ == "__main__":
    unittest.main()
