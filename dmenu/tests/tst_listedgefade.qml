import QtQuick
import QtTest
import ".."
import "../SearchResults.js" as SearchResults

Item {
    id: fixture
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
        id: fadedSourceComponent
        Rectangle {
            id: sourceRoot
            width: 120
            height: 100
            color: "#3a7bd5"
            property bool fadeTop: true
            property bool fadeBottom: true
            layer.enabled: true
            layer.effect: ListEdgeFade {
                fadeTop: sourceRoot.fadeTop
                fadeBottom: sourceRoot.fadeBottom
                fadeSize: 20
            }
        }
    }

    Component {
        id: pickerComponent
        Picker {}
    }

    TestCase {
        name: "ListEdgeFade"
        when: windowShown
        property var source
        property var picker

        SignalSpy {
            id: chosen
            signalName: "chosen"
        }

        function createSource(properties) {
            source = createTemporaryObject(fadedSourceComponent, renderWindow.contentItem, properties);
            verify(source !== null);
            source.x = 100;
            source.y = 60;
        }

        function createPicker(options, listEdgeFade) {
            picker = createTemporaryObject(pickerComponent, renderWindow.contentItem, {
                x: 0,
                y: 0,
                width: 240,
                listEdgeFade: listEdgeFade,
                request: {
                    options: options,
                    inputOnly: false,
                    prompt: "Choose…",
                    width: 240,
                    minHeight: 120,
                    maxHeight: 120,
                    palette: {
                        base: "#1C1917",
                        text: "#888F94",
                        border: "#B4BDC3",
                        "selected-text": "#E0E0E0"
                    }
                }
            });
            verify(picker !== null);
            picker.height = Qt.binding(() => picker.implicitHeight);
            chosen.target = picker;
            chosen.clear();
            tryVerify(() => findChild(picker, "results") !== null);
            return findChild(picker, "results");
        }

        function assertSourceColor(image, x, y) {
            const alpha = image.alpha(x, y) / 255;
            fuzzyCompare(image.red(x, y), Math.round(0x3a * alpha), 2, "red channel changed");
            fuzzyCompare(image.green(x, y), Math.round(0x7b * alpha), 2, "green channel changed");
            fuzzyCompare(image.blue(x, y), Math.round(0xd5 * alpha), 2, "blue channel changed");
        }

        function grabSource() {
            verify(waitForRendering(renderWindow.contentItem));
            wait(30);
            return grabImage(renderWindow.contentItem);
        }

        function visibleLabelPixelCount(image, row) {
            const topLeft = row.mapToItem(renderWindow.contentItem, 48, 0);
            const bottomRight = row.mapToItem(renderWindow.contentItem, row.width - 12, row.height);
            let count = 0;
            for (let y = Math.max(0, Math.floor(topLeft.y)); y < Math.min(renderWindow.height, Math.ceil(bottomRight.y)); y++) {
                for (let x = Math.max(0, Math.floor(topLeft.x)); x < Math.min(renderWindow.width, Math.ceil(bottomRight.x)); x++) {
                    if (image.alpha(x, y) > 220 && image.red(x, y) > 180 && image.green(x, y) > 180 && image.blue(x, y) > 180)
                        count++;
                }
            }
            return count;
        }

        function test_rendered_mask_fades_only_requested_edges_data() {
            return [
                {
                    tag: "top only",
                    fadeTop: true,
                    fadeBottom: false,
                    fadedEdge: 0,
                    solidEdge: 99
                },
                {
                    tag: "bottom only",
                    fadeTop: false,
                    fadeBottom: true,
                    fadedEdge: 99,
                    solidEdge: 0
                },
                {
                    tag: "both edges",
                    fadeTop: true,
                    fadeBottom: true,
                    fadedEdge: 0,
                    solidEdge: -1
                }
            ];
        }

        function test_rendered_mask_fades_only_requested_edges(data) {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("ListEdgeFade rendering requires the shader backend");
            createSource({
                fadeTop: data.fadeTop,
                fadeBottom: data.fadeBottom
            });
            const image = grabSource();
            const centerX = source.x + Math.floor(source.width / 2);
            const midpointAlpha = image.alpha(centerX, source.y + Math.floor(source.height / 2));
            compare(midpointAlpha, 255);
            assertSourceColor(image, centerX, source.y + Math.floor(source.height / 2));

            const edgeAlpha = image.alpha(centerX, source.y + data.fadedEdge);
            verify(edgeAlpha < midpointAlpha, "faded edge alpha=" + edgeAlpha);
            const rampY = data.fadedEdge === 0 ? 10 : 89;
            const rampAlpha = image.alpha(centerX, source.y + rampY);
            verify(rampAlpha > 0 && rampAlpha < midpointAlpha, "ramp alpha=" + rampAlpha);
            assertSourceColor(image, centerX, source.y + rampY);

            if (data.solidEdge >= 0)
                compare(image.alpha(centerX, source.y + data.solidEdge), 255);
        }

        function test_narrow_height_clamps_fades_without_losing_center_opacity() {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("ListEdgeFade rendering requires the shader backend");
            createSource({
                height: 20,
                fadeTop: true,
                fadeBottom: true
            });
            const image = grabSource();
            const centerX = source.x + Math.floor(source.width / 2);
            compare(image.alpha(centerX, source.y + 10), 255);
            verify(image.alpha(centerX, source.y) < 255);
            verify(image.alpha(centerX, source.y + 19) < 255);
        }

        function test_disabled_edges_leave_source_fully_opaque() {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("ListEdgeFade rendering requires the shader backend");
            createSource({
                fadeTop: false,
                fadeBottom: false
            });
            const image = grabSource();
            const centerX = source.x + Math.floor(source.width / 2);
            for (const y of [0, 10, 50, 89, 99]) {
                compare(image.alpha(centerX, source.y + y), 255);
                assertSourceColor(image, centerX, source.y + y);
            }
        }

        function test_picker_enables_only_overflowing_edges_data() {
            return [
                {
                    tag: "overflow start",
                    position: "start",
                    fadeTop: false,
                    fadeBottom: true
                },
                {
                    tag: "overflow middle",
                    position: "middle",
                    fadeTop: true,
                    fadeBottom: true
                },
                {
                    tag: "overflow end",
                    position: "end",
                    fadeTop: true,
                    fadeBottom: false
                }
            ];
        }

        function test_picker_enables_only_overflowing_edges(data) {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("ListEdgeFade rendering requires the shader backend");
            const list = createPicker(Array.from({
                length: 12
            }, (_, index) => "Choice " + index), true);
            const effect = findChild(picker, "listEdgeFade");
            verify(effect !== null);
            tryVerify(() => list.contentHeight > list.height);
            const maximum = list.originY + list.contentHeight - list.height;
            if (data.position === "start")
                list.contentY = list.originY;
            else if (data.position === "middle")
                list.contentY = (list.originY + maximum) / 2;
            else
                list.contentY = maximum;
            tryVerify(() => effect.fadeTop === data.fadeTop && effect.fadeBottom === data.fadeBottom);
            verify(list.layer.enabled);
        }

        function test_picker_short_list_and_disabled_setting_do_not_apply_effect() {
            const shortList = createPicker(["Only choice"], true);
            const shortEffect = findChild(picker, "listEdgeFade");
            tryVerify(() => !shortList.layer.enabled);
            if (shortEffect !== null) {
                verify(!shortEffect.fadeTop);
                verify(!shortEffect.fadeBottom);
            }

            const list = createPicker(Array.from({
                length: 12
            }, (_, index) => "Choice " + index), false);
            const effect = findChild(picker, "listEdgeFade");
            tryVerify(() => list.contentHeight > list.height);
            compare(list.layer.enabled, false);
            if (effect !== null)
                verify(!list.layer.enabled);
        }

        function test_picker_native_layer_keeps_row_clicks_selectable() {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("Native layer requires the shader backend");
            const list = createPicker(Array.from({
                length: 12
            }, (_, index) => "Choice " + index), true);
            tryVerify(() => list.layer.enabled);
            const clickY = Math.floor(list.height / 2);
            const index = list.indexAt(Math.floor(list.width / 2), list.contentY + clickY);
            verify(index >= 0);
            mouseClick(list, Math.floor(list.width / 2), clickY);
            compare(chosen.count, 1);
            compare(chosen.signalArguments[0][0], picker.results[index].text);
        }

        function test_picker_apps_stay_first_and_render_when_file_rows_arrive() {
            if (GraphicsInfo.api === GraphicsInfo.Software)
                skip("Native layer requires the shader backend");

            const list = createPicker([], true);
            picker.request = Object.assign({}, picker.request, {
                apps: true
            });
            picker.applications = [
                {
                    desktopId: "org.example.Editor",
                    text: "Editor",
                    detail: "Application",
                    iconSource: "",
                    searchFields: ["Editor"]
                },
                {
                    desktopId: "org.example.EditorNotes",
                    text: "Editor Notes",
                    detail: "Application",
                    iconSource: "",
                    searchFields: ["Editor Notes"]
                },
                {
                    desktopId: "org.example.EditorTools",
                    text: "Editor Tools",
                    detail: "Application",
                    iconSource: "",
                    searchFields: ["Editor Tools"]
                }
            ];
            picker.query = "editor";

            tryVerify(() => list.layer.enabled && picker.results.length === 3);
            compare(picker.results.map(row => row.desktopId), ["org.example.Editor", "org.example.EditorNotes", "org.example.EditorTools"]);
            const firstApp = findChild(picker, "resultRow0");
            verify(firstApp !== null);
            const beforeFiles = grabSource();
            verify(visibleLabelPixelCount(beforeFiles, firstApp) > 10, "first app label has no rendered pixels before file results");

            Qt.callLater(() => {
                picker.fileResultQuery = "editor";
                picker.fileResults = SearchResults.fileRows([
                    {
                        name: "editor-notes.txt",
                        path: "/fixture/editor-notes.txt",
                        uri: "file:///fixture/editor-notes.txt"
                    },
                    {
                        name: "editor-todo.txt",
                        path: "/fixture/editor-todo.txt",
                        uri: "file:///fixture/editor-todo.txt"
                    }
                ], "");
            });

            tryVerify(() => picker.results.length === 5);
            compare(picker.results.slice(0, 3).map(row => row.desktopId), ["org.example.Editor", "org.example.EditorNotes", "org.example.EditorTools"]);
            compare(picker.results.slice(3).map(row => row.kind), ["file", "file"]);
            const firstAppAfterFiles = findChild(picker, "resultRow0");
            verify(firstAppAfterFiles !== null);
            const afterFiles = grabSource();
            verify(visibleLabelPixelCount(afterFiles, firstAppAfterFiles) > 10, "first app label has no rendered pixels after file results");
        }
    }
}
