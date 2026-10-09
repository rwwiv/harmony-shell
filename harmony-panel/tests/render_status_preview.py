"""Render production bar indicators with synthetic state, without service actions."""

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path


def main():
    destination = Path(sys.argv[1]).resolve()
    panel = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(prefix="status-preview-", dir="/tmp/opencode") as directory:
        root = Path(directory)
        (root / "Panel").symlink_to(panel)
        source = """pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "Panel"
TestCase {
    id: testCase
    name: "StatusPreview"
    when: windowShown
    visible: true
    width: 780; height: 580
    Rectangle {
        id: canvas
        anchors.fill: parent
        color: "#1c1917"
        Text {
            x: 24; y: 18
            text: "Status indicators · production QML"
            color: "#e0e0e0"; font.pixelSize: 22
        }
        Text {
            x: 24; y: 52
            text: "Native size (left) / 3× (right) · synthetic state · real foreground shadows"
            color: "#aaaaaa"; font.pixelSize: 13
        }
        Repeater {
            model: [
                {label: "Neither · 65% discharging", dnd: false, idle: false, level: 0.65, state: "Discharging"},
                {label: "DND · 25% warning", dnd: true, idle: false, level: 0.25, state: "Discharging"},
                {label: "Keep awake · 15% critical", dnd: false, idle: true, level: 0.15, state: "Discharging"},
                {label: "Both · 50% charging", dnd: true, idle: true, level: 0.5, state: "Charging"},
                {label: "Unknown modes · 100% charging", dnd: null, idle: null, level: 1, state: "Charging"}
            ]
            delegate: Item {
                id: sample
                required property var modelData
                required property int index
                x: 24; y: 98 + index * 86
                width: 730; height: 80
                Text {
                    text: sample.modelData.label
                    color: "#aaaaaa"; font.pixelSize: 13
                }
                Repeater {
                    model: [1, 3]
                    delegate: Row {
                        required property int modelData
                        x: modelData === 1 ? 0 : 340
                        y: modelData === 1 ? 32 : 16
                        scale: modelData
                        transformOrigin: Item.TopLeft
                        ControlsButton {
                            connectivityEnabled: false
                            dndEnabled: sample.modelData.dnd
                            inhibited: sample.modelData.idle
                        }
                        BatteryButton {
                            snapshot: ({ready: true, present: true, percentage: sample.modelData.level, state: sample.modelData.state})
                        }
                    }
                }
            }
        }
        Text {
            x: 24; y: 552
            text: "Controls dot: DND or Keep awake · recording uses its separate standalone dot"
            color: "#aaaaaa"; font.pixelSize: 13
        }
    }
    function test_capture() {
        wait(200);
        grabImage(canvas).save(DESTINATION);
    }
}
"""
        (root / "tst_preview.qml").write_text(source.replace("DESTINATION", json.dumps(str(destination))))
        env = os.environ | {
            "QT_QPA_PLATFORM": "offscreen",
            "QT_QUICK_BACKEND": "rhi",
            "QSG_RHI_BACKEND": "opengl",
        }
        env.pop("WAYLAND_DISPLAY", None)
        subprocess.run(
            ["/usr/lib/qt6/bin/qmltestrunner", "-input", str(root / "tst_preview.qml")],
            env=env,
            timeout=20,
            check=True,
        )
        if not destination.is_file() or destination.stat().st_size == 0:
            raise RuntimeError("Preview image was not saved")


if __name__ == "__main__":
    main()
