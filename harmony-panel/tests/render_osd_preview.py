"""Render production OSD artwork offscreen with synthetic readings."""

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path


def main():
    destination = Path(sys.argv[1]).resolve()
    if destination.exists():
        raise SystemExit(f"Refusing to overwrite {destination}")
    panel = Path(__file__).resolve().parents[1]
    source = """pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "Panel"
TestCase {
    name: "OsdPreview"
    when: windowShown
    visible: true
    width: 760; height: 388
    Rectangle {
        id: canvas
        anchors.fill: parent
        color: "#181716"
        Repeater {
            model: [
                {label: "Visible bar · volume", bar: true, kind: "output", level: .5, muted: false},
                {label: "Fullscreen · muted", bar: false, kind: "output", level: 0, muted: true},
                {label: "Hidden bar · brightness", bar: false, kind: "brightness", level: .65, muted: false},
                {label: "Visible bar · keyboard", bar: true, kind: "keyboard", level: .33, muted: false}
            ]
            delegate: Item {
                id: sample
                required property var modelData
                required property int index
                x: 20 + index % 2 * 370
                y: 20 + Math.floor(index / 2) * 180
                width: 350; height: 160
                Text {
                    text: sample.modelData.label
                    color: "#aaaaaa"; font.pixelSize: 14
                }
                Rectangle {
                    y: 28; width: 350; height: 120
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#54616c" }
                        GradientStop { position: 1; color: "#33352d" }
                    }
                    Rectangle {
                        visible: sample.modelData.bar
                        width: parent.width; height: 38
                        color: Qt.rgba(28/255, 25/255, 23/255, .5)
                        Text { anchors.centerIn: parent; text: "10:45 PM"; color: "#e0e0e0"; font.pixelSize: 14 }
                    }
                    OsdPresentation {
                        x: 25; y: sample.modelData.bar ? 46 : 8
                        snapshot: ({kind: sample.modelData.kind, level: sample.modelData.level, muted: sample.modelData.muted, text: ""})
                    }
                }
            }
        }
    }
    function test_capture() {
        wait(120);
        grabImage(canvas).save(DESTINATION);
    }
}
"""
    with tempfile.TemporaryDirectory(
        prefix="osd-preview-", dir="/tmp/opencode"
    ) as directory:
        root = Path(directory)
        (root / "Panel").symlink_to(panel)
        fixture = root / "tst_preview.qml"
        fixture.write_text(source.replace("DESTINATION", json.dumps(str(destination))))
        env = os.environ | {
            "QT_QPA_PLATFORM": "offscreen",
            "QT_QUICK_BACKEND": "rhi",
            "QSG_RHI_BACKEND": "opengl",
        }
        env.pop("WAYLAND_DISPLAY", None)
        subprocess.run(
            ["/usr/lib/qt6/bin/qmltestrunner", "-input", str(fixture)],
            env=env,
            timeout=20,
            check=True,
        )
    if not destination.is_file() or not destination.stat().st_size:
        raise RuntimeError("Preview image was not saved")


if __name__ == "__main__":
    main()
