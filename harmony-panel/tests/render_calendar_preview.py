"""Render production calendar menus with synthetic appointments, offline."""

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
        prefix="calendar-preview-", dir="/tmp/opencode"
    ) as directory:
        root = Path(directory)
        (root / "Panel").symlink_to(panel)
        source = """import QtQuick
import QtTest
import "Panel"
import "Panel/components"
TestCase {
    id: testCase
    name: "CalendarPreview"
    when: windowShown
    visible: true
    width: 784; height: 872
    QtObject {
        id: events
        function requestRange(date) {}
        property var snapshot: ({
            first: "2026-09-27", last: "2026-11-08", status: "ready",
            events: [
                {title: "Planning session", allDay: false,
                 start: new Date(2026, 9, 1, 9).getTime(), end: new Date(2026, 9, 1, 9, 30).getTime(),
                 first: "2026-10-01", last: "2026-10-02"},
                {title: "Design review", allDay: false,
                 start: new Date(2026, 9, 1, 11).getTime(), end: new Date(2026, 9, 1, 12).getTime(),
                 first: "2026-10-01", last: "2026-10-02"},
                {title: "Project check-in", allDay: false,
                 start: new Date(2026, 9, 1, 14).getTime(), end: new Date(2026, 9, 1, 15).getTime(),
                 first: "2026-10-01", last: "2026-10-02"},
                {title: "Accessibility review and keyboard navigation", allDay: false,
                 start: new Date(2026, 9, 2, 10).getTime(), end: new Date(2026, 9, 2, 11).getTime(),
                 first: "2026-10-02", last: "2026-10-03"},
                {title: "Weekly wrap-up", allDay: false,
                 start: new Date(2026, 9, 2, 15).getTime(), end: new Date(2026, 9, 2, 15, 30).getTime(),
                 first: "2026-10-02", last: "2026-10-03"},
                {title: "Studio day", allDay: true, start: 0, end: 0,
                 first: "2026-10-03", last: "2026-10-04"},
                {title: "Project notes and next-week planning", allDay: false,
                 start: new Date(2026, 9, 3, 14).getTime(), end: new Date(2026, 9, 3, 15).getTime(),
                 first: "2026-10-03", last: "2026-10-04"},
                {title: "Next steps", allDay: false,
                 start: new Date(2026, 9, 5, 9).getTime(), end: new Date(2026, 9, 5, 10).getTime(),
                 first: "2026-10-05", last: "2026-10-06"}
            ]
        })
    }
    Rectangle {
        id: canvas
        anchors.fill: parent
        color: "#302b27"
        Text { x: 24; y: 18; text: "Calendar agenda · synthetic appointments"; color: "#e0e0e0"; font.pixelSize: 18 }
        Text { x: 24; y: 48; text: "1× logical pixels · offline Qt rendering · no compositor blur"; color: "#aaaaaa"; font.pixelSize: 13 }
        Text { x: 24; y: 82; text: "At rest"; color: "#aaaaaa"; font.pixelSize: 13 }
        Text { x: 408; y: 82; text: "Scrolling · sticky day heading + visible thumb"; color: "#aaaaaa"; font.pixelSize: 13 }
        Repeater {
            model: 2
            PopupSurface {
                required property int index
                x: 24 + index * 384; y: 110
                width: 360; height: menu.implicitHeight + 32
                CalendarMenu {
                    id: menu
                    objectName: "previewMenu" + parent.index
                    x: 16; y: 16
                    width: 328
                    now: new Date(2026, 9, 1)
                    locale: Qt.locale("en_US")
                    calendarState: events
                }
            }
        }
    }
    function test_capture() {
        mouseMove(testCase, 780, 670);
        wait(850);
        const menu = findChild(canvas, "previewMenu1");
        const controller = findChild(menu, "calendarTouchpadScrollController");
        const agenda = findChild(menu, "calendarAgenda");
        verify(agenda.contentHeight > agenda.height, "Agenda must overflow: " + agenda.contentHeight + "/" + agenda.height);
        verify(menu.visible, "Preview menu must be visible");
        compare(menu.implicitHeight + 32, 712);
        compare(agenda.height, 344);
        controller.move(-130);
        wait(30);
        verify(findChild(menu, "calendarAgendaScrollBar").contentItem.opacity > 0.7);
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
            "QT_SCALE_FACTOR": "1",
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
