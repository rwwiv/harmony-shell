"""Render production picker surfaces with inert data, without a desktop session."""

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
    picker = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(
        prefix="dmenu-preview-", dir="/tmp/opencode"
    ) as directory:
        root = Path(directory)
        (root / "Dmenu").symlink_to(picker)
        source = """import QtQuick
import QtTest
import "Dmenu"
TestCase {
    name: "DmenuStylePreview"
    when: windowShown
    visible: true
    width: 724; height: 624
    Rectangle {
        id: canvas
        anchors.fill: parent
        color: "#1c1917"
        Text {
            x: 40; y: 20
            text: "Launcher · synthetic preview · no compositor blur"
            color: "#888f94"; font.pixelSize: 13
        }
        Repeater {
            model: [
                {label: "Idle", top: 52, apps: true, query: ""},
                {label: "Results · 160px viewport", top: 170, apps: true, query: "notes"},
                {label: "Input only", top: 470, apps: false, query: "Project notes"}
            ]
            delegate: Item {
                id: sample
                required property var modelData
                width: canvas.width
                y: modelData.top
                Text {
                    x: 40
                    text: sample.modelData.label
                    color: "#888f94"; font.pixelSize: 12
                }
                PickerSurface {
                    x: 16; y: 4
                    width: implicitWidth; height: implicitHeight
                    availableWidth: 1920; availableHeight: 1080
                    searchFirst: true
                    request: ({
                        apps: sample.modelData.apps,
                        inputOnly: !sample.modelData.apps,
                        options: [], prompt: "Search…", width: 644,
                        minHeight: 160, maxHeight: 160,
                        palette: {base: "#1c1917", text: "#888f94",
                            border: "#b4bdc3", "selected-text": "#e0e0e0"}
                    })
                    applications: [
                        {desktopId: "example.notes", text: "Notes", detail: "",
                            iconSource: "", searchFields: ["Notes"]},
                        {desktopId: "example.meeting", text: "Meeting notes",
                            detail: "Application · example.meeting", iconSource: "",
                            searchFields: ["Meeting notes"]},
                        {desktopId: "example.project", text: "Project notes",
                            detail: "Application · example.project", iconSource: "",
                            searchFields: ["Project notes"]}
                    ]
                    Component.onCompleted: card.query = sample.modelData.query
                }
            }
        }
    }
    function test_capture() {
        wait(250);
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
