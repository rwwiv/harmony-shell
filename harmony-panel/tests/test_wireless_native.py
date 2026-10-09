"""Run real QML pipe controller against a fake helper, offscreen and bus-free."""

import os
import subprocess
import tempfile
import unittest
from pathlib import Path


class WirelessNativeTests(unittest.TestCase):
    def run_fixture(self, helper, body):
        panel = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory(
            prefix="wireless-native-", dir="/tmp/opencode"
        ) as directory:
            root = Path(directory)
            (root / "WirelessController.qml").symlink_to(
                panel / "WirelessController.qml"
            )
            for name in ("WirelessControls.qml", "WirelessEntry.qml", "UtilityIcon.qml", "GlyphIcon.qml", "CustomIcon.qml", "AudioIcons.js", "components"):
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
                timeout=12,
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

    def test_disabled_controller_never_launches_helper(self):
        self.run_fixture(
            'raise RuntimeError("Disabled helper launched")\n',
            """
Panel.WirelessController { id: controller; active: false }
Timer { interval: 100; running: true; onTriggered: {
    if (controller.ready || controller.busy) throw new Error("Disabled controller active");
    console.log("WIRELESS_OK"); Qt.quit();
} }
""",
        )

    def test_inline_prompt_survives_missing_entry_and_popup_lease_transfer(self):
        self.run_fixture(
            """import json,sys
entry = dict(path='/network', adapter='/station', name='Synthetic network', connected=False, saved=False, security='psk', signal=70)
snapshot = dict(adapters=[dict(path='/station',name='wlan0',powered=True,scanning=False)], entries=[entry])
def emit(busy=False, request_id=0, prompt=None):
    print(json.dumps(dict(snapshot=snapshot,ready=True,error='',busy=busy,requestId=request_id,prompt=prompt,discovering=False)),flush=True)
emit()
for line in sys.stdin:
    request = json.loads(line)
    if request['action'] == 'cancel':
        continue
    assert request['action'] == 'connect' and request['target'] == '/network'
    snapshot['entries'] = []
    emit(True, request['requestId'], dict(id='prompt-1',requestId=request['requestId'],lease=request['lease'],kind='RequestPassphrase',name='Synthetic network',display=False,code=''))
""",
            """
property int step: 0
Panel.WirelessController { id: backend; kind: "wifi" }
Panel.WirelessControls { id: first; controller: backend; kind: "wifi"; width: 328 }
Panel.WirelessControls { id: second; controller: backend; kind: "wifi"; width: 328 }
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
            first.showAvailable = true;
            first.request("connect", "/network", null);
            step = 1;
        } else if (step === 1 && first.prompt) {
            if (backend.snapshot.entries.length || first.displayedEntries[0].path !== "/network")
                throw new Error("Pending entry was not retained");
            const field = child(first, "wirelessPassword");
            if (!field || !field.visible) throw new Error("Inline prompt missing");
            field.text = "synthetic-password";
            second.reset();
            if (field.text || first.prompt || first.ownsLease)
                throw new Error("Stale popup retained credentials");
            first.closed();
            if (backend.lease !== second.lease) throw new Error("Stale close released new owner");
            second.closed();
            console.log("WIRELESS_OK"); Qt.quit();
        }
    }
}
""",
        )


if __name__ == "__main__":
    unittest.main()
