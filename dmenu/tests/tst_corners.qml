import QtQuick
import QtTest
import ".."
import "../components" as Shared

TestCase {
    id: test
    name: "PickerCorners"
    when: windowShown
    visible: true
    width: 900
    height: 700

    property bool roundedCorners: true
    Binding {
        target: Shared.PopupStyle
        property: "roundedCorners"
        value: test.roundedCorners
    }
    Component {
        id: pickerFactory
        PickerSurface {
            width: implicitWidth
            height: implicitHeight
        }
    }
    Component {
        id: launcherFactory
        LauncherSurface {}
    }
    function cleanup() {
        roundedCorners = true;
    }
    function test_live_corners_preserve_content_and_geometry_data() {
        return [
            {
                tag: "stdin",
                factory: pickerFactory,
                inputOnly: false
            },
            {
                tag: "input-only",
                factory: pickerFactory,
                inputOnly: true
            },
            {
                tag: "resident",
                factory: launcherFactory,
                inputOnly: false
            }
        ];
    }
    function test_live_corners_preserve_content_and_geometry(data) {
        const surface = createTemporaryObject(data.factory, test, {
            availableWidth: 1920,
            availableHeight: 1080,
            animationsEnabled: false,
            request: {
                apps: false,
                inputOnly: data.inputOnly,
                options: ["One", "Two"],
                width: 644,
                minHeight: 0,
                maxHeight: 350,
                prompt: "Search…",
                palette: {
                    base: "#1c1917",
                    text: "#888f94",
                    border: "#b4bdc3",
                    "selected-text": "#e0e0e0"
                }
            }
        });
        verify(surface !== null);
        const card = surface.card;
        const shadow = findChild(surface, "panelShadow");
        verify(waitForRendering(surface));
        const row = data.inputOnly ? null : findChild(card, "resultRow0");
        if (!data.inputOnly)
            verify(row !== null);
        const geometry = Qt.rect(card.x, card.y, card.width, card.height);
        const fill = card.color;
        const edge = card.border.color;
        for (const rounded of [false, true, false, true]) {
            roundedCorners = rounded;
            compare(card.radius, 8);
            compare(shadow.radius, card.radius);
            if (row)
                compare(row.radius, 4);
            compare(Qt.rect(card.x, card.y, card.width, card.height), geometry);
            compare(card.color, fill);
            compare(card.border.color, edge);
            compare(card.selectedIndex, 0);
            compare(card.query, "");
            compare(shadow.blur, 24);
        }
    }
}
