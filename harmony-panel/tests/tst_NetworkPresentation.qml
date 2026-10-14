pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import ".."
import "../components"
import "../components/PanelStyle.js" as Style
import "GeometryAssertions.js" as Geometry

TestCase {
    id: testCase
    name: "NetworkPresentation"
    when: windowShown
    visible: true
    width: 400
    height: 600

    Component {
        id: fixture
        PanelPopupFrame {
            width: 360
            height: 560
            animationsEnabled: false
            contentComponent: Component {
                WirelessControls {
                    cornerRadius: 4
                    kind: "wifi"
                    controller: QtObject {
                        property var snapshot: ({
                                adapters: [
                                    {
                                        path: "/adapter",
                                        name: "wlan0",
                                        powered: true
                                    }
                                ],
                                entries: []
                            })
                        property bool ready: true
                        property bool busy: false
                        property bool pending: false
                        property bool discovering: false
                        property string errorText: ""
                        property var prompt: null
                        property string lease: "fixture"
                        property int requestId: 0
                        property int requests: 0
                        function acquire() {
                            return lease;
                        }
                        function release(value) {
                        }
                        function cancel(value) {
                        }
                        function request(action, target, value, owner) {
                            requests++;
                        }
                    }
                }
            }
        }
    }
    Component {
        id: actionFixture
        PopupActionRow {
            width: 248
            text: "Ordinary action with a long wrapping label"
            animationsEnabled: false
        }
    }

    function entry(path, connected, saved) {
        return {
            path: path,
            adapter: "/adapter",
            name: "Example Wi-Fi with a very long network name that exceeds every row",
            connected: connected,
            saved: saved,
            available: true,
            blocked: false,
            security: "psk",
            signal: 84
        };
    }
    function populate(frame, entries) {
        frame.menu.controller.snapshot = {
            adapters: [
                {
                    path: "/adapter",
                    name: "wlan0",
                    powered: true
                }
            ],
            entries: entries
        };
        frame.menu.reset();
    }
    function backgroundPixel(frame, row) {
        const image = grabImage(frame);
        const point = row.background.mapToItem(frame, row.background.width / 2, 2);
        return String(image.pixel(Math.floor(point.x), Math.floor(point.y)));
    }
    function test_row_geometry_data() {
        return [
            {
                tag: "current",
                current: true,
                saved: true,
                width: 360,
                scale: 1
            },
            {
                tag: "current-narrow-large-text",
                current: true,
                saved: true,
                width: 280,
                scale: 1.25
            },
            {
                tag: "available",
                current: false,
                saved: false,
                width: 360,
                scale: 1
            },
            {
                tag: "available-narrow-large-text",
                current: false,
                saved: false,
                width: 280,
                scale: 1.25
            },
            {
                tag: "saved",
                current: false,
                saved: true,
                width: 360,
                scale: 1
            },
            {
                tag: "saved-narrow-large-text",
                current: false,
                saved: true,
                width: 280,
                scale: 1.25
            }
        ];
    }
    function test_row_geometry(data) {
        const frame = createTemporaryObject(fixture, testCase, {
            width: data.width
        });
        const network = entry("/network", data.current, data.saved);
        if (!data.current && !data.saved && data.scale > 1)
            network.security = "8021x";
        populate(frame, [network]);
        const controls = frame.menu;
        controls.showAvailable = !data.current && !data.saved;
        controls.showSaved = !data.current && data.saved;
        const card = findChild(controls, "wirelessCard-/network");
        const row = findChild(card, "wirelessEntry-/network");
        const label = findChild(card, "wirelessNameLabel-/network");
        const metadata = findChild(card, "wirelessMetadata-/network");
        label.font.pixelSize *= data.scale;
        metadata.font.pixelSize *= data.scale;
        verify(waitForRendering(row));
        // Quiet feedback reaches the row's horizontal edges, with vertical clearance.
        Geometry.inset(testCase, label, row, Style.innerInset, Style.compactSpacing);
        Geometry.inset(testCase, metadata, row, Style.innerInset, Style.compactSpacing);
        const paint = Geometry.bounds(row.background, row);
        compare(paint.left, 0);
        compare(paint.right, row.width);
        compare(paint.top, Style.popupQuietPaintInsetY);
        compare(paint.bottom, row.height - Style.popupQuietPaintInsetY);
        Geometry.inset(testCase, label, row.background, Style.innerInset, Style.compactSpacing - Style.popupQuietPaintInsetY);
        Geometry.inset(testCase, metadata, row.background, Style.innerInset, Style.compactSpacing - Style.popupQuietPaintInsetY);
        Geometry.gap(testCase, label, metadata, row, data.current ? Style.smallSpacing : 2, true);
        compare(label.mapToItem(frame, 0, 0).x, Style.outerInset + Style.innerInset);
        compare(label.elide, Text.ElideRight);
        verify(label.truncated);
        verify(metadata.height >= metadata.implicitHeight);
        if (network.security === "8021x")
            verify(metadata.lineCount > 1);
        verify(row.height >= 52);
        if (!data.current && data.scale === 1)
            verify(card.height <= 56, "Compact rows must stay compact: " + card.height);
        if (data.current) {
            const chevron = findChild(row, "wirelessEntryChevron");
            Geometry.gap(testCase, label, chevron, row, Style.compactSpacing, false);
            Geometry.inset(testCase, chevron, row, Style.innerInset, 0);
            Geometry.inset(testCase, chevron, row.background, Style.innerInset, 0);
            row.forceActiveFocus(Qt.TabFocusReason);
            verify(row.visualFocus);
            const focusColor = String(row.background.color);
            fuzzyCompare(row.background.color.a, 0.03, 0.001);
            compare(row.textColor, PopupStyle.quietHoverText);
            verify(waitForRendering(row));
            const focusedPixel = backgroundPixel(frame, row);
            keyClick(Qt.Key_Space);
            compare(controls.selectedPath, "/network");
            verify(waitForRendering(card));
            const disconnect = findChild(card, "wirelessDisconnect");
            const forget = findChild(card, "wirelessForget-/network");
            Geometry.inset(testCase, disconnect, card.background, Style.innerInset, 0);
            Geometry.inset(testCase, forget, card.background, Style.innerInset, 0);
            Geometry.gap(testCase, disconnect, forget, card, Style.compactSpacing, false);
            Geometry.gap(testCase, row, disconnect, card, Style.compactSpacing, true);
            controls.forceActiveFocus(Qt.OtherFocusReason);
            mouseClick(row);
            mouseMove(testCase, 395, 590);
            verify(!row.visualFocus);
            verify(waitForRendering(row));
            verify(!Qt.colorEqual(row.background.color, focusColor), "rest=" + row.background.color + " focus=" + focusColor + " hover=" + row.hovered);
            const restingPixel = backgroundPixel(frame, row);
            verify(restingPixel !== focusedPixel, "paint rest=" + restingPixel + " focus=" + focusedPixel);
            compare(controls.selectedPath, "");
            compare(controls.controller.requests, 0);
        } else if (data.saved) {
            const more = findChild(card, "wirelessMore-/network");
            Geometry.gap(testCase, row, more, card, Style.smallSpacing, false);
            Geometry.inset(testCase, more, card.background, 0, 0);
            controls.controller.snapshot = {
                adapters: controls.controller.snapshot.adapters,
                entries: [Object.assign(entry("/network", false, true), {
                        available: false
                    })]
            };
            verify(!row.enabled);
            mouseClick(row);
            compare(controls.controller.requests, 0);
            verify(more.enabled);
        }
        controls.closed();
    }
    function test_shared_action_content_geometry() {
        const row = createTemporaryObject(actionFixture, testCase);
        verify(waitForRendering(row));
        Geometry.inset(testCase, row.label, row.background, Style.innerInset, Style.smallSpacing);
        Geometry.inset(testCase, row.background, row, 0, 0);
        verify(row.height >= 36);
        verify(row.label.height >= row.label.implicitHeight);
    }
    function test_short_viewport_endpoints() {
        const frame = createTemporaryObject(fixture, testCase, {
            height: 200
        });
        const entries = [];
        for (let i = 0; i < 8; i++)
            entries.push(entry("/saved" + i, false, true));
        populate(frame, entries);
        frame.menu.showSaved = true;
        verify(waitForRendering(frame));
        const viewport = findChild(frame, "popupViewport");
        const first = findChild(frame, "wirelessEntry-/saved0");
        const last = findChild(frame, "wirelessEntry-/saved7");
        const viewportBounds = Geometry.bounds(viewport, frame);
        compare(viewportBounds.left, Style.popupFeedbackClearance);
        compare(viewportBounds.right, frame.width - Style.popupFeedbackClearance);
        compare(viewportBounds.top, Style.outerInset);
        compare(viewportBounds.bottom, frame.height - Style.outerInset);
        compare(frame.menu.mapToItem(frame, 0, 0).x, Style.outerInset);
        compare(frame.menu.width, frame.width - 2 * Style.outerInset);
        verify(viewport.contentHeight > viewport.height);
        Geometry.inset(testCase, first, viewport, 0, 0);
        for (let i = 0; i < 20; i++)
            mouseWheel(viewport, viewport.width / 2, viewport.height / 2, 0, -120);
        verify(waitForRendering(frame));
        Geometry.inset(testCase, last, viewport, 0, 0);
        frame.resetScroll();
        compare(viewport.contentY, 0);
        Geometry.inset(testCase, first, viewport, 0, 0);
        compare(frame.menu.controller.requests, 0);
        frame.menu.closed();
    }
}
