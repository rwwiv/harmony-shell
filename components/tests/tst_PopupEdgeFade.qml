pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic as Controls
import QtTest
import ".."

Item {
    id: testRoot
    width: 320
    height: 240

    Window {
        id: renderWindow
        width: 320
        height: 240
        visible: true
        color: "transparent"
    }

    Component {
        id: listFixture

        Flickable {
            id: fixtureView
            width: 100
            height: 100
            contentWidth: width
            contentHeight: rowCount * 30
            clip: true

            property int rowCount: 12
            property int clickedRow: -1
            property int hoveredRow: -1

            PopupEdgeFade {
                id: edgeFade
                objectName: "edgeFade"
                view: fixtureView
            }

            Controls.ScrollBar.vertical: PopupScrollIndicator {
                objectName: "indicator"
                view: fixtureView
            }

            Repeater {
                model: fixtureView.rowCount

                delegate: Rectangle {
                    id: row
                    required property int index
                    objectName: "row" + index
                    width: fixtureView.width
                    height: 30
                    y: index * height
                    color: "#3a7bd5"

                    MouseArea {
                        anchors.fill: parent
                        onClicked: fixtureView.clickedRow = row.index
                    }

                    HoverHandler {
                        onHoveredChanged: if (hovered)
                            fixtureView.hoveredRow = row.index
                    }
                }
            }
        }
    }

    Component {
        id: nestedFixture

        Flickable {
            id: outer
            width: 120
            height: 100
            contentWidth: width
            contentHeight: 360
            clip: true

            PopupEdgeFade {
                objectName: "outerFade"
                view: outer
            }

            Flickable {
                id: inner
                objectName: "innerView"
                x: 10
                y: 120
                width: 90
                height: 50
                contentWidth: width
                contentHeight: 180
                clip: true

                PopupEdgeFade {
                    objectName: "innerFade"
                    view: inner
                }

                Repeater {
                    model: 6

                    delegate: Rectangle {
                        required property int index
                        width: inner.width
                        height: 30
                        y: index * height
                        color: "#3a7bd5"
                    }
                }
            }
        }
    }

    TestCase {
        name: "PopupEdgeFade"
        when: windowShown

        property var fixture

        function init() {
            fixture = null;
        }

        function cleanup() {
            if (fixture)
                fixture.destroy();
            fixture = null;
        }

        function createList(properties) {
            fixture = createTemporaryObject(listFixture, renderWindow.contentItem, properties || {});
            verify(fixture !== null);
            fixture.x = 110;
            fixture.y = 70;
            return fixture;
        }

        function edgeFade(view) {
            const fade = findChild(view, "edgeFade");
            verify(fade !== null);
            return fade;
        }

        function skipIfSoftware() {
            if (GraphicsInfo.api === GraphicsInfo.Software) {
                skip("PopupEdgeFade rendering requires the shader backend");
                return true;
            }
            return false;
        }

        function averageAlpha(image, x, y) {
            let alpha = 0;
            for (let dy = 0; dy < 2; ++dy) {
                for (let dx = 0; dx < 2; ++dx)
                    alpha += image.alpha(x + dx, y + dy);
            }
            return alpha / 4;
        }

        function grabView(view) {
            verify(waitForRendering(renderWindow.contentItem));
            wait(30);
            return grabImage(renderWindow.contentItem);
        }

        function test_short_content_fades_nothing() {
            const view = createList({
                rowCount: 3
            });
            const fade = edgeFade(view);

            tryVerify(() => !fade.overflowing);
            compare(view.layer.enabled, false);
            compare(fade.fadeTop, false);
            compare(fade.fadeBottom, false);
        }

        function test_edges_follow_the_scroll_position_data() {
            return [
                {
                    tag: "start",
                    position: 0,
                    fadeTop: false,
                    fadeBottom: true
                },
                {
                    tag: "middle",
                    position: 0.5,
                    fadeTop: true,
                    fadeBottom: true
                },
                {
                    tag: "end",
                    position: 1,
                    fadeTop: true,
                    fadeBottom: false
                }
            ];
        }

        function test_edges_follow_the_scroll_position(data) {
            const view = createList();
            const fade = edgeFade(view);
            tryVerify(() => fade.overflowing);

            view.contentY = fade.start + (fade.end - fade.start) * data.position;
            tryVerify(() => fade.fadeTop === data.fadeTop && fade.fadeBottom === data.fadeBottom);

            view.contentY = fade.start + 0.4;
            tryCompare(fade, "fadeTop", false);
            view.contentY = fade.start + 0.6;
            tryCompare(fade, "fadeTop", true);

            view.contentY = fade.end - 0.4;
            tryCompare(fade, "fadeBottom", false);
        }

        function test_margins_count_as_scroll_extents() {
            const view = createList({
                topMargin: 8,
                bottomMargin: 6
            });
            const fade = edgeFade(view);

            compare(fade.start, -8);
            compare(fade.end, 266);
            view.contentY = fade.start;
            tryCompare(fade, "fadeTop", false);
            tryCompare(fade, "fadeBottom", true);
        }

        function test_disabled_helper_keeps_the_layer_off() {
            const view = createList();
            const fade = edgeFade(view);
            fade.enabled = false;
            view.contentY = fade.start + 1;

            tryVerify(() => fade.fadeTop && fade.fadeBottom);
            compare(view.layer.enabled, false);
            compare(fade.revealInset, 0);
        }

        function test_software_renderer_leaves_the_layer_off() {
            if (GraphicsInfo.api !== GraphicsInfo.Software)
                skip("Software-only assertion");

            const view = createList();
            const fade = edgeFade(view);
            view.contentY = fade.start + 1;

            tryVerify(() => fade.overflowing && fade.fadeTop && fade.fadeBottom);
            compare(fade.active, false);
            compare(view.layer.enabled, false);
            compare(fade.revealInset, 0);
        }

        function test_reveal_inset_is_the_ramp_while_active() {
            if (skipIfSoftware())
                return;

            const view = createList();
            const fade = edgeFade(view);
            tryVerify(() => fade.active);
            compare(fade.revealInset, fade.fadeSize);
            compare(fade.revealInset, 16);
        }

        function test_ramp_renders_transparent_at_an_overflowing_edge() {
            if (skipIfSoftware())
                return;

            const view = createList();
            const fade = edgeFade(view);
            view.contentY = fade.start + 1;
            tryVerify(() => fade.fadeTop && view.layer.enabled);

            const image = grabView(view);
            const x = Math.floor(view.x + view.width / 2);
            const topAlpha = averageAlpha(image, x, Math.floor(view.y));
            const middleAlpha = averageAlpha(image, x, Math.floor(view.y + view.height / 2));
            verify(topAlpha < middleAlpha * 0.5, "top alpha=" + topAlpha + ", middle alpha=" + middleAlpha);
            verify(middleAlpha > 240, "middle alpha=" + middleAlpha);

            view.contentY = fade.start;
            tryCompare(fade, "fadeTop", false);
            const startImage = grabView(view);
            const startAlpha = averageAlpha(startImage, x, Math.floor(view.y));
            verify(startAlpha > topAlpha * 2, "start alpha=" + startAlpha + ", faded alpha=" + topAlpha);
        }

        function test_rows_under_the_ramp_receive_clicks_hover_and_wheel() {
            if (skipIfSoftware())
                return;

            const view = createList();
            const fade = edgeFade(view);
            view.contentY = (fade.start + fade.end) / 2;
            tryVerify(() => fade.fadeTop && fade.fadeBottom && view.layer.enabled);

            mouseMove(view, 50, 2);
            tryVerify(() => view.hoveredRow >= 0);
            mouseClick(view, 50, 2);
            verify(view.clickedRow >= 0);

            view.clickedRow = -1;
            mouseClick(view, 50, view.height - 2);
            verify(view.clickedRow >= 0);

            const position = view.contentY;
            mouseWheel(view, 50, 50, 0, -120);
            tryVerify(() => view.contentY > position);
        }

        function test_nested_regions_fade_independently() {
            fixture = createTemporaryObject(nestedFixture, renderWindow.contentItem, {
                x: 100,
                y: 60
            });
            verify(fixture !== null);
            const outerFade = findChild(fixture, "outerFade");
            const inner = findChild(fixture, "innerView");
            const innerFade = findChild(fixture, "innerFade");
            verify(outerFade !== null);
            verify(inner !== null);
            verify(innerFade !== null);

            fixture.contentY = (outerFade.start + outerFade.end) / 2;
            inner.contentY = innerFade.end;
            tryVerify(() => outerFade.fadeTop && outerFade.fadeBottom);
            tryVerify(() => innerFade.fadeTop && !innerFade.fadeBottom);
        }

        function test_short_viewport_keeps_an_opaque_centre() {
            if (skipIfSoftware())
                return;

            const view = createList({
                height: 20
            });
            const fade = edgeFade(view);
            view.contentY = (fade.start + fade.end) / 2;
            tryVerify(() => fade.active && view.layer.enabled);
            const effect = findChild(renderWindow.contentItem, "popupEdgeFadeEffect");
            verify(effect !== null);
            compare(effect.fadeFraction * view.height, 9);
        }

        function test_indicator_is_outside_the_layer() {
            const view = createList();
            const indicator = findChild(renderWindow.contentItem, "indicator");
            verify(indicator !== null);
            compare(indicator.parent, view.parent);
            verify(indicator.parent !== view);
        }
    }
}
