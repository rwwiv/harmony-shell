"""Render the real corner cluster with fake state and no desktop/service actions."""

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path


def main():
    destination = Path(sys.argv[1]).resolve()
    if destination.exists():
        raise FileExistsError(destination)
    panel = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(
        prefix="corner-preview-", dir="/tmp/opencode"
    ) as directory:
        root = Path(directory)
        (root / "Panel").symlink_to(panel)
        source = """pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "Panel"
TestCase {
    name: "CornerPreview"
    when: windowShown
    visible: true
    width: 520; height: 332
    Rectangle {
        id: canvas
        anchors.fill: parent
        color: "#1c1917"
        Text {
            x: 20; y: 18
            text: "Screen corner indicators"
            color: "#e0e0e0"; font.pixelSize: 20
        }
        Text {
            x: 20; y: 48
            text: "Right-edge crop · native size · synthetic state"
            color: "#aaaaaa"; font.pixelSize: 13
        }
        Repeater {
            model: [
                {label: "Recording only", record: true, dnd: false, awake: false},
                {label: "DND only", record: false, dnd: true, awake: false},
                {label: "DND + Keep awake", record: false, dnd: true, awake: true},
                {label: "All three", record: true, dnd: true, awake: true}
            ]
            delegate: Item {
                id: sample
                required property var modelData
                required property int index
                x: 20; y: 88 + index * 52
                width: 480; height: 38
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: sample.modelData.label
                    color: "#e0e0e0"; font.pixelSize: 14
                }
                Rectangle {
                    x: 220; width: 260; height: 38
                    color: "#292522"
                    ControlsButton {
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        connectivityEnabled: false
                        dndEnabled: sample.modelData.dnd
                        inhibited: sample.modelData.awake
                    }
                    CornerIndicators {
                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        rightHitWidth: 4
                        hitLeft: -2
                        anchors.verticalCenter: parent.verticalCenter
                        controller: QtObject {
                            property bool active: sample.modelData.record
                            property bool indicatorVisible: active
                            property string errorText: ""
                            function stop() {}
                        }
                        dndEnabled: sample.modelData.dnd
                        inhibited: sample.modelData.awake
                        anyPopupOpen: true
                    }
                }
            }
        }
        Text {
            x: 20; y: 304
            text: "6px circles · 2px gaps · upward triangle"
            color: "#aaaaaa"; font.pixelSize: 13
        }
    }
    function test_capture() {
        wait(200);
        verify(grabImage(canvas).save(DESTINATION));
    }
}
"""
        (root / "tst_preview.qml").write_text(
            source.replace("DESTINATION", json.dumps(str(destination)))
        )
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
