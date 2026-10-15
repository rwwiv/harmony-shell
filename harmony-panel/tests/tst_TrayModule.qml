import QtQuick
import QtTest
import ".."
import "../components" as Shared
import "../assets/icons" as Icons
import "../AudioIcons.js" as AudioIcons

TestCase {
    id: suite
    name: "TrayModule"
    visible: true
    when: windowShown
    width: 500
    height: 400
    Component {
        id: fixture
        Item {
            id: host
            width: 500
            height: 400
            property var selectedControl: null
            property var settings: ({
                    appearance: {
                        trayGlyph: "layers",
                        trayBacking: "tile"
                    }
                })
            property alias button: button
            property alias popup: popup
            property alias controls: controls
            property alias coordinator: coordinator
            PopupCoordinator {
                id: coordinator
            }
            TrayModuleButton {
                id: button
                x: 300
                centerPitch: 38
                animationsEnabled: false
                items: [
                    {
                        id: "fixture",
                        title: "Fixture",
                        status: 0,
                        icon: ""
                    }
                ]
                trayGlyph: host.settings.appearance.trayGlyph
                backing: host.settings.appearance.trayBacking
                popupActive: coordinator.current === button && popup.opened
                onPopupRequested: coordinator.toggle(host, button, "tray", closeRequested)
                onClosePopupRequested: coordinator.dismiss(host)
                onVisibleChanged: if (!visible && coordinator.current === button) {
                    coordinator.dismiss(host);
                    popup.cancelMapping();
                }
            }
            ControlsButton {
                id: controls
                x: 338
                animationsEnabled: false
                centerPitch: 38
                popupActive: coordinator.current === controls && popup.opened
                onPopupRequested: coordinator.toggle(host, controls, "controls", closeRequested)
            }
            Item {
                id: popup
                property bool opened: false
                property bool retained: false
                property int opens: 0
                property int cancellations: 0
                property alias menu: popupFrame.menu
                property alias frame: popupFrame
                function open() {
                    opened = true;
                    retained = true;
                    opens++;
                }
                function close() {
                    opened = false;
                    if (menu && menu.closed)
                        menu.closed();
                }
                function cancelMapping() {
                    close();
                    retained = false;
                    cancellations++;
                }
                y: 50
                x: button.x + button.width - width
                width: popupFrame.implicitWidth
                height: popupFrame.implicitHeight
                Shared.PanelPopupFrame {
                    id: popupFrame
                    width: implicitWidth
                    height: implicitHeight
                    animationsEnabled: false
                    contentComponent: host.selectedControl ? host.selectedControl.menuComponent : null
                }
            }
        }
    }
    function init() {
        failOnWarning(/.*/);
    }
    function cleanup() {
        Icons.IconStyle.heavy = false;
    }
    function test_immediate_module_switch_cancels_deferred_layout_work() {
        const f = make();
        for (let i = 0; i < 3; ++i) {
            f.button.activate();
            compare(f.popup.frame.variant, "osd");
            f.controls.activate();
            compare(f.popup.frame.variant, "popup");
        }
        wait(1);
    }
    function make() {
        const f = createTemporaryObject(fixture, suite);
        verify(f);
        return f;
    }
    function test_presence_name_and_explicit_pointer_toggle() {
        const f = make();
        compare(f.button.Accessible.name, "Tray");
        compare(f.button.Accessible.description, "1 app");
        compare(f.button.width, 38);
        compare(f.button.height, 28);
        mouseMove(f.button, 19, 14);
        compare(f.popup.opens, 0);
        for (const mouseButton of [Qt.LeftButton, Qt.RightButton]) {
            mouseClick(f.button, 19, 14, mouseButton);
            verify(f.popup.opened);
            compare(f.popup.frame.variant, "osd");
            compare(f.popup.x + f.popup.width, f.button.x + f.button.width);
            mouseClick(f.button, 19, 14, mouseButton);
            verify(!f.popup.opened);
        }
        f.button.items = [
            {
                id: "one"
            },
            {
                id: "two",
                status: 1
            }
        ];
        compare(f.button.Accessible.description, "2 apps");
        mouseClick(f.button, 19, 14);
        f.button.items = [];
        verify(!f.button.visible && !f.popup.opened && !f.popup.retained);
        compare(f.popup.cancellations, 1);
    }
    function test_controls_switch_and_open_state_has_no_paint() {
        const f = make();
        const ink = f.button.foregroundColor;
        f.button.activate();
        wait(0);
        compare(f.button.foregroundColor, ink);
        compare(f.button.inverted, false);
        const firstMenu = f.popup.menu;
        f.controls.activate();
        wait(0);
        compare(f.coordinator.current, f.controls);
        compare(f.popup.opens, 2);
        compare(f.popup.frame.variant, "popup");
        verify(f.popup.menu !== firstMenu);
        f.button.activate();
        wait(0);
        compare(f.popup.frame.variant, "osd");
        compare(f.popup.opens, 3);
    }
    function test_live_glyph_and_all_sets() {
        const f = make();
        for (const glyph of ["layers", "circle", "layers"]) {
            f.settings = {
                appearance: {
                    trayGlyph: glyph,
                    trayBacking: "tile"
                }
            };
            const custom = findChild(f.button, "trayCustomIcon");
            const heavy = findChild(f.button, "heavyIcon");
            const font = findChild(f.button, "trayFontIcon");
            f.button.iconProfile = "ripple";
            verify(custom.visible && !heavy.visible && !font.visible);
            compare(custom.kind, glyph === "circle" ? "ring" : "layers");
            compare(custom.strokeWidth, 1.5);
            Icons.IconStyle.heavy = true;
            verify(heavy.visible && !custom.visible && !font.visible);
            compare(heavy.kind, "tray-" + glyph);
            compare(heavy.contours.length, glyph === "layers" ? 3 : 1);
            Icons.IconStyle.heavy = false;
            for (const profile of ["waybar", "material", "fontawesome", "tabler", "symbols"]) {
                f.button.iconProfile = profile;
                verify(font.visible && !custom.visible && !heavy.visible);
                compare(font.text, AudioIcons.utility(glyph, profile));
                verify(font.text.length > 0);
                compare(font.fontFamily, AudioIcons.fontFamily(profile));
                compare(font.fontSize, AudioIcons.fontSize(false, profile));
                compare(font.fontAxes, AudioIcons.axes(profile));
                compare(f.button.width, 38);
            }
        }
    }
    function test_popover_backing_follows_the_setting_live() {
        const f = make();
        f.button.activate();
        const strip = f.popup.menu;
        const cell = strip.cellAt(0);
        const position = cell.mapToItem(f, 0, 0);
        compare(strip.backing, "tile");
        for (const backing of ["well", "tile"]) {
            f.settings = {
                appearance: {
                    trayGlyph: "layers",
                    trayBacking: backing
                }
            };
            compare(f.popup.menu, strip);
            compare(strip.backing, backing);
            compare(strip.cellAt(0), cell);
            compare(cell.backing, backing);
            compare(cell.mapToItem(f, 0, 0), position);
        }
    }
}
