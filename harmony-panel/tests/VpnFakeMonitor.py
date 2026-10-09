"""JSON-line process fixture, never invokes a desktop service or CLI."""

import json
import sys
from pathlib import Path

import vpn_monitor as vpn

data = json.loads(Path(__file__).with_name("fixture.json").read_text())


def emit(request_id=0, error=""):
    print(json.dumps({
        "snapshot": vpn.normalize(data["status"], data["prefs"], vpn.accounts(data["accounts"])),
        "error": "", "actionError": error, "requestId": request_id,
    }), flush=True)


emit()
for line in sys.stdin:
    request = json.loads(line)
    action, value = request["action"], request["value"]
    if request["requestId"] == 1:
        emit(1, "command-failed")
        continue
    if action == "exit-node":
        if value and request["exitNodeId"] != "node1":
            emit(request["requestId"], "invalid-request")
            continue
        data["prefs"]["exit-node"] = value
    elif action == "switch":
        for row in data["accounts"]:
            row["selected"] = row["id"] == value
        data["status"]["CurrentTailnet"]["Name"] = "other.test"
        data["prefs"]["exit-node"] = ""
    Path(__file__).with_name("fixture.json").write_text(json.dumps(data))
    emit(request["requestId"])
