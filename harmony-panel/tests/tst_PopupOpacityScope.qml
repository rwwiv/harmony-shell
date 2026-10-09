pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".." as Panel
import "../components" as Shared
import "../components/PopupPalette.js" as Palette
import "../../dmenu" as Dmenu

Rectangle {
    id: fixture
    width: 1040
    height: 480
    color: "black"
    Shared.PanelPopupFrame {
        id: frame
        x: 16
        y: 16
        width: 300
        height: implicitHeight
        animationsEnabled: false
        contentComponent: Item {
            implicitHeight: 48
            Text {
                objectName: "scopeLabel"
                text: "Opaque popup content"
                color: Shared.PopupStyle.foreground
            }
        }
    }
    Shared.PopupOverflow {
        id: overflow
        x: 16
        y: 120
        popupHost: fixture
        animationsEnabled: false
        actions: [
            {
                text: "Static settings command",
                action: "inert"
            }
        ]
    }
    Panel.OsdView {
        id: osd
        x: 16
        y: 240
        animationsEnabled: false
        snapshot: ({
                kind: "custom",
                level: -1,
                muted: false,
                text: "Opaque OSD content"
            })
    }
    Dmenu.Picker {
        id: picker
        x: 360
        y: 16
        width: 644
        height: implicitHeight
        animationsEnabled: false
        request: ({
                apps: false,
                options: ["Opaque launcher content"],
                inputOnly: false,
                prompt: "Search",
                width: 644,
                minHeight: 0,
                maxHeight: 100,
                palette: {
                    base: "#1C1917",
                    text: "#888F94",
                    border: "#B4BDC3",
                    "selected-text": "#E0E0E0"
                }
            })
    }
    TestCase {
        name: "PopupOpacityScope"
        when: windowShown
        function cleanup() {
            overflow.closeDropdown();
            Shared.PopupStyle.palette = Palette.defaults();
        }
        function test_popup_default_preserves_independent_materials_data() {
            return [
                {
                    tag: "dark",
                    background: "black"
                },
                {
                    tag: "light",
                    background: "white"
                }
            ];
        }
        function test_popup_default_preserves_independent_materials(data) {
            Shared.PopupStyle.palette = Palette.defaults();
            fixture.color = data.background;
            verify(waitForRendering(fixture));
            fuzzyCompare(frame.color.a, 0.96, 1 / 255);
            compare(frame.opacity, 1);
            compare(frame.loadedContent.opacity, 1);
            compare(findChild(frame, "scopeLabel").color.a, 1);
            fuzzyCompare(osd.color.a, 0.75, 1 / 255);
            compare(osd.opacity, 1);
            compare(findChild(osd, "osdControls").opacity, 1);
            compare(findChild(osd, "osdMessage").opacity, 1);
            compare(findChild(osd, "osdMessage").color.a, 1);
            fuzzyCompare(picker.color.a, 0.75, 1 / 255);
            compare(picker.opacity, 1);
            const label = findChild(picker, "resultLabel");
            verify(label);
            compare(label.opacity, 1);
            compare(label.color.a, 1);
            compare(Shared.PopupStyle.sessionSurface.a, 1);
            const raster = grabImage(frame);
            // Frame shadow paints behind its translucent fill, including the interior.
            const shadowBackdrop = Qt.tint(fixture.color, Shared.PopupStyle.popupShadow);
            fuzzyCompare(raster.pixel(150, 64), Qt.tint(shadowBackdrop, frame.color), 1 / 255);
            const osdRaster = grabImage(osd);
            fuzzyCompare(osdRaster.pixel(150, 3), Qt.tint(fixture.color, osd.color), 1 / 255);
            overflow.clicked();
            tryVerify(() => overflow.dropdownSurface !== null);
            const overflowSurface = overflow.dropdownSurface as Rectangle;
            verify(overflowSurface);
            fuzzyCompare(overflowSurface.color.a, 0.96, 1 / 255);
            compare(overflow.menuContent.opacity, 1);
            const command = findChild(overflow.menuContent, "overflowAction");
            verify(command);
            compare(command.label.opacity, 1);
            compare(command.label.color.a, 1);
        }
    }
}
