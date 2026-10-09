"""Render production battery dropdowns and vector mode icons without services."""

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path


def main():
    destination = Path(sys.argv[1]).resolve()
    panel = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(
        prefix="power-menu-", dir="/tmp/opencode"
    ) as directory:
        root = Path(directory)
        (root / "Panel").symlink_to(panel)
        source = """pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "Panel"
TestCase {
    name: "PowerMenuPreview"
    when: windowShown
    width: 1040; height: 540
    visible: true
    Rectangle {
        id: canvas
        anchors.fill: parent
        color: "#141210"
        Text {
            x: 24; y: 20
            text: "Battery · vector mode icons and floating power selector"
            color: "#dedbd6"; font.pixelSize: 21
        }
        Text {
            x: 24; y: 55
            text: "Production components · native size · synthetic readings · collapsed / expanded"
            color: "#aaa39b"; font.pixelSize: 13
        }
        Repeater {
            model: ["balanced", "power-saver", "performance"]
            delegate: Column {
                id: column
                required property string modelData
                required property int index
                x: 24 + index * 338; y: 94
                width: 314
                spacing: 28
                Repeater {
                    model: [false, true]
                    delegate: Rectangle {
                        id: surface
                        required property bool modelData
                        width: column.width
                        height: menu.implicitHeight + 32
                        color: "#1c1917"
                        border.color: "#38322e"
                        BatteryMenu {
                            id: menu
                            x: 16; y: 16; width: parent.width - 32
                            profiles: ["power-saver", "balanced", "performance"]
                            activeProfile: column.modelData
                            popupHost: canvas
                            animationsEnabled: false
                            Component.onCompleted: Qt.callLater(() => {
                                if (surface.modelData)
                                    menu.profilesExpanded = true;
                            })
                            lines: ["55% · Charging"]
                            batteryState: ({available: true, percentage: 55, charging: true, plugged: true, fillColor: "#9eaf80"})
                        }
                    }
                }
            }
        }
    }
    function test_capture() {
        wait(250);
        grabImage(canvas.Window.window.contentItem).save(DESTINATION);
    }
}
"""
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
        if not destination.is_file() or destination.stat().st_size == 0:
            raise RuntimeError("Preview image was not saved")


if __name__ == "__main__":
    main()
