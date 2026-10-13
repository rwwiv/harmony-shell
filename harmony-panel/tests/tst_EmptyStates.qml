import QtQuick
import QtTest
import ".." as Panel

TestCase {
    id: tests
    name: "EmptyStates"
    when: windowShown
    visible: true
    width: 400
    height: 700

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

    function test_network_feedback_and_empty_state_share_text_edges() {
        const menu = createTemporaryObject(networkComponent, tests, {
            errorText: "Could not open <settings>. Check the launcher and try again."
        });
        verify(menu);
        for (const picking of [false, true]) {
            menu.actions.page = picking ? "nearby" : "overview";
            const feedback = findChild(menu, picking ? "networkFeedback" : "overviewFeedback");
            tryVerify(() => feedback.visible && feedback.height > feedback.font.pixelSize);
            tryCompare(feedback, "width", menu.width - 24);
            tryVerify(() => feedback.lineCount > 1);
            compare(feedback.mapToItem(menu, 0, 0).x, 12);
            compare(feedback.mapToItem(menu, feedback.width, 0).x, menu.width - 12);
            verify(feedback.height >= feedback.contentHeight);
            compare(feedback.textFormat, Text.PlainText);
        }
        const empty = findChild(menu, "nearbyEmptyState");
        verify(empty.visible);
        compare(empty.mapToItem(menu, 0, 0).x, 12);
        compare(empty.mapToItem(menu, empty.width, 0).x, menu.width - 12);
        menu.errorText = "";
        tryCompare(findChild(menu, "networkFeedback"), "visible", false);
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
        compare(top.x, 12);
        compare(bottom.x, menu.width - 12);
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
        compare(top.x, 12);
        verify(start.y >= 6);
        verify(end.y > start.y);
        verify(bottom.x <= menu.width - 12);
        verify(error.mapToItem(menu, 0, error.height).y - bottom.y >= 6);
        menu.mixerError = "";
        tryCompare(error, "visible", false);
    }

    function test_capture_error_uses_control_text_inset() {
        const menu = createTemporaryObject(captureComponent, tests, {
            errorText: "Could not save the capture. Choose another destination and try again."
        });
        verify(menu);
        const error = findChild(menu, "capture.error");
        tryVerify(() => error.height > 20);
        compare(error.mapToItem(menu, 0, 0).x, 28);
        compare(error.mapToItem(menu, error.width, 0).x, menu.width - 28);
        verify(error.height >= error.contentHeight);
        compare(error.textFormat, Text.PlainText);
    }
}
