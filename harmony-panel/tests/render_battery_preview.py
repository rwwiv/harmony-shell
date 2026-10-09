"""Render battery artwork and headers with synthetic data, without services."""

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

from test_bar_spacing import render_panel


def main():
    destination = Path(sys.argv[1]).resolve()
    if destination.exists():
        raise FileExistsError(f"Refusing to overwrite preview: {destination}")
    panel = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(prefix="battery-preview-", dir="/tmp/opencode") as directory:
        root = Path(directory)
        (root / "Panel").symlink_to(panel)
        source = """pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "Panel"
TestCase {
    name: "BatteryPreview"
    when: windowShown
    visible: true
    width: 800; height: 1050
    Rectangle {
        id: canvas
        anchors.fill: parent
        color: "#1c1917"
        Repeater {
            model: ["ripple", "waybar"]
            delegate: Column {
                id: column
                required property string modelData
                required property int index
                x: 24 + index * 380; y: 20
                spacing: 16
                Text { text: column.modelData + " · power states"; color: "white"; font.pixelSize: 18 }
                Repeater {
                    model: [
                        {ready: true, present: true, percentage: 0, state: "PendingCharge", onBattery: false, holdSnapshot: {known: true, holding: true}},
                        {ready: true, present: true, percentage: 0.5, state: "PendingCharge", onBattery: false, holdSnapshot: {known: true, holding: true}},
                        {ready: true, present: true, percentage: 1, state: "FullyCharged", onBattery: false, holdSnapshot: {known: true, holding: true}},
                        {ready: true, present: true, percentage: 0.5, state: "Charging", onBattery: false, rateWatts: 10},
                        {ready: true, present: true, percentage: 1, state: "FullyCharged", onBattery: false},
                        {ready: false},
                        {ready: true, present: true, percentage: 0.37, state: "Discharging", onBattery: true, rateWatts: 8.5}
                    ]
                    delegate: Column {
                        required property var modelData
                        spacing: 8
                        BatteryButton { id: button; iconProfile: column.modelData; snapshot: parent.modelData }
                        BatteryMenu { iconProfile: column.modelData; batteryState: button.view; lines: button.view.lines }
                    }
                }
            }
        }
    }
    function test_capture() {
        wait(200);
        grabImage(canvas).save(DESTINATION);
    }
}
"""
        fixture = root / "tst_preview.qml"
        headers = root / "headers.png"
        fixture.write_text(source.replace("DESTINATION", json.dumps(str(headers))))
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
        rows = [
            ("Custom production row · confirmed hold 0%", {"percentage": 0, "state": "PendingCharge"}),
            ("Custom production row · confirmed hold 50%", {"percentage": 0.5, "state": "PendingCharge"}),
            ("Custom production row · confirmed hold 100%", {}),
            ("Custom production row · charging 50%", {"percentage": 0.5, "state": "Charging"}),
            ("Custom production row · unknown", {"ready": False}),
        ]
        with Image.open(headers) as header_image:
            preview = Image.new("RGB", (800, 70 * len(rows) + header_image.height), "#1c1917")
            preview.paste(header_image, (0, 70 * len(rows)))
        draw = ImageDraw.Draw(preview)
        font = ImageFont.load_default(size=16)
        for index, (label, snapshot) in enumerate(rows):
            row_root = root / f"row-{index}"
            row_root.mkdir()
            setup = "modules.battery.snapshot = Object.assign({}, services.batteryState.snapshot, " + json.dumps(snapshot) + ");"
            _, image = render_panel(row_root, setup)
            draw.text((16, index * 70 + 4), label, fill="white", font=font)
            preview.paste(image, (0, index * 70 + 28))
        preview.save(destination)


if __name__ == "__main__":
    main()
