import QtQuick
import QtTest
import ".." as Panel
import "../components"
import "../components/PanelStyle.js" as Style

TestCase {
    id: tests
    name: "EmptyStates"
    when: windowShown
    visible: true
    width: 400
    height: 700

    Component {
        id: bluetoothComponent
        BluetoothPanelFixture {}
    }
    function test_bluetooth_empty_inventory_is_quiet_current_and_in_the_first_row() {
        const fixture = createTemporaryObject(bluetoothComponent, tests);
        const menu = fixture.panel;
        const backend = fixture.backend;
        menu.reset();
        backend.snapshot = Object.assign({}, backend.snapshot, {
            entries: []
        });
        const paired = findChild(menu, "bluetoothEmptyDevices");
        verify(paired.visible);
        compare(paired.font.pixelSize, Style.quietSize);
        compare(paired.color, PopupStyle.secondary);
        compare(paired.opacity, 1);
        verify(!paired.activeFocusOnTab);
        findChild(menu, "bluetoothPair").clicked();
        const empty = findChild(menu, "wirelessEmptyInventory");
        verify(!empty.visible, "No empty claim while the search request is pending");
        backend.discovering = true;
        backend.ack();
        verify(!empty.visible, "No empty claim during discovery");
        backend.discovering = false;
        tryCompare(empty, "visible", true);
        compare(empty.text, "No devices found");
        compare(empty.font.pixelSize, Style.quietSize);
        compare(empty.color, PopupStyle.secondary);
        compare(empty.opacity, 1);
        verify(!empty.activeFocusOnTab);
        const region = findChild(menu, "bluetoothInventory");
        compare(empty.mapToItem(region.contentItem, 0, 0).y, 0);
        compare(empty.mapToItem(menu, 0, 0).x, 0);
        compare(empty.mapToItem(menu, empty.width, 0).x, menu.width);
        backend.ready = false;
        tryCompare(empty, "visible", false);
        backend.ready = true;
        tryCompare(empty, "visible", true);
        backend.snapshot = Object.assign({}, backend.snapshot, {
            adapters: []
        });
        tryCompare(empty, "visible", false);
        menu.closed();
    }
    Component {
        id: audioComponent
        Panel.AudioMenu {
            width: 328
            animationsEnabled: false
            advancedExpanded: true
        }
    }
    Component {
        id: captureComponent
        Panel.CaptureView {
            width: 360
            animationsEnabled: false
        }
    }
    Component {
        id: networkComponent
        Panel.NetworkMenu {
            width: 220
            animationsEnabled: false
        }
    }

    function test_network_feedback_and_empty_state_share_text_edges_data() {
        return [{tag: "overview", picking: false}, {tag: "picker", picking: true}];
    }
    function test_network_feedback_and_empty_state_share_text_edges(data) {
        const menu = createTemporaryObject(networkComponent, tests, {
            failure: "exit",
            width: 180
        });
        verify(menu);
        menu.actions.page = data.picking ? "nearby" : "overview";
        const feedback = findChild(menu, "networkHandoffError");
        tryVerify(() => feedback.visible && feedback.height > feedback.font.pixelSize);
        tryCompare(feedback, "width", menu.width);
        tryVerify(() => feedback.lineCount > 1 && feedback.height >= feedback.contentHeight);
        compare(feedback.mapToItem(menu, 0, 0).x, 0);
        compare(feedback.mapToItem(menu, feedback.width, 0).x, menu.width);
        compare(feedback.textFormat, Text.PlainText);
        compare(feedback.color, PopupStyle.error);
        const empty = findChild(menu, "nearbyEmptyState");
        compare(empty.visible, data.picking);
        if (data.picking) {
            tryCompare(empty, "width", menu.width);
            compare(empty.mapToItem(menu, 0, 0).x, 0);
            compare(empty.mapToItem(menu, empty.width, 0).x, menu.width);
        }
        menu.failure = "";
        tryCompare(findChild(menu, "networkHandoffError"), "visible", false);
    }

    function test_empty_applications_have_breathing_room_data() {
        return [
            {
                tag: "normal",
                width: 328
            },
            {
                tag: "narrow",
                width: 150
            }
        ];
    }
    function test_empty_applications_have_breathing_room(data) {
        const menu = createTemporaryObject(audioComponent, tests, {
            width: data.width
        });
        verify(menu);
        const label = findChild(menu, "applicationEmptyLabel");
        const empty = findChild(menu, "applicationEmptyState");
        const disclosure = findChild(menu, "advancedButton");
        tryVerify(() => empty.height > label.height);
        const top = label.mapToItem(menu, 0, 0);
        const bottom = label.mapToItem(menu, label.width, label.height);
        const disclosureBottom = disclosure.mapToItem(menu, 0, disclosure.height).y;
        compare(top.x, 0);
        compare(bottom.x, menu.width);
        compare(top.y - empty.mapToItem(menu, 0, 0).y, 8);
        compare(empty.mapToItem(menu, 0, empty.height).y - bottom.y, 8);
        verify(top.y - disclosureBottom >= 12);
        verify(label.height >= label.contentHeight);
    }

    function test_empty_to_populated_preserves_main_controls() {
        const menu = createTemporaryObject(audioComponent, tests);
        verify(menu);
        const slider = findChild(menu, "volumeSlider");
        const applications = findChild(menu, "audioApplications");
        waitForRendering(menu);
        const before = slider.mapToItem(menu, 0, 0);
        const applicationsTop = applications.mapToItem(menu, 0, 0).y;
        menu.streamRows = [
            {
                id: 1,
                label: "Player",
                node: {
                    ready: true,
                    audio: {
                        volume: 0.4,
                        muted: false
                    }
                }
            }
        ];
        const list = findChild(menu, "applicationList");
        tryCompare(list, "count", 1);
        waitForRendering(menu);
        const after = slider.mapToItem(menu, 0, 0);
        compare(after.x, before.x);
        compare(after.y, before.y);
        compare(list.mapToItem(menu, 0, 0).y, applicationsTop);
        compare(applications.height, 72);
        verify(!findChild(menu, "applicationEmptyState").visible);
    }

    function test_audio_error_wraps_inside_text_edges() {
        const menu = createTemporaryObject(audioComponent, tests, {
            width: 220,
            mixerError: "Could not change <device>. Choose another output and try again. ".repeat(2)
        });
        verify(menu);
        const error = findChild(menu, "mixerErrorMessage");
        tryVerify(() => error.height > 30);
        const start = error.positionToRectangle(0);
        const end = error.positionToRectangle(error.text.length);
        const top = error.mapToItem(menu, start.x, start.y);
        const bottom = error.mapToItem(menu, end.x, end.y + end.height);
        compare(error.textFormat, Text.PlainText);
        compare(top.x, 0);
        compare(start.y, 0);
        verify(end.y > start.y);
        verify(bottom.x <= menu.width);
        fuzzyCompare(error.mapToItem(menu, 0, error.height).y, bottom.y, 1);
        menu.mixerError = "";
        tryCompare(error, "visible", false);
    }

    function test_capture_fragment_uses_osd_reading_insets() {
        const menu = createTemporaryObject(captureComponent, tests, {
            errorText: "Capture didn't start"
        });
        verify(menu);
        const error = findChild(menu, "capture.error");
        const status = findChild(menu, "capture.status");
        compare(error.x, (Style.innerInset * Style.osdScale + Style.osdCommandGlyphSize + Style.compactSpacing) * menu.sizeScale);
        compare(error.x + error.width, status.width - menu.readingInset);
        verify(status.y + status.height < menu.mainY);
        verify(error.height >= error.contentHeight);
        compare(error.textFormat, Text.PlainText);
    }
}
