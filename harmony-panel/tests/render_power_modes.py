"""Compare power-mode marker prototypes on real battery controls, offscreen."""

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
        prefix="power-modes-", dir="/tmp/opencode"
    ) as directory:
        root = Path(directory)
        (root / "Panel").symlink_to(panel)
        source = """pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "Panel"

TestCase {
    id: testCase
    name: "PowerModesPreview"
    when: windowShown
    visible: true
    width: 960
    height: 680

    component ModeMark: Canvas {
        property string mode: "balanced"
        property bool inset: false
        width: 12; height: 12
        visible: mode !== "balanced"
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            ctx.scale(width / 12, height / 12);
            if (inset) {
                ctx.fillStyle = "#1c1917";
                ctx.fillRect(0, 0, 12, 12);
            }
            ctx.strokeStyle = "#dedbd6";
            ctx.lineWidth = 1.2;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            ctx.beginPath();
            if (mode === "power-saver") {
                ctx.moveTo(2, 9);
                ctx.bezierCurveTo(0, 4, 5, 2, 10, 1.5);
                ctx.bezierCurveTo(10.5, 7, 7, 11, 2, 9);
                ctx.moveTo(1, 11);
                ctx.lineTo(7.5, 4.5);
            } else {
                ctx.moveTo(1, 3); ctx.lineTo(4, 6); ctx.lineTo(1, 9);
                ctx.moveTo(6, 3); ctx.lineTo(9, 6); ctx.lineTo(6, 9);
            }
            ctx.stroke();
        }
    }

    component Sample: Item {
        id: sample
        required property var reading
        required property bool integrated
        property var icon: null
        property var percentage: null
        width: 110; height: 36
        Component.onCompleted: {
            icon = testCase.findChild(battery, "batteryIcon");
            percentage = testCase.findChild(battery, "batteryPercentage");
        }
        BatteryButton {
            id: battery
            snapshot: ({ready: true, present: true, percentage: sample.reading.level, state: sample.reading.state})
        }
        ModeMark {
            mode: sample.reading.mode
            inset: sample.integrated
            // Overlay the battery interior, leaving terminal/charging bolt untouched.
            x: sample.integrated && sample.icon ? sample.icon.mapToItem(sample, 7, 0).x : sample.percentage ? sample.percentage.mapToItem(sample, sample.percentage.width + 5, 0).x : battery.width
            y: sample.integrated && sample.icon ? sample.icon.mapToItem(sample, 0, 3).y : sample.icon ? sample.icon.mapToItem(sample, 0, sample.icon.height / 2).y - height / 2 : 12
            width: sample.integrated ? 10 : 12
            height: sample.integrated ? 10 : 12
            scale: sample.integrated ? 0.85 : 1
            transformOrigin: Item.Center
        }
    }

    Rectangle {
        id: canvas
        anchors.fill: parent
        color: "#1c1917"
        Text {
            x: 24; y: 20
            text: "Power modes · two marker options"
            color: "#dedbd6"; font.pixelSize: 22
        }
        Text {
            x: 24; y: 55
            text: "Production battery artwork + prototype markers · native size / 3× · synthetic state"
            color: "#aaa39b"; font.pixelSize: 13
        }
        Text {
            x: 190; y: 96
            text: "A · beside percentage"
            color: "#dedbd6"; font.pixelSize: 16
        }
        Text {
            x: 570; y: 96
            text: "B · inside battery"
            color: "#dedbd6"; font.pixelSize: 16
        }
        Repeater {
            model: [
                {label: "Balanced", mode: "balanced", level: .55, state: "Discharging"},
                {label: "Power saver", mode: "power-saver", level: .55, state: "Discharging"},
                {label: "Performance", mode: "performance", level: .55, state: "Discharging"},
                {label: "Saver · low battery", mode: "power-saver", level: .12, state: "Discharging"},
                {label: "Saver · charging", mode: "power-saver", level: .55, state: "Charging"},
                {label: "Performance · charging", mode: "performance", level: .55, state: "Charging"}
            ]
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                x: 24; y: 132 + index * 78
                width: 910; height: 76
                Text {
                    y: 28; width: 160
                    text: row.modelData.label
                    color: "#aaa39b"; font.pixelSize: 13
                    wrapMode: Text.Wrap
                }
                Repeater {
                    model: [false, true]
                    delegate: Item {
                        id: option
                        required property bool modelData
                        x: modelData ? 540 : 160
                        Sample {
                            y: 18
                            reading: row.modelData
                            integrated: option.modelData
                        }
                        Sample {
                            x: 110; y: 0
                            scale: 3
                            transformOrigin: Item.TopLeft
                            reading: row.modelData
                            integrated: option.modelData
                        }
                    }
                }
            }
        }
        Text {
            x: 24; y: 637
            text: "A reserves a mode slot; Balanced leaves it blank. B keeps bar width, but covers part of the charge fill."
            color: "#aaa39b"; font.pixelSize: 13
        }
    }
    function test_capture() {
        wait(200);
        grabImage(canvas).save(DESTINATION);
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
