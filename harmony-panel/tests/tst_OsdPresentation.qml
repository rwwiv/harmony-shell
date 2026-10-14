import QtQuick
import QtTest
import ".." as Panel
import "../components" as Shared
import "../components/PanelStyle.js" as Style
import "../components/PopupPalette.js" as Palette
import "../OsdPlacement.js" as Placement
import "../../dmenu" as Dmenu

TestCase {
    id: test
    name: "OsdPresentation"
    when: windowShown
    width: 800
    height: 100
    visible: true

    Dmenu.PickerStyle {
        id: dmenuStyle
        palette: ({
                base: "#1c1917",
                text: "#888f94",
                "selected-text": "#e0e0e0",
                border: "#b4bdc3"
            })
    }

    QtObject {
        id: screenA
        property real width: 1536
        property real height: 960
    }
    QtObject {
        id: screenB
        property real width: 2880
        property real height: 1620
    }
    QtObject {
        id: fakeController
        property var targetScreen: null
        property bool shown: false
        property var snapshot: ({
                kind: "brightness",
                level: 0.5,
                muted: false,
                text: ""
            })
    }
    Panel.OsdPresentationState {
        id: first
        controller: fakeController
        screen: screenA
        available: true
    }
    Panel.OsdPresentationState {
        id: second
        controller: fakeController
        screen: screenB
        available: true
    }
    Panel.OsdPresentation {
        id: presentation
        x: 250
        y: 46
        snapshot: first.snapshot
    }
    Panel.OsdPresentation {
        id: externalPresentation
        visible: false
    }
    Component {
        id: surfaceComponent
        Panel.OsdView {
            x: 16
            y: 8
            snapshot: ({
                    kind: "output",
                    level: 0.65,
                    muted: false,
                    text: ""
                })
        }
    }

    function test_pill_surface_ignores_popup_corner_setting_data() {
        return [
            {
                tag: "baseline",
                scale: 1
            },
            {
                tag: "scaled",
                scale: 1.25
            }
        ];
    }
    function test_pill_surface_ignores_popup_corner_setting(data) {
        const view = createTemporaryObject(surfaceComponent, test, {
            sizeScale: data.scale
        });
        verify(view !== null);
        compare(view.radius, view.height / 2);
        compare(view.color, Shared.PopupStyle.osdSurface);
        compare(view.border.width, 1);
        compare(view.border.color, dmenuStyle.edge);
        const track = findChild(view, "osdTrack");
        fuzzyCompare(track.width, 232.35 * data.scale, 0.000001);
        fuzzyCompare(track.height, 4.4 * data.scale, 0.000001);
        const fill = findChild(view, "osdFill");
        fuzzyCompare(fill.width, track.width * 0.65, 0.000001);
        verify(waitForRendering(view));
        const rounded = grabImage(test);
        compare(rounded.pixel(16, 8), rounded.pixel(0, 8));
        const geometry = Qt.rect(view.x, view.y, view.width, view.height);
        Shared.PopupStyle.roundedCorners = false;
        // The setting must not dirty OSD paint; grabImage reads the current frame.
        const square = grabImage(test);
        compare(view.radius, view.height / 2);
        compare(Qt.rect(view.x, view.y, view.width, view.height), geometry);
        verify(square.equals(rounded));
    }

    function init() {
        screenA.width = 1536;
        screenA.height = 960;
        presentation.sizeScale = Style.osdSizeScale;
        fakeController.shown = false;
        fakeController.targetScreen = null;
        for (const state of [first, second]) {
            state.animationsEnabled = true;
            state.barVisible = true;
            state.fullscreen = false;
            state.available = true;
        }
        Shared.PopupStyle.palette = Palette.defaults();
        Shared.PopupStyle.roundedCorners = true;
    }
    function test_launcher_edge_preserves_fill_and_content_data() {
        return [
            {
                tag: "baseline",
                scale: 1
            },
            {
                tag: "scaled",
                scale: 1.25
            }
        ];
    }
    function test_launcher_edge_preserves_fill_and_content(data) {
        const view = createTemporaryObject(surfaceComponent, test, {
            sizeScale: data.scale
        });
        compare(view.border.width, 1);
        compare(view.border.color, dmenuStyle.edge);
        view.border.width = 0;
        verify(waitForRendering(view));
        const plain = grabImage(view);
        const geometry = Qt.rect(view.x, view.y, view.width, view.height);
        const surface = view.color;
        compare(plain.pixel(Math.floor(view.width / 2), 0), plain.pixel(Math.floor(view.width / 2), 3));
        view.border.width = 1;
        verify(waitForRendering(view));
        const outlined = grabImage(view);
        compare(Qt.rect(view.x, view.y, view.width, view.height), geometry);
        compare(view.color, surface);
        verify(!Qt.colorEqual(plain.pixel(Math.floor(view.width / 2), 0), outlined.pixel(Math.floor(view.width / 2), 0)));
        // The complete rectangular interior, clear of the stadium's endcaps.
        for (let x = Math.ceil(view.radius); x < view.width - view.radius; x++) {
            for (let y = 3; y < view.height - 3; y++)
                compare(plain.pixel(x, y), outlined.pixel(x, y));
        }
    }
    function cleanup() {
        Shared.PopupStyle.palette = Palette.defaults();
        Shared.PopupStyle.roundedCorners = true;
    }
    function ownerCount() {
        return Number(first.mapped) + Number(second.mapped);
    }
    function test_display_scale_boost_data() {
        return [
            {
                tag: "baseline",
                dpr: 2,
                boost: 1
            },
            {
                tag: "higher-scale",
                dpr: 3,
                boost: 1
            },
            {
                tag: "fractional-1.5",
                dpr: 1.5,
                boost: 1.1547005383792515
            },
            {
                tag: "fractional-4/3",
                dpr: 4 / 3,
                boost: 1.224744871391589
            },
            {
                tag: "integer-capped",
                dpr: 1,
                boost: 1.25
            },
            {
                tag: "lower-capped",
                dpr: 0.5,
                boost: 1.25
            },
            {
                tag: "zero",
                dpr: 0,
                boost: 1
            },
            {
                tag: "negative",
                dpr: -1,
                boost: 1
            },
            {
                tag: "nan",
                dpr: NaN,
                boost: 1
            },
            {
                tag: "infinity",
                dpr: Infinity,
                boost: 1
            },
            {
                tag: "negative-infinity",
                dpr: -Infinity,
                boost: 1
            },
            {
                tag: "missing",
                dpr: undefined,
                boost: 1
            },
            {
                tag: "null",
                dpr: null,
                boost: 1
            }
        ];
    }
    function test_display_scale_boost(data) {
        const boost = Placement.sizeBoost(data.dpr, Style.osdReferenceScale, Style.osdMaxSizeBoost);
        fuzzyCompare(boost, data.boost, 0.000001);
        compare(Placement.sizeBoost(data.dpr, Style.osdReferenceScale, 1), 1);
        // The host supplies this same uniform scale to every painted element.
        test_logical_size({
            width: 1536,
            height: 960,
            scale: 1.2 * boost
        });
    }
    function test_screen_placement_data() {
        return [
            {
                tag: "laptop-logical",
                screenHeight: 960,
                surfaceHeight: 44,
                top: 746
            },
            {
                tag: "external-logical",
                screenHeight: 1620,
                surfaceHeight: 44,
                top: 1274
            },
            {
                tag: "enlarged-fractional-scale-logical",
                screenHeight: 864,
                surfaceHeight: 53,
                top: 665
            },
            {
                tag: "1080-logical",
                screenHeight: 1080,
                surfaceHeight: 44,
                top: 842
            },
            {
                tag: "1440-logical",
                screenHeight: 1440,
                surfaceHeight: 44,
                top: 1130
            },
            {
                tag: "fractional-scale-logical",
                screenHeight: 864,
                surfaceHeight: 44,
                top: 669
            },
            {
                tag: "bottom-edge-inset",
                screenHeight: 100,
                surfaceHeight: 44,
                top: 48
            },
            {
                tag: "reduced-inset",
                screenHeight: 50,
                surfaceHeight: 44,
                top: 3
            },
            {
                tag: "exact-fit",
                screenHeight: 44,
                surfaceHeight: 44,
                top: 0
            },
            {
                tag: "smaller-than-osd",
                screenHeight: 30,
                surfaceHeight: 44,
                top: 0
            },
            {
                tag: "short-surface",
                screenHeight: 1080,
                surfaceHeight: 40,
                top: 844
            }
        ];
    }
    function test_screen_placement(data) {
        compare(Placement.top(data.screenHeight, data.surfaceHeight), data.top);
    }
    function test_target_changes_and_comparison_gate() {
        compare(ownerCount(), 0);
        fakeController.targetScreen = screenA;
        compare(ownerCount(), 0);
        fakeController.shown = true;
        verify(first.attached);
        compare(ownerCount(), 1);
        fakeController.targetScreen = screenB;
        verify(!first.mapped);
        verify(second.attached);
        compare(ownerCount(), 1);
        second.available = false;
        compare(ownerCount(), 0);
        fakeController.targetScreen = null;
        compare(ownerCount(), 0);
    }
    function test_placement_handoff_keeps_complete_content() {
        fakeController.targetScreen = screenA;
        fakeController.shown = true;
        const view = presentation.children[0];
        const controls = findChild(view, "osdControls");
        for (const fullscreen of [true, false]) {
            first.fullscreen = fullscreen;
            compare(ownerCount(), 1);
            compare(first.standalone, fullscreen);
            compare(view.y, (presentation.height - view.height) / 2);
            compare(view.opacity, 1);
            compare(controls.opacity, 1);
        }
        first.barVisible = false;
        verify(first.standalone);
        first.animationsEnabled = false;
        compare(ownerCount(), 1);
        compare(controls.opacity, 1);
    }
    function test_close_unmaps_without_qml_exit_delay_and_reopen_is_immediate() {
        fakeController.targetScreen = screenA;
        fakeController.shown = true;
        verify(first.mapped);
        fakeController.shown = false;
        verify(!first.mapped);
        // The complete last paint remains available for Hyprland's exit image.
        compare(first.snapshot.level, 0.5);
        compare(presentation.children[0].opacity, 1);
        compare(presentation.children[0].y, (presentation.height - presentation.children[0].height) / 2);
        fakeController.shown = true;
        compare(ownerCount(), 1);
        fakeController.targetScreen = null;
        compare(ownerCount(), 0);
    }
    function test_popup_palette_is_live_and_body_geometry_stays_fixed() {
        const view = presentation.children[0];
        compare(presentation.width, 348);
        compare(presentation.height, 100);
        compare(view.width, 300);
        compare(view.height, 44);
        fuzzyCompare(view.width / view.height, 300 / 44, 0.000001);
        compare(view.radius, 22);
        compare(view.border.width, 1);
        compare(view.color, Shared.PopupStyle.osdSurface);
        compare(view.border.color, Shared.PopupStyle.osdEdge);
        const palette = JSON.parse(JSON.stringify(Palette.defaults()));
        palette.surface = {
            color: "#335577",
            opacity: 0.73
        };
        palette.edge = {
            color: "#ffffff",
            opacity: 0.2
        };
        Shared.PopupStyle.palette = palette;
        compare(view.color, Shared.PopupStyle.osdSurface);
        compare(view.border.color, Shared.PopupStyle.osdEdge);
        compare(view.border.color, Qt.rgba(1, 1, 1, 0.10));
        fuzzyCompare(Shared.PopupStyle.popupEdge.a, 0.2, 0.001);
        fuzzyCompare(view.color.a, 0.75, 0.001);
        fuzzyCompare(view.color.r, (0x33 / 255) / 1.18, 1 / 255);
        fuzzyCompare(view.color.g, (0x55 / 255) / 1.18, 1 / 255);
        fuzzyCompare(view.color.b, (0x77 / 255) / 1.18, 1 / 255);
        compare(Shared.PopupStyle.sessionSurface, Qt.color("#335577"));
        compare(Shared.PopupStyle.popupSurface, Qt.rgba(0x33 / 255, 0x55 / 255, 0x77 / 255, 0.73));
        fuzzyCompare(view.border.color.a, dmenuStyle.edge.a, 0.001);
        compare(view.border.width, 1);
        compare(findChild(view, "osdControls").opacity, 1);
        compare(view.height, 44);
    }

    function test_popup_opacity_changes_preserve_dmenu_alpha() {
        const view = presentation.children[0];
        fuzzyCompare(dmenuStyle.surface.a, 0.75, 0.001);
        fuzzyCompare(view.color.r, 0x1c / 255, 1 / 255);
        fuzzyCompare(view.color.g, 0x19 / 255, 1 / 255);
        fuzzyCompare(view.color.b, 0x17 / 255, 1 / 255);
        for (const opacity of [0.96, 0, 1, 0.88]) {
            const palette = JSON.parse(JSON.stringify(Palette.defaults()));
            palette.surface.opacity = opacity;
            Shared.PopupStyle.palette = palette;
            fuzzyCompare(Shared.PopupStyle.popupSurface.a, opacity, 0.001);
            fuzzyCompare(view.color.a, dmenuStyle.surface.a, 0.001);
            fuzzyCompare(view.color.r, dmenuStyle.surface.r, 1 / 255);
            fuzzyCompare(view.color.g, dmenuStyle.surface.g, 1 / 255);
            fuzzyCompare(view.color.b, dmenuStyle.surface.b, 1 / 255);
            const popupBase = Qt.color(Palette.defaults().surface.color);
            compare(Shared.PopupStyle.popupSurface, Qt.rgba(popupBase.r, popupBase.g, popupBase.b, opacity));
            compare(Shared.PopupStyle.sessionSurface, popupBase);
            compare(view.opacity, 1);
            compare(findChild(view, "osdControls").opacity, 1);
        }
    }

    function test_logical_size_data() {
        return [
            {
                tag: "laptop",
                width: 1536,
                height: 960,
                scale: 1
            },
            {
                tag: "external",
                width: 2880,
                height: 1620,
                scale: 1
            },
            {
                tag: "ultrawide",
                width: 10000,
                height: 100,
                scale: 1
            },
            {
                tag: "missing",
                width: 0,
                height: 0,
                scale: 1
            },
            {
                tag: "manual-size-adjustment",
                width: 1536,
                height: 960,
                scale: 1.2
            }
        ];
    }
    function test_logical_size(data) {
        screenA.width = data.width;
        screenA.height = data.height;
        presentation.sizeScale = data.scale;
        const view = presentation.children[0];
        compare(presentation.width, Math.ceil(300 * data.scale) + 48);
        compare(presentation.height, Math.ceil(51.92 * data.scale) + 48);
        fuzzyCompare(view.width, 300 * data.scale, 0.000001);
        fuzzyCompare(view.height, 44 * data.scale, 0.000001);
        fuzzyCompare(view.x + view.width / 2, presentation.width / 2, 0.000001);
        fuzzyCompare(view.y + view.height / 2, presentation.height / 2, 0.000001);
        const scale = data.scale;
        const track = findChild(view, "osdTrack");
        fuzzyCompare(track.width, 232.35 * scale, 0.000001);
        fuzzyCompare(track.height, 4.4 * scale, 0.000001);
        fuzzyCompare(view.width - track.x - track.width, 17.05 * scale, 0.000001);
        for (const name of ["osdAudioIcon", "osdStatusIcon"]) {
            const icon = findChild(view, name);
            fuzzyCompare(icon.width * icon.scale, 24.2 * scale, 0.000001);
            fuzzyCompare(icon.x + 11 - 11 * icon.scale, 13.2 * scale, 0.000001);
        }
        const message = findChild(view, "osdMessage");
        compare(message.font.pixelSize, Math.max(1, Math.round(15 * 1.1 * scale)));
        compare(message.scale, 1);
        if (data.width > 0 && data.height > 0) {
            const hostHeight = Math.ceil(view.height);
            verify(Math.ceil(view.width) <= data.width);
            verify(hostHeight <= data.height);
            const top = Placement.top(data.height, hostHeight);
            verify(top >= 0 && top + hostHeight <= data.height);
            for (const fullscreen of [true, false]) {
                first.fullscreen = fullscreen;
                first.barVisible = !fullscreen;
                compare(Placement.top(data.height, hostHeight), top);
                compare(presentation.height, Math.ceil(51.92 * data.scale) + 48);
            }
        }
    }
    function test_resize_preserves_logical_size() {
        compare(presentation.width, 348);
        compare(externalPresentation.width, 348);
        screenA.width = 2880;
        screenA.height = 1620;
        compare(presentation.width, 348);
        compare(presentation.height, 100);
        screenA.width = 1536;
        compare(presentation.width, 348);
        compare(externalPresentation.width, 348);
        compare(externalPresentation.height, 100);
        compare(Style.osdWidth, 300);
        compare(Style.osdHeight, 44);
        compare(Style.osdSizeScale, 1);
    }
}
